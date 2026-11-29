"""01X: operator-only 24h diagnostics of the real 25-NPC cove-market profile.

Use the focused-green 01V executable base, not the still-red 01W fixture.
Only explicit Carlos waits; no NPC orders, resource grants, forced meals,
player industry or survival target. Negative socioeconomic outcomes are data.
Run explicitly from simulation/; intentionally outside the default testpaths.
"""
from collections import Counter
import json

from carlos_sim import SQLiteEventStore, TimeEngine
from play_physical_supply import WORLD, PLAYER
from play_village_local import create_session
from play_village_cove_market_genesis import COVE_MARKET_COPPER
from play_village_cove_genesis import COVE, FISH_RECIPE

HOUR = 3600
CHECKPOINTS = (0, 3, 6, 12, 18, 24)


def measure(state):
    completed = [j for j in state.production_jobs.values()
                 if j['status'] == 'completed']
    people = {
        who: {
            'role': n['role'], 'location': state.entities[who]['location_id'],
            'hunger': n['needs']['hunger'], 'fatigue': n['needs']['fatigue'],
            'personal_food': state.resources.get(who, {}).get('food'),
            'personal_copper': state.resources.get(who, {}).get('coin_copper'),
            'meals': sum(m['npc_id'] == who for m in state.consumptions.values()),
            'paid_jobs': sum(j['npc_id'] == who and 'work_wage' in j for j in completed),
        }
        for who, n in sorted(state.npcs.items())
    }
    balances = {owner: stock['coin_copper'] for owner, stock in state.resources.items()
                if 'coin_copper' in stock}
    assert all(type(n) is int and n >= 0 for n in balances.values())
    total = sum(balances.values())
    assert total == COVE_MARKET_COPPER == 58
    stock = state.resources
    trades = Counter(t['resource'] for t in state.market_trades.values())
    output = Counter()
    for j in completed:
        recipe = state.production_recipes[j['recipe_id']]
        output[recipe['output_resource']] += j['output_after'] - j['output_before']
    return {
        'hour': state.time // HOUR, 'time': state.time, 'revision': state.revision,
        'npc_count': len(people), 'location_count': len(state.locations),
        'hunger_70_plus': sum(p['hunger'] >= 70 for p in people.values()),
        'hunger_100': sum(p['hunger'] == 100 for p in people.values()),
        'hungry_ids': [who for who, p in people.items() if p['hunger'] == 100],
        'meals': len(state.consumptions), 'food_sales': trades['food'],
        'all_sales': len(state.market_trades), 'sales_by_resource': dict(trades),
        'completed_jobs': len(completed),
        'running_jobs': sum(j['status'] == 'running' for j in state.production_jobs.values()),
        'production_output_by_resource': dict(output),
        'production_copper_wages': sum(j['work_wage']['amount'] for j in completed if 'work_wage' in j),
        'residents_with_production_cash_wages': sum(p['paid_jobs'] > 0 for p in people.values()),
        'arrived_trips': sum(t['status'] == 'arrived' for t in state.travels.values()),
        'food_by_site': {site: stock[site]['food'] for site in sorted(state.locations)
                         if 'food' in stock.get(site, {})},
        'food_owned_by_npcs': sum(p['personal_food'] or 0 for p in people.values()),
        'cove_fish_stock': stock[COVE]['fish_stock'],
        'cove_cash': stock[COVE]['coin_copper'],
        'cove_food': stock[COVE]['food'],
        'cove_food_sales': sum(t['stock_owner_id'] == COVE and t['resource'] == 'food'
                               for t in state.market_trades.values()),
        'cove_catches': sum(j['recipe_id'] == FISH_RECIPE for j in completed),
        'copper_total': total, 'copper_by_owner': balances,
        'people': people,
    }


def ledger(store):
    return tuple(store.db.execute(
        'SELECT seq, command_id, hash FROM events WHERE world_id=? ORDER BY seq', (WORLD,)))


def test_cove_market_twentyfour_hour_diagnostic(tmp_path):
    path = tmp_path / 'career-cove-day.sqlite'
    checkpoints = []
    with SQLiteEventStore(path) as store:
        clock = TimeEngine(store)
        gateway = create_session(store, clock, player_needs_enabled=True,
                                 career_cove_market=True)
        try:
            state = store.verify(WORLD)
            assert len(state.npcs) == 25 and len(state.locations) == 22
            initial_player_cash = state.resources[PLAYER]['coin_copper']
            initial_player_location = state.entities[PLAYER]['location_id']
            serial = 0
            for hour in CHECKPOINTS:
                target = hour * HOUR
                while state.time < target:
                    before = state.time
                    seconds = min(900, target - before)
                    serial += 1
                    assert serial <= 1000, 'bounded diagnostic cannot make progress'
                    gateway.wait(seconds, command_id=f'day-{serial}',
                                 expected_revision=state.revision)
                    state = store.load(WORLD)
                    assert before < state.time <= before + seconds
                    assert sum(v.get('coin_copper', 0) for v in state.resources.values()) == 58
                    store.snapshot(WORLD)
                row = measure(state)
                assert state.time == target
                assert state.resources[PLAYER]['coin_copper'] == initial_player_cash
                assert state.entities[PLAYER]['location_id'] == initial_player_location
                assert not any(t['buyer_id'] == PLAYER or t['seller_id'] == PLAYER
                               for t in state.market_trades.values())
                assert not any(j['npc_id'] == PLAYER for j in state.production_jobs.values())
                assert 0 <= row['cove_catches'] <= 1
                assert row['cove_fish_stock'] + row['cove_catches'] <= 1
                assert store.verify(WORLD).to_dict() == state.to_dict()
                if checkpoints:
                    for key in ('meals', 'all_sales', 'completed_jobs', 'arrived_trips',
                                'production_copper_wages'):
                        assert row[key] >= checkpoints[-1][key], key
                checkpoints.append(row)
                print('CAREER_DAY_CHECKPOINT ' + json.dumps(row, sort_keys=True), flush=True)
            assert store.db.execute('PRAGMA integrity_check').fetchone() == ('ok',)
            assert store.db.execute('PRAGMA foreign_key_check').fetchall() == []
            saved = ledger(store)
            print('CAREER_DAY_DIAGNOSTIC ' + json.dumps({
                'status': 'DIAGNOSTIC_ONLY',
                'hours': 24, 'wait_commands': serial, 'events': len(saved),
                'checkpoints': [{k: r[k] for k in (
                    'hour', 'hunger_100', 'meals', 'all_sales', 'completed_jobs',
                    'production_copper_wages', 'copper_total')} for r in checkpoints],
            }, sort_keys=True), flush=True)
        finally:
            clock.close_session(WORLD)
    with SQLiteEventStore(path) as reopened:
        assert reopened.verify(WORLD).to_dict() == state.to_dict()
        assert ledger(reopened) == saved
