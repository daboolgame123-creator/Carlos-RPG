"""Candidate causal test: player loaf -> independent sale -> physical cash return.

Focused test-only genesis, NOT the seven-NPC playable demo configuration.
Uses the existing market, courier and production rules, no manually driven NPC.
"""
from dataclasses import replace
import json
from pathlib import Path
import sys

import pytest
from carlos_sim import DomainEvent, LivingWorldEngine, PlayerGateway, SQLiteEventStore, TimeEngine
from carlos_sim.store import InvalidEvent

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'scenarios' / 'test_village'))
from play_physical_supply import WORLD, PLAYER, seed_physical_supply

RECIPE = 'carlos-paid-baking'
CASH = 'coin_copper'
LIMIT = 4000


def _seed(store, local_buyer, *, signed_grain=False, farm_grain=0):
    if type(signed_grain) is not bool or type(farm_grain) is not int or farm_grain not in (0, 1):
        raise ValueError('bounded test-only grain contract options')
    if farm_grain and not signed_grain:
        raise ValueError('farm allocation requires a signed grain contract')
    def prepare(events):
        # Isolate provenance: no opening food, no other bakery recipe, no crops.
        # This is not a change to Basim's playable-demo behavior.
        changed = []
        for e in events:
            d = e.data
            if e.event_type == 'ProductionRecipeConfigured' and d['id'] == 'grain-to-bread':
                continue
            if e.event_type == 'EntityCreated':
                if d['id'] == PLAYER:
                    e = replace(e, data={**d, 'location_id': 'bakery'})
                elif d['id'] == 'adel' and not local_buyer:
                    e = replace(e, data={**d, 'location_id': 'home'})
            if e.event_type == 'ResourceChanged':
                key = d['owner_id'], d['resource']
                amounts = {(PLAYER, CASH): 8, ('bakery', 'grain'): 2 - farm_grain,
                           ('farm', 'grain'): farm_grain}
                if key in amounts:
                    e = replace(e, data={**d, 'current': amounts[key]})
            if e.event_type == 'SupplyCircuitConfigured':
                for owner, amount in (('bakery', 2), ('farm', 0), ('huda', 0)):
                    changed.append(DomainEvent('ResourceChanged', None, 'bounded genesis cash allocation', 0, {
                        'owner_id': owner, 'resource': CASH, 'previous': None,
                        'current': amount, 'source': 'initialization',
                    }))
                changed.append(DomainEvent('ProductionRecipeConfigured', None, 'bounded player contract', 0, {
                    'id': RECIPE, 'site_id': 'bakery', 'role': 'baker',
                    'input_resource': 'grain', 'input_amount': 1,
                    'output_resource': 'food', 'output_amount': 1,
                    'tool_resource': 'oven', 'duration_seconds': 90,
                    'player_worker_id': PLAYER, 'wage_coin': 2,
                }))
                e = replace(e, data={**d, 'period_seconds': 1800})
            changed.append(e)
            if signed_grain and e.event_type == 'SupplyCircuitConfigured':
                changed.append(DomainEvent('GrainPurchaseSigned', None,
                    'trusted prospective actual grain purchase', 0,
                    {'courier_id': 'huda', 'unit_price': 1}))
        events[:] = changed
    seed_physical_supply(store, water=0, seed=0, personal_food=0,
                         initial_market_food=0, playable_demo=True,
                         trusted_genesis_hook=prepare)


def _rows(store):
    return tuple(store.db.execute('SELECT seq, command_id, payload, hash FROM events WHERE world_id=? ORDER BY seq', (WORLD,)))


def _copper(state):
    return sum(s.get(CASH, 0) for s in state.resources.values())


