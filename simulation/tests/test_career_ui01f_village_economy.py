"""01F acceptance against the actual survival-enabled, seven-NPC village.

Not a forced economy-only fixture: only player commands advance time. A
failed bounded economic outcome is evidence, not a reason to weaken assertions.
"""
import json
from pathlib import Path
import sys

import pytest
from carlos_sim import SQLiteEventStore, TimeEngine

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'scenarios' / 'test_village'))
from play_physical_supply import WORLD, PLAYER
from play_village_browser import BrowserPlaySession
from play_village_local import create_session
from play_village_career_genesis import CAREER_RECIPE
from play_village_economic_genesis import CASH, BUYERS

LIMIT = 10800


def _copper(state):
    return sum(stock.get(CASH, 0) for stock in state.resources.values())


def _rows(store):
    return tuple(store.db.execute(
        'SELECT seq, command_id, payload, hash FROM events WHERE world_id=? ORDER BY seq',
        (WORLD,)))


def test_economic_profile_flags_are_exclusive_and_boolean(tmp_path):
    with SQLiteEventStore(tmp_path / 'invalid.sqlite') as store:
        clock = TimeEngine(store)
        with pytest.raises(ValueError, match='mutually exclusive'):
            create_session(store, clock, career_demo=True, career_economy=True)
        with pytest.raises(ValueError, match='trusted boolean'):
            create_session(store, clock, career_economy=1)


