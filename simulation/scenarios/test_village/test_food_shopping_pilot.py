"""Explicit 12h paired pilot; outside default testpaths, no survival target."""
import json
import os
from pathlib import Path

import carlos_sim.living_world as living
from carlos_sim import SQLiteEventStore, TimeEngine
from carlos_sim.domain import canonical_hash
from carlos_sim.market import _present
from play_physical_supply import WORLD, PLAYER
from play_village_local import create_session

PEOPLE = ('ridge_farmer', 'ridge_baker', 'tool_keeper', 'ridge_carpenter',
          'regional_peddler', 'river_fisher', 'ridge_merchant')
HOURS = (0, 3, 6, 9, 12)


def ledger(db):
    return tuple(db.db.execute('SELECT seq,command_id,payload,hash FROM events '
                              'WHERE world_id=? ORDER BY seq', (WORLD,)))


def measure(s):
    completed = [j for j in s.production_jobs.values() if j['status'] == 'completed']
    return {
        'hour': s.time // 3600, 'revision': s.revision,
        'jobs': len(completed), 'trades': len(s.market_trades),
        'meals': sum(m['quantity'] for m in s.consumptions.values()),
        'wages': sum(j['work_wage']['amount'] for j in completed if 'work_wage' in j),
        'arrived_trips': sum(t['status'] == 'arrived' for t in s.travels.values()),
        'hunger100': sum(n['needs']['hunger'] == 100 for n in s.npcs.values()),
        'regional_food_sales': sum(t['quantity'] for t in s.market_trades.values()
                                   if t['site_id'] == 'ridge_bakery' and t['resource'] == 'food'),
        'people': {who: {
            'location': s.entities[who]['location_id'],
            'needs': dict(s.npcs[who]['needs']),
            'stocks': dict(s.resources[who]),
            'visited': list(s.navigation.get(who, {}).get('visited', ())),
            'food_purchases': sum(t['quantity'] for t in s.market_trades.values()
                                  if t['buyer_id'] == who and t['resource'] == 'food'),
        } for who in PEOPLE},
    }


