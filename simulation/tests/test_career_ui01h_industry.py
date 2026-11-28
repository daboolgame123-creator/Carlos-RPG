"""01H: both player professions use the actual Arabic browser and engine."""
import json
from pathlib import Path
import sys

from carlos_sim import SQLiteEventStore, TimeEngine

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'scenarios' / 'test_village'))
from play_physical_supply import WORLD, PLAYER
from play_village_browser import BrowserPlaySession
from play_village_local import create_session
from play_village_industry_genesis import (
    MINE, FORGE, MINE_RECIPE, FORGE_RECIPE, MINE_SECONDS, FORGE_SECONDS, INDUSTRY_COPPER,
)


def _copper(state):
    return sum(s.get('coin_copper', 0) for s in state.resources.values())


def _rows(store):
    return tuple(store.db.execute(
        'SELECT seq, command_id, payload, hash FROM events WHERE world_id=? ORDER BY seq',
        (WORLD,)))


def test_industrial_player_jobs(tmp_path):
    path = tmp_path / 'industry.sqlite'
    with SQLiteEventStore(path) as store:
        clock = TimeEngine(store)
        gateway = create_session(store, clock, player_needs_enabled=True,
                                 career_industry=True)
        ui = BrowserPlaySession(gateway)
        try:
            opening = store.verify(WORLD)
            assert _copper(opening) == INDUSTRY_COPPER == 16
            assert opening.resources[PLAYER]['coin_copper'] == 0
            assert opening.resources[MINE]['iron_ore'] == 0
            assert opening.resources[FORGE]['iron_fitting'] == 0
            assert MINE_RECIPE not in ui.page().decode('utf-8')
            assert FORGE_RECIPE not in ui.page().decode('utf-8')
            assert PLAYER not in opening.npcs

            def command(line):
                ui.command(line)
                assert 'رُفض الأمر' not in ui.notice, (line, ui.notice)
                state = store.verify(WORLD)
                assert _copper(state) == INDUSTRY_COPPER
                return state

            def rejected(recipe):
                before = _rows(store)
                ui.command('اعمل ' + recipe)
                assert 'رُفض الأمر' in ui.notice
                assert _rows(store) == before

            def work(recipe, seconds, site, output, inputs):
                before = store.verify(WORLD)
                started = command('اعمل ' + recipe)
                ids = [k for k, j in started.production_jobs.items()
                       if k not in before.production_jobs and j['npc_id'] == PLAYER]
                job_id, = ids
                job = started.production_jobs[job_id]
                assert job['due'] == before.time + seconds
                for item in inputs:
                    assert started.resources[site][item] == before.resources[site][item] - 1
                assert started.resources[site][output] == before.resources[site][output]
                almost = command('انتظر ' + str(seconds - 1))
                assert almost.production_jobs[job_id]['status'] == 'running'
                assert 'work_wage' not in almost.production_jobs[job_id]
                assert almost.resources[PLAYER]['coin_copper'] == before.resources[PLAYER]['coin_copper']
                finished = command('انتظر 1')
                job = finished.production_jobs[job_id]
                assert job['status'] == 'completed'
                assert job['output_after'] - job['output_before'] == 1
                assert job['work_wage']['amount'] == 2
                assert job['work_wage']['paid_at'] == job['finished_at'] == job['due']
                assert finished.resources[PLAYER]['coin_copper'] == before.resources[PLAYER]['coin_copper'] + 2
                assert finished.resources[site]['coin_copper'] == 0
                rejected(recipe)
                return finished

            rejected(MINE_RECIPE)
            command('اذهب home-mine')
            command('انتظر 60')
            assert 'ابدأ العمل: عامل منجم' in ui.page().decode('utf-8')
            mined = work(MINE_RECIPE, MINE_SECONDS, MINE, 'iron_ore', ('iron_ore_reserve',))
            assert mined.resources[MINE]['iron_ore'] == 1
            rejected(FORGE_RECIPE)
            command('اذهب mine-forge')
            command('انتظر 30')
            assert 'ابدأ العمل: حداد' in ui.page().decode('utf-8')
            final = work(FORGE_RECIPE, FORGE_SECONDS, FORGE, 'iron_fitting', ('iron_ore', 'charcoal'))
            assert final.resources[FORGE]['iron_fitting'] == 1
            assert final.resources[FORGE]['iron_ore'] == final.resources[FORGE]['charcoal'] == 0
            assert final.resources[PLAYER]['coin_copper'] == 4
            assert final.resources[MINE]['iron_ore'] == 1
            rows = _rows(store)
            assert sum(json.loads(row[2])['event_type'] == 'ProductionWagePaid'
                       for row in rows) == 2
            store.snapshot(WORLD)
            assert store.load(WORLD).to_dict() == final.to_dict()
            assert store.db.execute('PRAGMA integrity_check').fetchone() == ('ok',)
        finally:
            clock.close_session(WORLD)
    with SQLiteEventStore(path) as reopened:
        assert reopened.verify(WORLD).to_dict() == final.to_dict()
        assert _rows(reopened) == rows