@pytest.mark.parametrize('local_buyer', [True, False])
def test_player_loaf_sale_must_physically_refill_bakery(tmp_path, local_buyer):
    database = tmp_path / 'physical-payroll.sqlite'
    with SQLiteEventStore(database) as store:
        _seed(store, local_buyer)
        opening = store.verify(WORLD)
        assert _copper(opening) == 12
        assert opening.resources['bakery'][CASH] == 2
        assert opening.resources['market']['food'] == opening.resources['bakery']['food'] == 0
        assert opening.resources['market'][CASH] == opening.resources['farm'][CASH] == opening.resources['huda'][CASH] == 0
        assert opening.resources['adel'][CASH] == 2
        assert not opening.production_jobs and not opening.market_trades
        clock = TimeEngine(store)
        clock.open_session(WORLD)
        try:
            gateway = PlayerGateway(store, clock, world_id=WORLD, player_id=PLAYER,
                engine=LivingWorldEngine(store, clock, max_events_per_advance=5000,
                    navigation_enabled=True, routines_enabled=True, economic_enabled=True,
                    agriculture_enabled=True, economy_only_enabled=True,
                    supply_enabled=True, consumption_enabled=True))

            def wait(seconds, name):
                gateway.wait(seconds, command_id=name, expected_revision=store.load(WORLD).revision)
                return store.load(WORLD)

            start = gateway.work(RECIPE, command_id='first-bake', expected_revision=opening.revision)
            job_id = start.details['job_id']
            almost = wait(89, 'before-bake')
            assert almost.production_jobs[job_id]['status'] == 'running'
            assert not almost.market_trades
            assert almost.resources[PLAYER][CASH] == 8
            done = wait(1, 'complete-bake')
            assert done.production_jobs[job_id]['work_wage']['amount'] == 2
            assert done.resources['bakery'][CASH] == 0
            assert done.resources['bakery']['grain'] == 1
            assert done.resources[PLAYER][CASH] == 10
            assert len(done.production_jobs) == 1
            assert _copper(done) == 12
            # Stop after the first returned coin. One parcel per tour means a
            # two-copper sale need not fund a two-copper wage immediately.
            state = done
            while state.time < LIMIT and state.resources['bakery'][CASH] == 0:
                state = wait(min(180, LIMIT - state.time), f'cash-trace-{state.time}')
                assert _copper(state) == 12
                store.snapshot(WORLD)
            events = [(seq, json.loads(payload)) for seq, _, payload, _ in _rows(store)]
            food_picks = [seq for seq, e in events if e['event_type'] == 'SupplyCargoPicked'
                          and e['actor_id'] == 'huda' and e['data']['resource'] == 'food']
            food_drops = [seq for seq, e in events if e['event_type'] == 'SupplyCargoDelivered'
                          and e['actor_id'] == 'huda' and e['data']['resource'] == 'food']
            wage_events = [seq for seq, e in events if e['event_type'] == 'ProductionWagePaid'
                           and e['data']['job_id'] == job_id]
            assert len(food_picks) == len(food_drops) == len(wage_events) == 1
            assert wage_events[0] < food_picks[0] < food_drops[0]

            def physical_leg(pick, drop, origin, destination):
                journeys = [e for seq, e in events if pick < seq < drop
                            and e['event_type'] == 'NPCTravelStarted'
                            and e['actor_id'] == 'huda']
                assert len(journeys) == 1
                journey = journeys[0]['data']
                assert (journey['origin'], journey['destination']) == (origin, destination)
                travel = state.travels[journey['id']]
                assert travel['status'] == 'arrived' and travel['arrived_at'] == journey['due']
                assert journey['due'] - journeys[0]['time'] == state.routes[journey['route_id']]['seconds']

            physical_leg(food_picks[0], food_drops[0], 'bakery', 'market')
            cash_picks = [seq for seq, e in events if e['event_type'] == 'SupplyCargoPicked'
                          and e['actor_id'] == 'huda' and e['data']['resource'] == CASH]
            cash_drops = [seq for seq, e in events if e['event_type'] == 'SupplyCargoDelivered'
                          and e['actor_id'] == 'huda' and e['data']['resource'] == CASH]
            if local_buyer:
                assert len(state.market_trades) == 1
                trade = next(iter(state.market_trades.values()))
                assert trade['buyer_id'] == 'adel' and trade['stock_owner_id'] == 'market'
                assert trade['quantity'] == 1 and trade['total_paid'] == 2
                assert trade['executed_at'] >= 90
                sales = [seq for seq, e in events if e['event_type'] == 'MarketTradeExecuted']
                assert len(sales) == 1 and cash_picks and cash_drops
                assert food_drops[0] < sales[0] < cash_picks[0] < cash_drops[0]
                physical_leg(cash_picks[0], cash_drops[0], 'market', 'bakery')
                assert trade['goods_source_before'] - trade['goods_source_after'] == 1
                assert trade['pay_source_before'] - trade['pay_source_after'] == 2
                assert trade['pay_target_after'] - trade['pay_target_before'] == 2
                assert state.resources['bakery'][CASH] == 1
                assert state.resources['market'][CASH] == 1
                assert state.resources['adel'][CASH] == 0
                assert len(state.consumptions) == 1
                meal = next(iter(state.consumptions.values()))
                assert meal['npc_id'] == 'adel' and meal['location_id'] == 'market'
                assert meal['consumed_at'] >= trade['executed_at']
            else:
                assert not state.market_trades and not cash_picks and not cash_drops
                assert state.resources['bakery'][CASH] == 0
                assert state.resources['adel'][CASH] == 2
                assert state.resources['market']['food'] == 1
                assert not state.consumptions
            assert state.resources['bakery']['grain'] == 1
            before = store.verify(WORLD)
            rows = _rows(store)
            with pytest.raises(InvalidEvent, match='wage to be locally funded'):
                gateway.work(RECIPE, command_id='unfunded-next-bake', expected_revision=before.revision)
            assert store.verify(WORLD).to_dict() == before.to_dict()
            assert _rows(store) == rows
            assert _copper(before) == 12

            # A second returned coin is not necessarily retained by the
            # bakery. Observe the existing one-coin operating reserve and
            # the actual onward farm remittance, without changing policy.
            if local_buyer:
                while state.time < LIMIT:
                    state = wait(min(180, LIMIT - state.time), f'second-return-{state.time}')
                    assert _copper(state) == 12
                    store.snapshot(WORLD)
                events = [(seq, json.loads(payload)) for seq, _, payload, _ in _rows(store)]
                cash_picks = [seq for seq, e in events if e['event_type'] == 'SupplyCargoPicked'
                              and e['actor_id'] == 'huda' and e['data']['resource'] == CASH]
                cash_drops = [seq for seq, e in events if e['event_type'] == 'SupplyCargoDelivered'
                              and e['actor_id'] == 'huda' and e['data']['resource'] == CASH]
                assert len(cash_picks) == len(cash_drops) == 3
                for pick, drop, origin, dest in zip(cash_picks, cash_drops,
                        ('market', 'market', 'bakery'), ('bakery', 'bakery', 'farm')):
                    physical_leg(pick, drop, origin, dest)
                assert state.resources['market'][CASH] == 0
                assert state.resources['bakery'][CASH] == 1
                assert state.resources['farm'][CASH] == 1
                assert state.resources['huda'][CASH] == 0
                assert state.resources['bakery']['grain'] == 1
                assert len(state.production_jobs) == 1
                assert len(state.market_trades) == 1
                # Both sale coins were physically returned, but one onward
                # remittance leaves the bakery unable to fund a second job.
                final = store.verify(WORLD)
                final_rows = _rows(store)
                with pytest.raises(InvalidEvent, match='wage to be locally funded'):
                    gateway.work(RECIPE, command_id='still-unfunded-after-return', expected_revision=final.revision)
                assert store.verify(WORLD).to_dict() == final.to_dict()
                assert _rows(store) == final_rows
            settled = store.verify(WORLD)
            assert _copper(settled) == 12
            assert settled.resources[PLAYER][CASH] == 10
            assert settled.production_jobs[job_id]['work_wage'] == done.production_jobs[job_id]['work_wage']
            assert len(settled.production_jobs) == 1 and PLAYER not in settled.npcs
            rows = _rows(store)
            assert sum(json.loads(payload)['event_type'] == 'ProductionWagePaid'
                       for _, _, payload, _ in rows) == 1
            store.snapshot(WORLD)
            assert store.load(WORLD).to_dict() == settled.to_dict()
            assert store.db.execute('PRAGMA integrity_check').fetchone() == ('ok',)
        finally:
            clock.close_session(WORLD)
    with SQLiteEventStore(database) as reopened:
        assert reopened.verify(WORLD).to_dict() == settled.to_dict()
        assert reopened.load(WORLD).to_dict() == settled.to_dict()
        assert _rows(reopened) == rows
