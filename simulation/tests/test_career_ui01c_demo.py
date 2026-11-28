"""CAREER-UI-01C: opt-in real demo with finite opening payroll and tools."""
from pathlib import Path
import sys

from carlos_sim import SQLiteEventStore, TimeEngine

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'scenarios' / 'test_village'))
from play_physical_supply import WORLD, PLAYER, seed_physical_supply
from play_village_local import create_session
from play_village_browser import BrowserPlaySession
from play_village_career_genesis import CAREER_RECIPE, CAREER_GRAIN, CAREER_OVENS, CAREER_PAYROLL, CAREER_WAGE


def _rows(store):
    return tuple(store.db.execute('SELECT seq, command_id, payload, hash FROM events WHERE world_id=? ORDER BY seq', (WORLD,)))


def _copper(state):
    return sum(stock.get('coin_copper', 0) for stock in state.resources.values())


def test_default_session_keeps_original_genesis(tmp_path):
    with SQLiteEventStore(tmp_path / 'reference.sqlite') as reference:
        seed_physical_supply(reference, personal_food=2, harvest_yield=3,
                             initial_market_food=2, playable_demo=True, player_needs_enabled=True)
        with SQLiteEventStore(tmp_path / 'default.sqlite') as store:
            clock = TimeEngine(store)
            create_session(store, clock, player_needs_enabled=True)
            try:
                assert store.verify(WORLD).to_dict() == reference.verify(WORLD).to_dict()
                assert _rows(store) == _rows(reference)
                assert CAREER_RECIPE not in store.load(WORLD).production_recipes
            finally:
                clock.close_session(WORLD)


