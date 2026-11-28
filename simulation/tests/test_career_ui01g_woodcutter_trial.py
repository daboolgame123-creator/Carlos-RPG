"""Prepared 01G-A real-village woodcutter acceptance, gated on 01F."""
from pathlib import Path
import sys

from carlos_sim import SQLiteEventStore, TimeEngine

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'scenarios' / 'test_village'))
from play_physical_supply import WORLD, PLAYER
from play_village_browser import BrowserPlaySession
from play_village_local import create_session
from play_village_woodcutter_genesis import FOREST, FOREST_ROUTE, WOOD_RECIPE, WOOD_SECONDS


def copper(state):
    return sum(stock.get('coin_copper', 0) for stock in state.resources.values())


def rows(store):
    return tuple(store.db.execute(
        'SELECT seq, command_id, payload, hash FROM events WHERE world_id=? ORDER BY seq',
        (WORLD,)))


def test_finite_woodcutting_in_actual_village(tmp_path):
    database = tmp_path / 'woodcutting.sqlite'
    with SQLiteEventStore(database) as store:
        clock = TimeEngine(store)
        gateway = create_session(store, clock, player_needs_enabled=True,
                                 career_woodcutter=True)
        ui = BrowserPlaySession(gateway)
        try:
            opening = store.verify(WORLD)
            assert opening.time == 0 and len(opening.npcs) == 7
            assert PLAYER not in opening.npcs and copper(opening) == 12
            assert opening.resources[PLAYER]['coin_copper'] == 2
            assert opening.resources[FOREST]['coin_copper'] == 2
            assert opening.resources[FOREST]['standing_timber'] == 1
            assert opening.resources[FOREST]['wood'] == 0
            assert opening.resources[FOREST]['axe'] == 1
            home_page = ui.page().decode('utf-8')
            assert WOOD_RECIPE not in home_page
            assert 'موقع قطع الأخشاب' in home_page
            assert FOREST_ROUTE in home_page

            def command(line):
                ui.command(line)
                assert 'رُفض الأمر' not in ui.notice, (line, ui.notice)
                state = store.verify(WORLD)
                assert copper(state) == 12
                return state

            command('اذهب ' + FOREST_ROUTE)
            assert WOOD_RECIPE not in ui.page().decode('utf-8')
            arrived = command('انتظر 60')
            assert arrived.entities[PLAYER]['location_id'] == FOREST
            assert 'ابدأ العمل: حطاب' in ui.page().decode('utf-8')
            started = command('اعمل ' + WOOD_RECIPE)
            job_id, = set(started.production_jobs) - set(arrived.production_jobs)
            job = started.production_jobs[job_id]
            assert job['npc_id'] == PLAYER and job['due'] == arrived.time + WOOD_SECONDS
            assert started.resources[FOREST]['standing_timber'] == 0
            assert started.resources[FOREST]['wood'] == 0
            assert started.resources[PLAYER]['coin_copper'] == 2
            assert 'work_wage' not in job

            early = command('انتظر ' + str(WOOD_SECONDS - 1))
            assert early.production_jobs[job_id]['status'] == 'running'
            assert 'work_wage' not in early.production_jobs[job_id]
            assert early.resources[FOREST]['wood'] == 0
            final = command('انتظر 1')
            completed = final.production_jobs[job_id]
            assert completed['status'] == 'completed'
            assert completed['finished_at'] == job['due']
            assert completed['output_after'] - completed['output_before'] == 1
            assert completed['work_wage']['amount'] == 2
            assert completed['work_wage']['paid_at'] == completed['finished_at']
            assert final.resources[PLAYER]['coin_copper'] == 4
            assert final.resources[FOREST]['coin_copper'] == 0
            assert final.resources[FOREST]['wood'] == 1
            assert final.resources[FOREST]['standing_timber'] == 0
            assert copper(final) == 12
            event_rows = rows(store)
            ui.command('اعمل ' + WOOD_RECIPE)
            assert 'رُفض الأمر' in ui.notice
            assert rows(store) == event_rows
            assert store.verify(WORLD).to_dict() == final.to_dict()
            store.snapshot(WORLD)
            assert store.load(WORLD).to_dict() == final.to_dict()
            assert store.db.execute('PRAGMA integrity_check').fetchone() == ('ok',)
        finally:
            clock.close_session(WORLD)
    with SQLiteEventStore(database) as reopened:
        assert reopened.verify(WORLD).to_dict() == final.to_dict()
        assert rows(reopened) == event_rows