def test_actual_village_economic_cycle(tmp_path):
    database = tmp_path / 'economy.sqlite'
    with SQLiteEventStore(database) as store:
        clock = TimeEngine(store)
        gateway = create_session(store, clock, player_needs_enabled=True,
                                 career_economy=True)
        ui = BrowserPlaySession(gateway)
        try:
            opening = store.verify(WORLD)
            assert opening.time == 0 and len(opening.npcs) == 7 and PLAYER not in opening.npcs
            assert _copper(opening) == 12
            assert opening.resources[PLAYER][CASH] == 4
            assert opening.resources['bakery'][CASH] == 2
            assert all(opening.resources[buyer][CASH] == 2 for buyer in BUYERS)
            assert opening.resources['bakery']['grain'] == 5
            assert opening.resources['farm']['grain'] == 1
            assert opening.resources['bakery']['oven'] == 2
            assert opening.resources['market']['food'] == 0
            assert opening.resources['bakery']['food'] == 0
            assert opening.production_recipes[CAREER_RECIPE]['output_amount'] == 2
            assert 'player_worker_id' not in opening.production_recipes['grain-to-bread']
            assert opening.supply_circuits['huda']['grain_purchase']['unit_price'] == 1
            assert not opening.supply_circuits['huda']['grain_purchase']['receipts']

            def command(line):
                ui.command(line)
                assert 'رُفض الأمر' not in ui.notice, (line, ui.notice)
                state = store.load(WORLD)
                assert _copper(state) == 12
                return state

            assert CAREER_RECIPE not in ui.page().decode('utf-8')
            for line in ('اذهب home-market', 'انتظر 90', 'اذهب bakery-market', 'انتظر 40'):
                command(line)
            assert gateway.inspect().details['location_id'] == 'bakery'
            assert 'ابدأ العمل: خباز' in ui.page().decode('utf-8')

            def paid_work():
                before = store.load(WORLD)
                started = command('اعمل ' + CAREER_RECIPE)
                job_id, = set(started.production_jobs) - set(before.production_jobs)
                job = started.production_jobs[job_id]
                assert job['npc_id'] == PLAYER and job['due'] == before.time + 90
                assert job['input_before'] - job['input_after'] == 1
                assert started.resources[PLAYER][CASH] == before.resources[PLAYER][CASH]
                assert 'work_wage' not in job
                almost = command('انتظر 89')
                assert almost.production_jobs[job_id]['status'] == 'running'
                assert 'work_wage' not in almost.production_jobs[job_id]
                finished = command('انتظر 1')
                receipt = finished.production_jobs[job_id]
                assert receipt['status'] == 'completed'
                assert receipt['output_after'] - receipt['output_before'] == 2
                # Existing engine permits delayed payment when a real farm
                # remittance spends opening cash during the running job.
                # A completed, unpaid job is NOT a paid job. Stay on site
                # and require real cash to arrive within the same horizon.
                completion = finished
                if 'work_wage' not in receipt:
                    assert completion.resources['bakery'][CASH] < 2, {
                        'job': receipt, 'cash': dict(completion.resources['bakery']),
                        'carlos': dict(completion.resources[PLAYER]),
                        'grain_receipts': completion.supply_circuits['huda']['grain_purchase']['receipts'],
                    }
                    assert completion.resources[PLAYER][CASH] == before.resources[PLAYER][CASH]
                while finished.time < LIMIT and 'work_wage' not in receipt:
                    finished = command('انتظر ' + str(min(180, LIMIT - finished.time)))
                    receipt = finished.production_jobs[job_id]
                    store.snapshot(WORLD)
                assert 'work_wage' in receipt, {
                    'time': finished.time, 'job': receipt,
                    'cash': dict(finished.resources['bakery']),
                    'market_cash': finished.resources['market'][CASH],
                    'farm_cash': finished.resources['farm'][CASH],
                    'trades': len(finished.market_trades),
                    'grain_receipts': finished.supply_circuits['huda']['grain_purchase']['receipts'],
                }
                wage = receipt['work_wage']
                assert wage['worker_id'] == PLAYER and wage['amount'] == 2
                assert wage['site_before'] - wage['site_after'] == 2
                assert wage['worker_after'] - wage['worker_before'] == 2
                assert receipt['finished_at'] == job['due']
                assert job['due'] <= wage['paid_at'] <= finished.time
                if wage['paid_at'] > job['due']:
                    events = [json.loads(payload) for _, _, payload, _ in _rows(store)]
                    assert any(e['event_type'] == 'SupplyCargoDelivered'
                               and e['actor_id'] == 'huda' and e['data']['resource'] == CASH
                               and job['due'] < e['time'] <= wage['paid_at']
                               for e in events)
                assert finished.resources[PLAYER][CASH] == before.resources[PLAYER][CASH] + 2
                return job_id, finished

            first_id, first = paid_work()
            assert first.resources[PLAYER][CASH] == 6
            assert any(job['npc_id'] == 'basim' and job['recipe_id'] == 'grain-to-bread'
                       for job in first.production_jobs.values())
            state = first
            # Mixed bakery stock is fungible: this test proves an actual
            # shared economic cycle, not individual player-loaf provenance.
            def ready(s):
                return (s.resources['bakery'][CASH] >= 2
                        and s.resources['bakery']['grain'] >= 1
                        and any(r['received_at'] is not None for r in
                                s.supply_circuits['huda']['grain_purchase']['receipts'])
                        and sum(t['total_paid'] for t in s.market_trades.values()
                                if t['buyer_id'] in BUYERS and t['stock_owner_id'] == 'market') >= 4)

            while state.time < LIMIT and not ready(state):
                state = command('انتظر ' + str(min(180, LIMIT - state.time)))
                store.snapshot(WORLD)

            receipts = state.supply_circuits['huda']['grain_purchase']['receipts']
            trades = [trade for trade in state.market_trades.values()
                      if trade['buyer_id'] in BUYERS and trade['stock_owner_id'] == 'market']
            trace = {
                'time': state.time, 'bakery_cash': state.resources['bakery'][CASH],
                'bakery_grain': state.resources['bakery']['grain'],
                'farm_cash': state.resources['farm'][CASH],
                'market_cash': state.resources['market'][CASH],
                'courier_cash': state.resources['huda'][CASH],
                'trades': len(trades), 'receipts': len(receipts),
                'jobs': [(j['npc_id'], j['started_at'], j['status']) for j in state.production_jobs.values()],
                'first_paid_at': first.production_jobs[first_id]['work_wage']['paid_at'],
                'grain_receipts': [dict(r) for r in receipts],
                'sales_total': sum(t['total_paid'] for t in trades),
            }
            assert ready(state), json.dumps(trace, ensure_ascii=False, default=str)
            assert sum(t['total_paid'] for t in trades) >= 4, trace
            assert any(m['npc_id'] in BUYERS for m in state.consumptions.values()), trace
            assert state.resources['farm'][CASH] >= 1, trace
            receipt = next(r for r in receipts if r['received_at'] is not None)
            assert 0 <= receipt['delivered_at'] < receipt['loaded_at'] < receipt['received_at'] <= state.time
            events = [json.loads(payload) for _, _, payload, _ in _rows(store)]
            assert any(e['event_type'] == 'SupplyCargoDelivered' and e['actor_id'] == 'huda'
                       and e['data']['resource'] == 'grain' and e['time'] == receipt['delivered_at']
                       for e in events)
            cash_drops = [e for e in events if e['event_type'] == 'SupplyCargoDelivered'
                          and e['actor_id'] == 'huda' and e['data']['resource'] == CASH]
            assert len(cash_drops) >= 3
            assert any(e['time'] == receipt['received_at'] for e in cash_drops)
            second_id, final = paid_work()
            assert first_id != second_id
            assert final.resources[PLAYER][CASH] == 8
            assert _copper(final) == 12 and PLAYER not in final.npcs
            assert store.verify(WORLD).to_dict() == final.to_dict()
            rows = _rows(store)
            assert sum(json.loads(payload)['event_type'] == 'ProductionWagePaid'
                       and json.loads(payload)['data']['job_id'] in (first_id, second_id)
                       for _, _, payload, _ in rows) == 2
            store.snapshot(WORLD)
            assert store.load(WORLD).to_dict() == final.to_dict()
            assert store.db.execute('PRAGMA integrity_check').fetchone() == ('ok',)
        finally:
            clock.close_session(WORLD)

    with SQLiteEventStore(database) as reopened:
        assert reopened.verify(WORLD).to_dict() == final.to_dict()
        assert _rows(reopened) == rows
