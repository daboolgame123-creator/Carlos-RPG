"""02B real wage receipts and actual worker meals, from unchanged resources."""
from pathlib import Path
import json
import sys

import pytest

from carlos_sim import SQLiteEventStore, TimeEngine
from carlos_sim.production import recipe_inputs

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'scenarios' / 'test_village'))
from play_physical_supply import WORLD, PLAYER
from play_village_local import create_session
from play_village_aquifer_genesis import AQUIFER_COPPER
from play_village_earned_provisions_genesis import (
    BAKER, MERCHANT, COURIER, BAKER_RECIPE, FREIGHT_INTERVAL,
)


def total_food(s):
    return sum(b.get('food', 0) for b in s.resources.values()) + sum(
        c['remaining'] for c in s.courier_provisions.values())


def rows(store):
    return tuple(store.db.execute(
        'SELECT seq, command_id, payload, hash FROM events WHERE world_id=? ORDER BY seq',
        (WORLD,)))


@pytest.mark.parametrize('combined', [False, True], ids=['02B-payroll', '02D-shopping-payroll'])
def test_real_staple_workers_earn_local_food_without_new_stock(tmp_path, combined):
    with SQLiteEventStore(tmp_path / 'control.sqlite') as control:
        clock = TimeEngine(control)
        create_session(control, clock, player_needs_enabled=True, career_abundant_well=True)
        try:
            baseline = control.verify(WORLD).to_dict()
        finally:
            clock.close_session(WORLD)
    db = tmp_path / 'earned-provisions.sqlite'
    with SQLiteEventStore(db) as store:
        clock = TimeEngine(store)
        gateway = create_session(store, clock, player_needs_enabled=True,
                                 career_earned_provisions=not combined,
                                 career_regional_livelihoods=combined)
        try:
            assert gateway.engine.bounded_shopping_legs_enabled is combined
            assert gateway.engine.shopping_routes_enabled is combined
            assert gateway.engine.food_for_work_enabled is True
            assert gateway.engine.integrated_livelihoods_enabled is True
            opening = store.verify(WORLD)
            assert len(opening.npcs) == 29 and len(opening.locations) == 23
            assert opening.to_dict()['resources'] == baseline['resources']
            assert opening.to_dict()['npcs'] == baseline['npcs']
            assert opening.to_dict()['entities'] == baseline['entities']
            assert opening.production_recipes[BAKER_RECIPE]['wage_food'] == 1
            assert opening.market_stalls['market']['food_wage_sales_required'] == 2
            assert not opening.supply_circuits[COURIER]['food_payroll']['receipts']
            assert opening.supply_circuits[COURIER]['food_payroll']['interval_seconds'] == FREIGHT_INTERVAL
            initial_food = total_food(opening)
            initial_wallet = dict(opening.resources[PLAYER])
            state = opening
            serial = 0

            def receipts():
                baker = [j for j in state.production_jobs.values()
                         if j['recipe_id'] == BAKER_RECIPE and 'food_wage' in j]
                merchant = [t for t in state.market_trades.values()
                            if t['site_id'] == 'market' and 'steward_food_wage' in t]
                courier = [r for r in state.supply_circuits[COURIER]['food_payroll']['receipts']
                           if r['payment'] is not None]
                return baker, merchant, courier

            def conserve():
                jobs = state.production_jobs.values()
                made = sum(state.production_recipes[j['recipe_id']]['output_amount']
                           for j in jobs if j['status'] == 'completed'
                           and state.production_recipes[j['recipe_id']]['output_resource'] == 'food')
                used = sum(q for j in jobs for item, q in recipe_inputs(
                           state.production_recipes[j['recipe_id']]) if item == 'food')
                consumed = sum(m['quantity'] for m in state.consumptions.values())
                assert total_food(state) + used + consumed == initial_food + made
                assert sum(b.get('coin_copper', 0) for b in state.resources.values()) == AQUIFER_COPPER

            for target in range(1800, 43201, 1800):
                while state.time < target:
                    serial += 1
                    before = (state.time, state.revision)
                    gateway.wait(target-state.time, expected_revision=state.revision,
                                 command_id=f'provisions-{serial}')
                    state = store.load(WORLD)
                    assert before < (state.time, state.revision)
                    assert state.time <= target
                    conserve()
                    store.snapshot(WORLD)
                earned = receipts()
                if all(earned) and all(
                        sum(m['quantity'] for m in state.consumptions.values()
                            if m['npc_id'] == who) > opening.resources[who]['food']
                        for who in (BAKER, MERCHANT, COURIER)):
                    break
            baker, merchant, courier = receipts()
            trace = json.dumps({
                'time': state.time, 'combined': combined, 'baker': [dict(j) for j in baker],
                'merchant': [dict(t) for t in merchant],
                'courier_payroll': dict(state.supply_circuits[COURIER]['food_payroll']),
                'food': {who: state.resources[who].get('food')
                         for who in (BAKER, MERCHANT, COURIER, 'market', 'bakery')},
                'needs': {who: dict(state.npcs[who]['needs'])
                          for who in (BAKER, MERCHANT, COURIER)},
                'meal_units': {who: sum(m['quantity'] for m in state.consumptions.values()
                                        if m['npc_id'] == who)
                               for who in (BAKER, MERCHANT, COURIER)},
            }, default=str)
            assert len(baker) == 1 and merchant and courier, trace
            paid = baker[0]['food_wage']
            assert baker[0]['npc_id'] == BAKER and baker[0]['status'] == 'completed'
            assert baker[0]['finished_at'] <= paid['paid_at']
            assert paid['worker_id'] == BAKER and paid['amount'] == 1
            assert paid['site_before'] - paid['site_after'] == paid['worker_after'] - paid['worker_before'] == 1
            for t in merchant:
                w = t['steward_food_wage']
                assert t['seller_id'] == MERCHANT and w['worker_id'] == MERCHANT
                assert w['site_before']-w['site_after'] == w['worker_after']-w['worker_before'] == 1
                assert sum(s['site_id'] == 'market' and s['seller_id'] == MERCHANT
                           and s['resource'] == 'food' and s['executed_at'] <= w['paid_at']
                           for s in state.market_trades.values()) >= 2
            saved = rows(store)
            events = [json.loads(row[2]) for row in saved]
            for r in courier:
                p = r['payment']
                assert r['delivered_at'] <= p['paid_at']
                assert p['source_before']-p['source_after'] == p['worker_after']-p['worker_before'] == 1
                assert any(e['event_type'] == 'SupplyCargoDelivered'
                           and e['actor_id'] == COURIER and e['data']['resource'] == 'food'
                           and e['time'] == r['delivered_at'] for e in events)
            for who, at in ((BAKER, paid['paid_at']),
                            (MERCHANT, merchant[0]['steward_food_wage']['paid_at']),
                            (COURIER, courier[0]['payment']['paid_at'])):
                assert any(m['npc_id'] == who and m['consumed_at'] >= at
                           for m in state.consumptions.values()), trace
                assert sum(m['quantity'] for m in state.consumptions.values()
                           if m['npc_id'] == who) > opening.resources[who]['food'], trace
            assert dict(state.resources[PLAYER]) == initial_wallet
            assert state.entities[PLAYER]['location_id'] == 'home'
            assert not any(t['buyer_id'] == PLAYER or t['seller_id'] == PLAYER
                           for t in state.market_trades.values())
            assert not any(j['npc_id'] == PLAYER for j in state.production_jobs.values())
            assert store.verify(WORLD).to_dict() == state.to_dict()
            store.snapshot(WORLD)
            assert store.db.execute('PRAGMA integrity_check').fetchone() == ('ok',)
            print('REGIONAL_EARNED_PROVISIONS ' + trace, flush=True)
        finally:
            clock.close_session(WORLD)
    with SQLiteEventStore(db) as reopened:
        assert reopened.verify(WORLD).to_dict() == state.to_dict()
        assert rows(reopened) == saved