def test_career_demo_work_is_bounded_and_npc_is_independent(tmp_path):
    database = tmp_path / 'career.sqlite'
    with SQLiteEventStore(database) as store:
        clock = TimeEngine(store)
        gateway = create_session(store, clock, player_needs_enabled=True, career_demo=True)
        ui = BrowserPlaySession(gateway)
        try:
            opening = store.verify(WORLD)
            assert opening.time == 0 and len(opening.npcs) == 7 and PLAYER not in opening.npcs
            assert _copper(opening) == 12
            assert opening.resources[PLAYER]['coin_copper'] == 10 - CAREER_PAYROLL
            assert opening.resources['bakery']['coin_copper'] == CAREER_PAYROLL
            assert opening.resources['bakery']['grain'] == CAREER_GRAIN
            assert opening.resources['bakery']['oven'] == CAREER_OVENS
            assert opening.resources['bakery']['food'] == 0
            assert 'player_worker_id' not in opening.production_recipes['grain-to-bread']
            assert opening.production_recipes[CAREER_RECIPE]['player_worker_id'] == PLAYER
            assert CAREER_RECIPE not in ui.page().decode('utf-8')
            ui.command('اذهب home-market')
            assert CAREER_RECIPE not in ui.page().decode('utf-8')
            ui.command('انتظر 90')
            assert CAREER_RECIPE not in ui.page().decode('utf-8')
            ui.command('اذهب bakery-market')
            assert CAREER_RECIPE not in ui.page().decode('utf-8')
            ui.command('انتظر 40')
            assert 'ابدأ العمل: خباز' in ui.page().decode('utf-8')
            assert gateway.inspect().details['location_id'] == 'bakery'
            completed = 0
            # No more than two paid player jobs can be funded by opening payroll.
            # NPCs may consume shared grain before the next attempt. Neither
            # materials nor wages are guaranteed beyond the first bounded demo.
            for attempt in range(CAREER_PAYROLL // CAREER_WAGE + 1):
                before = store.verify(WORLD)
                rows = _rows(store)
                ui.command('اعمل ' + CAREER_RECIPE)
                if 'رُفض الأمر' in ui.notice:
                    assert completed >= 1
                    assert store.verify(WORLD).to_dict() == before.to_dict()
                    assert _rows(store) == rows
                    assert (before.resources['bakery']['grain'] == 0 or
                            before.resources['bakery']['coin_copper'] < CAREER_WAGE)
                    break
                started = store.verify(WORLD)
                assert len(started.production_jobs) == len(before.production_jobs) + 1
                job_id, = set(started.production_jobs) - set(before.production_jobs)
                job = started.production_jobs[job_id]
                assert job['npc_id'] == PLAYER and job['status'] == 'running'
                assert job['recipe_id'] == CAREER_RECIPE
                assert job['site_id'] == 'bakery' and job['started_at'] == before.time
                assert job['due'] == before.time + 90
                assert job['input_before'] - job['input_after'] == 1
                assert started.resources['bakery']['grain'] == before.resources['bakery']['grain'] - 1
                assert started.resources['bakery']['food'] == before.resources['bakery']['food']
                assert 'work_wage' not in job and job['output_after'] is None
                assert _copper(started) == 12
                running_rows = _rows(store)
                for blocked in ('اعمل ' + CAREER_RECIPE, 'اذهب bakery-market', 'استرح'):
                    ui.command(blocked)
                    assert 'رُفض الأمر' in ui.notice
                    assert store.verify(WORLD).to_dict() == started.to_dict()
                    assert _rows(store) == running_rows
                assert started.resources[PLAYER]['coin_copper'] == before.resources[PLAYER]['coin_copper']
                assert 'استلم' not in ui.notice
                ui.command('انتظر 89')
                almost = store.verify(WORLD)
                assert almost.production_jobs[job_id]['status'] == 'running'
                assert 'work_wage' not in almost.production_jobs[job_id]
                assert almost.production_jobs[job_id]['output_after'] is None
                assert almost.time == job['due'] - 1
                assert _copper(almost) == 12
                assert 'استلم كارلوس أجرًا' not in ui.notice
                ui.command('انتظر 1')
                finished = store.verify(WORLD)
                receipt = finished.production_jobs[job_id]
                assert receipt['status'] == 'completed' and receipt['finished_at'] == job['due']
                assert receipt['output_after'] - receipt['output_before'] == 1
                wage = receipt['work_wage']
                assert wage['worker_id'] == PLAYER and wage['amount'] == CAREER_WAGE
                assert wage['site_before'] - wage['site_after'] == CAREER_WAGE
                assert wage['worker_after'] - wage['worker_before'] == CAREER_WAGE
                assert wage['paid_at'] == job['due']
                assert 'استلم كارلوس أجرًا فعليًا' in ui.notice
                assert _copper(finished) == _copper(opening)
                completed += 1
            else:
                raise AssertionError('career demo permitted work beyond finite opening payroll')
            before_repeat = store.verify(WORLD)
            paid_jobs = {ident: j['work_wage'] for ident, j in before_repeat.production_jobs.items()
                         if j['npc_id'] == PLAYER and 'work_wage' in j}
            assert len(paid_jobs) == completed
            ui.command('انتظر 1')
            assert 'استلم كارلوس أجرًا' not in ui.notice
            final = store.verify(WORLD)
            assert {ident: j['work_wage'] for ident, j in final.production_jobs.items()
                    if j['npc_id'] == PLAYER and 'work_wage' in j} == paid_jobs
            assert 1 <= completed <= 2
            assert any(job['npc_id'] == 'basim' and job['recipe_id'] == 'grain-to-bread'
                       for job in final.production_jobs.values())
            assert _copper(final) == 12
            store.snapshot(WORLD)
            assert store.load(WORLD).to_dict() == final.to_dict()
            assert store.db.execute('PRAGMA integrity_check').fetchone() == ('ok',)
            final_rows = _rows(store)
        finally:
            clock.close_session(WORLD)
    with SQLiteEventStore(database) as reopened:
        assert reopened.verify(WORLD).to_dict() == final.to_dict()
        assert _rows(reopened) == final_rows