def test_paired_food_shopping_pilot(tmp_path, monkeypatch):
    audit = None
    original_apply = living.apply_event

    def checked_apply(s, event, **kwargs):
        if event.event_type == 'MarketTradeExecuted':
            offer = s.market_offers[event.data['offer_id']]
            assert _present(s.to_dict(), event.data['buyer_id'], offer['site_id'])
            assert _present(s.to_dict(), offer['seller_id'], offer['site_id'])
            audit['local_trade_checks'] += 1
        result = original_apply(s, event, **kwargs)
        if event.event_type == 'MarketTradeExecuted' and offer['resource'] == 'food':
            owner, buyer, quantity = offer['stock_owner_id'], event.data['buyer_id'], event.data['quantity']
            assert result.resources[owner]['food'] == s.resources[owner]['food'] - quantity
            assert result.resources[buyer]['food'] == s.resources[buyer]['food'] + quantity
        return result

    monkeypatch.setattr(living, 'apply_event', checked_apply)
    for name in ('choose_known_market_walk', 'choose_known_market_return', 'continue_known_market_target'):
        original = getattr(living, name)

        def checked_walk(s, who, _original=original, **kwargs):
            choice = _original(s, who, **kwargs)
            if choice is not None:
                assert choice.route_id in s.navigation[who]['known_routes']
                road = s.routes[choice.route_id]
                assert s.entities[who]['location_id'] in (road['a'], road['b'])
                audit['known_road_checks'] += 1
            return choice

        monkeypatch.setattr(living, name, checked_walk)

    reports = {}
    for label, enabled in [('control', False), ('shopping', True)]:
        audit = {'local_trade_checks': 0, 'known_road_checks': 0}
        path = tmp_path / (label + '.sqlite')
        rows = []
        with SQLiteEventStore(path) as db:
            clock = TimeEngine(db)
            gateway = create_session(db, clock, player_needs_enabled=True,
                                     career_bread_autonomy=True, food_shopping_pilot=enabled)
            try:
                s = db.verify(WORLD)
                assert len(s.npcs) == 26 and len(s.locations) == 23
                initial_state_hash = canonical_hash(s.to_dict())
                initial_ledger_hash = canonical_hash(ledger(db))
                initial_food = sum(stock.get('food', 0) for stock in s.resources.values())
                initial_player = dict(s.resources[PLAYER])
                serial = 0
                for hour in HOURS:
                    target = hour * 3600
                    while s.time < target:
                        before = s.time
                        seconds = min(900, target - before)
                        serial += 1
                        assert serial <= 1000
                        gateway.wait(seconds, command_id=f'food-pilot-{serial}', expected_revision=s.revision)
                        s = db.load(WORLD)
                        assert before < s.time <= before + seconds
                        assert sum(x.get('coin_copper', 0) for x in s.resources.values()) == 60
                        produced = sum(j['output_after'] - j['output_before']
                            for j in s.production_jobs.values() if j['status'] == 'completed'
                            and s.production_recipes[j['recipe_id']]['output_resource'] == 'food')
                        gathered = sum(x['quantity'] for x in s.foraging_attempts.values())
                        eaten = sum(x['quantity'] for x in s.consumptions.values())
                        # Cargo is already physically held in the courier's resource bag.
                        assert initial_food + produced + gathered == eaten + sum(
                            x.get('food', 0) for x in s.resources.values())
                        assert dict(s.resources[PLAYER]) == initial_player
                        assert s.entities[PLAYER]['location_id'] == 'home'
                        assert not any(j['npc_id'] == PLAYER for j in s.production_jobs.values())
                        assert not any(t['buyer_id'] == PLAYER or t['seller_id'] == PLAYER
                                       for t in s.market_trades.values())
                        db.snapshot(WORLD)
                    assert s.time == target
                    assert db.verify(WORLD).to_dict() == s.to_dict()
                    row = measure(s)
                    rows.append(row)
                    print('FOOD_PILOT_CHECKPOINT ' + json.dumps({
                        'arm': label, **{k: v for k, v in row.items() if k != 'people'}},
                        sort_keys=True), flush=True)
                for trip in s.travels.values():
                    road = s.routes[trip['route_id']]
                    assert {trip['origin'], trip['destination']} == {road['a'], road['b']}
                    assert trip['due'] - trip['start'] == road['seconds']
                    if trip['status'] == 'arrived':
                        assert trip['arrived_at'] == trip['due']
                assert audit['local_trade_checks'] == len(s.market_trades)
                assert db.db.execute('PRAGMA integrity_check').fetchone() == ('ok',)
                assert db.db.execute('PRAGMA foreign_key_check').fetchall() == []
                final = s.to_dict()
                saved = ledger(db)
                report = {
                    'arm': label, 'enabled': enabled, 'checkpoints': rows,
                    'initial_state_hash': initial_state_hash, 'initial_ledger_hash': initial_ledger_hash,
                    'state_hash': canonical_hash(final), 'ledger_hash': canonical_hash(saved),
                    'audit': dict(audit), 'final_state': final,
                }
            finally:
                clock.close_session(WORLD)
        with SQLiteEventStore(path) as reopened:
            assert reopened.verify(WORLD).to_dict() == final
            assert ledger(reopened) == saved
        reports[label] = report
        if folder := os.environ.get('CARLOS_PILOT_ARTIFACT_DIR'):
            destination = Path(folder)
            destination.mkdir(parents=True, exist_ok=True)
            (destination / (label + '.json')).write_text(
                json.dumps(report, ensure_ascii=False, sort_keys=True, indent=2), encoding='utf-8')
    assert reports['control']['initial_state_hash'] == reports['shopping']['initial_state_hash']
    assert reports['control']['initial_ledger_hash'] == reports['shopping']['initial_ledger_hash']
    # Preserve the independently verified AE h12 control (#46396220753).
    control = reports['control']['checkpoints'][-1]
    assert (control['jobs'], control['trades'], control['meals'], control['arrived_trips']) == (26, 21, 45, 306)
    # No expected sales/survival improvement is imposed on the experimental arm.
