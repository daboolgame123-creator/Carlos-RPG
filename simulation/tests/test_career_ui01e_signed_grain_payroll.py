"""Test whether existing signed grain terms permit a second real paid job.

Two matched isolated villages have 12 copper and two grain. One opening
unit belongs to the farm in the payable-grain arm rather than the bakery.
Only genuine delivered grain creates a farm claim. No runtime rule changes.
"""
import json

import pytest
from carlos_sim import LivingWorldEngine, PlayerGateway, SQLiteEventStore, TimeEngine
from carlos_sim.store import InvalidEvent
from test_career_ui01d_physical_payroll import WORLD, PLAYER, CASH, RECIPE, LIMIT, _seed, _rows, _copper


@pytest.mark.parametrize('farm_grain', [0, 1])
def test_signed_grain_payment_preserves_real_claims_and_bounded_payroll(tmp_path, farm_grain):
    database = tmp_path / 'signed-payroll.sqlite'
    with SQLiteEventStore(database) as store:
        _seed(store, True, signed_grain=True, farm_grain=farm_grain)
        opening = store.verify(WORLD)
        assert _copper(opening) == 12
        assert opening.resources['bakery']['grain'] + opening.resources['farm']['grain'] == 2
        assert opening.resources['farm']['grain'] == farm_grain
        assert opening.supply_circuits['huda']['grain_purchase']['unit_price'] == 1
        assert not opening.supply_circuits['huda']['grain_purchase']['receipts']
        clock = TimeEngine(store)
        clock.open_session(WORLD)
        try:
            gateway = PlayerGateway(store, clock, world_id=WORLD, player_id=PLAYER,
                engine=LivingWorldEngine(store, clock, max_events_per_advance=5000,
                    navigation_enabled=True, routines_enabled=True, economic_enabled=True,
                    agriculture_enabled=True, economy_only_enabled=True,
                    supply_enabled=True, consumption_enabled=True))

            def wait(seconds, command):
                gateway.wait(seconds, command_id=command, expected_revision=store.load(WORLD).revision)
                state = store.verify(WORLD)
                assert _copper(state) == 12
                return state

            first = gateway.work(RECIPE, command_id='first-job', expected_revision=opening.revision)
            first_id = first.details['job_id']
            first_paid = wait(90, 'first-due')
            assert first_paid.production_jobs[first_id]['work_wage']['amount'] == 2
            assert first_paid.resources['bakery'][CASH] == 0
            assert first_paid.resources[PLAYER][CASH] == 10
            state = first_paid
            while state.time < LIMIT:
                state = wait(min(180, LIMIT - state.time), f'circulation-{state.time}')
            assert len(state.market_trades) == 1 and len(state.consumptions) == 1
            trade = next(iter(state.market_trades.values()))
            assert trade['buyer_id'] == 'adel' and trade['total_paid'] == 2
            assert state.resources['market'][CASH] == state.resources['huda'][CASH] == 0
            assert state.resources['bakery']['grain'] == 1
            assert len(state.production_jobs) == 1
            receipts = state.supply_circuits['huda']['grain_purchase']['receipts']
            assert len(receipts) == farm_grain
            assert state.resources['farm'][CASH] == farm_grain
            assert state.resources['bakery'][CASH] == 2 - farm_grain
            events = [json.loads(payload) for _, _, payload, _ in _rows(store)]
            cash_drops = [e for e in events if e['event_type'] == 'SupplyCargoDelivered'
                          and e['actor_id'] == 'huda' and e['data']['resource'] == CASH]
            assert len(cash_drops) == 2 + farm_grain
            if farm_grain:
                receipt, = receipts
                assert 0 <= receipt['delivered_at'] < receipt['loaded_at'] < receipt['received_at'] <= state.time
                grain_drops = [e for e in events if e['event_type'] == 'SupplyCargoDelivered'
                               and e['actor_id'] == 'huda' and e['data']['resource'] == 'grain']
                assert len(grain_drops) == 1 and grain_drops[0]['time'] == receipt['delivered_at']
                assert cash_drops[-1]['time'] == receipt['received_at']
                rows = _rows(store)
                with pytest.raises(InvalidEvent, match='wage to be locally funded'):
                    gateway.work(RECIPE, command_id='unfunded-job', expected_revision=state.revision)
                assert store.verify(WORLD).to_dict() == state.to_dict()
                assert _rows(store) == rows
            else:
                # Both sale coins remained with the bakery because no farm
                # ever delivered grain. A second wage is now genuinely funded.
                second = gateway.work(RECIPE, command_id='second-job', expected_revision=state.revision)
                second_id = second.details['job_id']
                almost = wait(89, 'second-before-due')
                assert almost.production_jobs[second_id]['status'] == 'running'
                assert 'work_wage' not in almost.production_jobs[second_id]
                assert almost.resources[PLAYER][CASH] == 10
                state = wait(1, 'second-due')
                wage = state.production_jobs[second_id]['work_wage']
                assert wage['amount'] == 2 and wage['worker_id'] == PLAYER
                assert wage['paid_at'] == state.production_jobs[second_id]['finished_at']
                assert wage['site_before'] == 2 and wage['site_after'] == 0
                assert state.resources[PLAYER][CASH] == 12
                assert state.resources['bakery']['grain'] == 0
                rows = _rows(store)
                with pytest.raises(InvalidEvent):
                    gateway.work(RECIPE, command_id='third-job', expected_revision=state.revision)
                assert store.verify(WORLD).to_dict() == state.to_dict() and _rows(store) == rows
            final = store.verify(WORLD)
            assert _copper(final) == 12
            assert PLAYER not in final.npcs
            assert sum('work_wage' in j for j in final.production_jobs.values()) == 2 - farm_grain
            rows = _rows(store)
            store.snapshot(WORLD)
            assert store.load(WORLD).to_dict() == final.to_dict()
            assert store.db.execute('PRAGMA integrity_check').fetchone() == ('ok',)
        finally:
            clock.close_session(WORLD)
    with SQLiteEventStore(database) as reopened:
        assert reopened.verify(WORLD).to_dict() == final.to_dict()
        assert _rows(reopened) == rows
