"""01K: actual plant, grow, harvest and cut planks via Arabic browser commands."""
import json
from pathlib import Path
import sys

from carlos_sim import SQLiteEventStore, TimeEngine

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'scenarios' / 'test_village'))
from play_physical_supply import WORLD, PLAYER
from play_village_browser import BrowserPlaySession
from play_village_local import create_session
from play_village_farm_carpentry_genesis import (
    FIELD, CARPENTRY, PLANT_RECIPE, HARVEST_RECIPE, CARPENTRY_RECIPE,
    GROWTH_SECONDS, TOTAL_COPPER,
)


def rows(store):
    return tuple(store.db.execute(
        'SELECT seq, command_id, payload, hash FROM events WHERE world_id=? ORDER BY seq',
        (WORLD,)))


def test_player_farming_and_carpentry(tmp_path):
    path = tmp_path / 'farm-carpentry.sqlite'
    with SQLiteEventStore(path) as store:
        clock = TimeEngine(store)
        gateway = create_session(store, clock, player_needs_enabled=True,
                                 career_farm_carpentry=True)
        ui = BrowserPlaySession(gateway)
        try:
            def read():
                state = store.load(WORLD)
                assert sum(s.get('coin_copper', 0) for s in state.resources.values()) == TOTAL_COPPER == 24
                return state

            def command(line):
                ui.command(line)
                assert 'رُفض الأمر' not in ui.notice, (line, ui.notice)
                return read()

            def reject(line):
                before = rows(store)
                ui.command(line)
                assert 'رُفض الأمر' in ui.notice
                assert rows(store) == before

            def work(recipe, seconds, site, material, output_amount):
                before = read()
                started = command('اعمل ' + recipe)
                jid, = [k for k, j in started.production_jobs.items()
                        if k not in before.production_jobs and j['npc_id'] == PLAYER]
                assert started.resources[site][material] == before.resources[site][material] - 1
                early = command('انتظر ' + str(seconds - 1))
                assert early.production_jobs[jid]['status'] == 'running'
                assert 'work_wage' not in early.production_jobs[jid]
                assert early.resources[PLAYER]['coin_copper'] == before.resources[PLAYER]['coin_copper']
                done = command('انتظر 1')
                job = done.production_jobs[jid]
                assert job['status'] == 'completed'
                assert job['output_after'] - job['output_before'] == output_amount
                assert job['work_wage']['amount'] == 2
                assert job['work_wage']['paid_at'] == job['due'] == job['finished_at']
                assert done.resources[PLAYER]['coin_copper'] == before.resources[PLAYER]['coin_copper'] + 2
                return done

            opening = store.verify(WORLD)
            assert len(opening.npcs) == 11 and PLAYER not in opening.npcs
            assert len(opening.locations) == 11
            assert opening.resources[FIELD]['seed'] == opening.resources[FIELD]['water'] == 1
            assert opening.resources[FIELD]['grain'] == opening.resources[FIELD]['crop_ready'] == 0
            assert opening.resources[CARPENTRY]['wood'] == 1
            assert opening.resources[CARPENTRY]['plank'] == 0
            reject('اعمل ' + PLANT_RECIPE)
            command('اذهب home-east-field')
            command('انتظر 120')
            page = ui.page().decode('utf-8')
            assert 'ابدأ العمل: زراعة البذور' in page and 'ابدأ العمل: حصاد القمح' in page
            reject('اعمل ' + HARVEST_RECIPE)
            planted = work(PLANT_RECIPE, 60, FIELD, 'seed', 1)
            plot = planted.farm_plots[FIELD]
            assert plot['status'] == 'growing'
            assert plot['due'] - planted.time == GROWTH_SECONDS
            assert planted.resources[FIELD]['water'] == 0
            assert planted.resources[FIELD]['crop_ready'] == 0
            reject('اعمل ' + HARVEST_RECIPE)
            almost = command('انتظر ' + str(GROWTH_SECONDS - 1))
            assert almost.farm_plots[FIELD]['status'] == 'growing'
            assert almost.resources[FIELD]['crop_ready'] == 0
            ripe = command('انتظر 1')
            assert ripe.farm_plots[FIELD]['matured'] == 1
            assert ripe.resources[FIELD]['crop_ready'] == 1
            assert ripe.resources[FIELD]['seed'] == 1
            harvested = work(HARVEST_RECIPE, 60, FIELD, 'crop_ready', 3)
            assert harvested.resources[FIELD]['grain'] == 3
            assert harvested.resources[FIELD]['coin_copper'] == 0
            reject('اعمل ' + HARVEST_RECIPE)
            command('اذهب home-east-field')
            command('انتظر 120')
            command('اذهب home-carpentry')
            command('انتظر 120')
            assert 'ابدأ العمل: نجار' in ui.page().decode('utf-8')
            final = work(CARPENTRY_RECIPE, 120, CARPENTRY, 'wood', 2)
            assert final.resources[CARPENTRY]['plank'] == 2
            assert final.resources[CARPENTRY]['wood'] == final.resources[CARPENTRY]['coin_copper'] == 0
            assert final.resources[PLAYER]['coin_copper'] == 6
            reject('اعمل ' + CARPENTRY_RECIPE)
            saved = rows(store)
            events = [json.loads(row[2]) for row in saved]
            assert len([e for e in events if e['event_type'] == 'CropGrowthStarted'
                        and e['data']['site_id'] == FIELD]) == 1
            assert len([j for j in final.production_jobs.values()
                        if j['npc_id'] == PLAYER and 'work_wage' in j]) == 3
            assert store.verify(WORLD).to_dict() == final.to_dict()
            store.snapshot(WORLD)
            assert store.db.execute('PRAGMA integrity_check').fetchone() == ('ok',)
        finally:
            clock.close_session(WORLD)
    with SQLiteEventStore(path) as reopened:
        assert reopened.verify(WORLD).to_dict() == final.to_dict()
        assert rows(reopened) == saved
