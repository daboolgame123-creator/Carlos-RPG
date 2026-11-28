"""01G-B candidate: real player wood supplies an autonomous village industry.

Use only the existing browser player gateway and time advancement. Preserve
full-life needs, locally earned wages, ownership and real travel. The branch
is prepared, not verified, until the preceding 01F and 01G-A gates pass.
"""
import json
from pathlib import Path
import sys

from carlos_sim import SQLiteEventStore, TimeEngine

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'scenarios' / 'test_village'))
from play_physical_supply import WORLD, PLAYER
from play_village_browser import BrowserPlaySession
from play_village_local import create_session
from play_village_woodcutter_genesis import FOREST, FOREST_ROUTE, WOOD_RECIPE, WOOD_SECONDS
from play_village_charcoal_genesis import (
    KILN, KILN_ROUTE, KEEPER, BURNER, CHARCOAL_RECIPE, CHARCOAL_SECONDS,
)

LIMIT = 10800


def _rows(store):
    return tuple(store.db.execute(
        'SELECT seq, command_id, payload, hash FROM events WHERE world_id=? ORDER BY seq',
        (WORLD,)))


def _copper(state):
    return sum(stock.get('coin_copper', 0) for stock in state.resources.values())


def test_actual_village_player_wood_to_autonomous_charcoal(tmp_path):
    database = tmp_path / 'charcoal.sqlite'
    with SQLiteEventStore(database) as store:
        clock = TimeEngine(store)
        gateway = create_session(store, clock, player_needs_enabled=True,
                                 career_charcoal=True)
        ui = BrowserPlaySession(gateway)
        try:
            opening = store.verify(WORLD)
            assert len(opening.npcs) == 9 and PLAYER not in opening.npcs
            assert opening.time == 0 and _copper(opening) == 12
            assert opening.resources[PLAYER]['coin_copper'] == 0
            assert opening.resources[FOREST]['coin_copper'] == 2
            assert opening.resources[BURNER]['coin_copper'] == 1
            assert opening.resources[KILN]['coin_copper'] == 1
            assert opening.resources[FOREST]['standing_timber'] == 1
            assert opening.resources[FOREST]['wood'] == 0
            assert opening.resources[BURNER]['wood'] == 0
            assert opening.resources[KILN]['wood'] == opening.resources[KILN]['charcoal'] == 0
            assert opening.market_stalls[FOREST]['keeper_id'] == KEEPER
            assert not opening.market_trades

            def command(line):
                ui.command(line)
                assert 'رُفض الأمر' not in ui.notice, (line, ui.notice)
                s = store.load(WORLD)
                assert _copper(s) == 12
                return s

            command('اذهب ' + FOREST_ROUTE)
            arrived = command('انتظر 60')
            assert arrived.entities[PLAYER]['location_id'] == FOREST
            page = ui.page().decode('utf-8')
            assert 'ابدأ العمل: حطاب' in page
            assert 'فرن الفحم' in page and KILN_ROUTE in page
            assert not any(t['resource'] == 'wood' for t in arrived.market_trades.values())

            started = command('اعمل ' + WOOD_RECIPE)
            job_id, = set(started.production_jobs) - set(arrived.production_jobs)
            job = started.production_jobs[job_id]
            assert job['npc_id'] == PLAYER and job['due'] == arrived.time + WOOD_SECONDS
            assert started.resources[FOREST]['standing_timber'] == 0
            almost = command('انتظر ' + str(WOOD_SECONDS - 1))
            assert almost.production_jobs[job_id]['status'] == 'running'
            assert 'work_wage' not in almost.production_jobs[job_id]
            assert almost.resources[FOREST]['wood'] == 0
            assert almost.resources[PLAYER]['coin_copper'] == 0
            assert almost.resources[KILN]['charcoal'] == 0
            assert not any(t['resource'] == 'wood' for t in almost.market_trades.values())

            state = command('انتظر 1')
            paid = state.production_jobs[job_id]
            assert paid['status'] == 'completed'
            assert paid['output_after'] - paid['output_before'] == 1
            assert paid['work_wage']['amount'] == 2
            assert paid['work_wage']['paid_at'] == paid['finished_at'] == job['due']
            assert state.resources[PLAYER]['coin_copper'] == 2

            def charcoal_jobs(s):
                return [j for j in s.production_jobs.values()
                        if j['recipe_id'] == CHARCOAL_RECIPE]

            while state.time < LIMIT and not any(
                    j['status'] == 'completed' for j in charcoal_jobs(state)):
                state = command('انتظر ' + str(min(180, LIMIT - state.time)))
                store.snapshot(WORLD)

            trades = [t for t in state.market_trades.values() if t['resource'] == 'wood']
            burns = charcoal_jobs(state)
            trace = {
                'time': state.time, 'wood_sales': len(trades),
                'charcoal_jobs': [(j['npc_id'], j['status']) for j in burns],
                'burner_location': state.entities[BURNER]['location_id'],
                'burner_needs': state.npcs[BURNER]['needs'],
                'forest_wood': state.resources[FOREST]['wood'],
                'burner_wood': state.resources[BURNER]['wood'],
                'kiln_wood': state.resources[KILN]['wood'],
                'burner_trips': [dict(t) for t in state.travels.values() if t['npc_id'] == BURNER],
                'keeper_location': state.entities[KEEPER]['location_id'],
                'wood_quotes': [dict(o) for o in state.market_offers.values() if o['resource'] == 'wood'],
            }
            assert len(trades) == 1 and len(burns) == 1, json.dumps(trace, ensure_ascii=False, default=str)
            trade, = trades
            burn, = burns
            assert (trade['buyer_id'], trade['seller_id'], trade['stock_owner_id'],
                    trade['site_id'], trade['quantity'], trade['total_paid']) == (
                        BURNER, KEEPER, FOREST, FOREST, 1, 1)
            assert trade['executed_at'] >= paid['finished_at']
            assert (trade['goods_source_before'], trade['goods_source_after'],
                    trade['goods_target_before'], trade['goods_target_after']) == (1, 0, 0, 1)
            assert burn['npc_id'] == BURNER and burn['status'] == 'completed', trace
            assert burn['due'] - burn['started_at'] == CHARCOAL_SECONDS
            assert burn['finished_at'] == burn['due']
            assert burn['output_after'] - burn['output_before'] == 1
            assert burn['work_wage']['worker_id'] == BURNER and burn['work_wage']['amount'] == 1
            assert burn['work_wage']['paid_at'] == burn['finished_at']

            trips = [t for t in state.travels.values()
                     if t['npc_id'] == BURNER and t['status'] == 'arrived']
            assert any(t['destination'] == FOREST and t['arrived_at'] <= trade['executed_at']
                       for t in trips), trace
            returns = [t for t in trips if t['destination'] == KILN
                       and trade['executed_at'] <= t['arrived_at'] <= burn['started_at']]
            assert returns, trace
            event_rows = _rows(store)
            events = [json.loads(row[2]) for row in event_rows]
            deposits = [e for e in events if e['event_type'] == 'WorkshopMaterialDeposited'
                        and e['actor_id'] == BURNER and e['data']['site_id'] == KILN]
            deposit, = deposits
            assert deposit['data'] == {'site_id': KILN, 'resource': 'wood', 'quantity': 1}
            assert min(t['arrived_at'] for t in returns) <= deposit['time'] <= burn['started_at']
            assert any(e['event_type'] == 'ProductionStarted' and e['actor_id'] == BURNER
                       and e['cause'].startswith('autonomous production:') for e in events)
            assert state.resources[FOREST]['standing_timber'] == 0
            assert state.resources[FOREST]['wood'] == state.resources[BURNER]['wood'] == 0
            assert state.resources[KILN]['wood'] == 0 and state.resources[KILN]['charcoal'] == 1
            assert state.resources[FOREST]['coin_copper'] == 1
            assert state.resources[KILN]['coin_copper'] == 0
            assert state.resources[BURNER]['coin_copper'] == 1
            assert state.resources[PLAYER]['coin_copper'] == 2
            assert _copper(state) == 12 and PLAYER not in state.npcs

            ui.command('اعمل ' + WOOD_RECIPE)
            assert 'رُفض الأمر' in ui.notice
            assert _rows(store) == event_rows
            assert store.verify(WORLD).to_dict() == state.to_dict()
            store.snapshot(WORLD)
            assert store.load(WORLD).to_dict() == state.to_dict()
            assert store.db.execute('PRAGMA integrity_check').fetchone() == ('ok',)
        finally:
            clock.close_session(WORLD)

    with SQLiteEventStore(database) as reopened:
        assert reopened.verify(WORLD).to_dict() == state.to_dict()
        assert _rows(reopened) == event_rows
