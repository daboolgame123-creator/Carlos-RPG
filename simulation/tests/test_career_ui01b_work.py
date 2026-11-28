"""Actual Arabic work command, timed settlement and honest receipt presentation."""
from pathlib import Path
import sys
from shlex import split

from carlos_sim import SQLiteEventStore, TimeEngine, PlayerGateway
from test_career01_player_contract_selection import (
    WORLD, PLAYER, BAKER_RECIPE, WOODCUTTER_RECIPE, _seed, _event_rows,
)

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'scenarios' / 'test_village'))
from play_village_ar import translate_command
from play_village_browser import BrowserPlaySession


def test_actual_arabic_work_command_and_receipt(tmp_path):
    with SQLiteEventStore(tmp_path / 'career-ui01b.sqlite') as store:
        _seed(store)
        clock = TimeEngine(store)
        clock.open_session(WORLD)
        gateway = PlayerGateway(store, clock, world_id=WORLD, player_id=PLAYER)
        ui = BrowserPlaySession(gateway)
        try:
            def reject(command):
                before = store.verify(WORLD).to_dict()
                rows = _event_rows(store)
                ui.command(command)
                assert 'رُفض الأمر' in ui.notice
                assert store.verify(WORLD).to_dict() == before
                assert _event_rows(store) == rows

            reject('اعمل ' + BAKER_RECIPE)
            assert 'ابدأ العمل:' not in ui.page().decode('utf-8')
            ui.command('اذهب home-bakery')
            assert 'ابدأ العمل:' not in ui.page().decode('utf-8')
            ui.command('انتظر 30')
            html = ui.page().decode('utf-8')
            assert 'ابدأ العمل: خباز' in html
            assert html.count('name="command" value="اعمل ' + BAKER_RECIPE + '"') == 1
            assert WOODCUTTER_RECIPE not in html
            assert split(translate_command('اعمل ' + BAKER_RECIPE)) == ['work', BAKER_RECIPE]
            ui.command('اعمل ' + BAKER_RECIPE)
            assert 'بدأ كارلوس العمل' in ui.notice
            before_due = store.verify(WORLD)
            assert len(before_due.production_jobs) == 1
            assert before_due.resources[PLAYER]['coin_copper'] == 0
            assert 'ابدأ العمل:' not in ui.page().decode('utf-8')
            reject('اعمل ' + BAKER_RECIPE)
            reject('اذهب home-bakery')
            ui.command('انتظر 89')
            assert 'المتبقي: 1 ثانية' in ui.notice
            assert 'استلم' not in ui.notice
            assert store.verify(WORLD).resources[PLAYER]['coin_copper'] == 0
            ui.command('انتظر 1')
            assert 'اكتمل عمل كارلوس' in ui.notice
            assert 'استلم كارلوس أجرًا فعليًا: 2 نحاس' in ui.notice
            paid = store.verify(WORLD)
            assert paid.resources[PLAYER]['coin_copper'] == 2
            assert paid.resources['bakery']['coin_copper'] == 2
            assert paid.resources['bakery']['food'] == 2
            assert sum(stock.get('coin_copper', 0) for stock in paid.resources.values()) == 8
            assert 'ابدأ العمل: خباز' in ui.page().decode('utf-8')
            ui.command('انتظر 1')
            assert 'استلم كارلوس أجرًا' not in ui.notice
            reject('اعمل ' + BAKER_RECIPE)
            assert store.verify(WORLD).to_dict() == store.load(WORLD).to_dict()
        finally:
            clock.close_session(WORLD)


def test_actual_unpaid_completion_does_not_announce_wage(tmp_path):
    from test_player_npc_shared_work import (
        WORLD as shared_world, PLAYER as shared_player, NPC, SITE,
        PLAYER_RECIPE, _seed as seed_shared, _gateway as shared_gateway,
    )
    with SQLiteEventStore(tmp_path / 'career-ui01b-unpaid.sqlite') as store:
        seed_shared(store, grain=2, ovens=2, site_copper=2)
        clock = TimeEngine(store)
        clock.open_session(shared_world)
        ui = BrowserPlaySession(shared_gateway(store, clock))
        try:
            ui.command('انتظر 1')
            first = store.verify(shared_world)
            assert first.time == 1
            assert len(first.production_jobs) == 1
            npc_job_id, npc_job = next(iter(first.production_jobs.items()))
            assert npc_job['npc_id'] == NPC and npc_job['due'] == 90
            ui.command('اعمل ' + PLAYER_RECIPE)
            running = store.verify(shared_world)
            assert len(running.production_jobs) == 2
            own_job_id, own_job = next((ident, job) for ident, job in
                                       running.production_jobs.items()
                                       if job['npc_id'] == shared_player)
            assert own_job['due'] == 91
            assert running.resources[SITE]['coin_copper'] == 2
            assert running.resources[shared_player]['coin_copper'] == 0
            ui.command('انتظر 89')
            earlier = store.verify(shared_world)
            assert earlier.time == 90
            assert earlier.production_jobs[npc_job_id]['work_wage']['amount'] == 2
            assert earlier.production_jobs[own_job_id]['status'] == 'running'
            assert earlier.resources[SITE]['coin_copper'] == 0
            assert 'استلم كارلوس أجرًا' not in ui.notice
            ui.command('انتظر 1')
            finished = store.verify(shared_world)
            own_receipt = finished.production_jobs[own_job_id]
            assert finished.time == 91 and own_receipt['status'] == 'completed'
            assert 'work_wage' not in own_receipt
            assert finished.resources[shared_player]['coin_copper'] == 0
            assert finished.resources[NPC]['coin_copper'] == 2
            assert finished.resources[SITE]['food'] == 4
            assert sum(stock.get('coin_copper', 0) for stock in finished.resources.values()) == 2
            assert 'اكتمل عمل كارلوس' in ui.notice
            assert 'لم يُسجّل دفع أجر هذا العمل حتى الآن' in ui.notice
            assert 'استلم كارلوس أجرًا' not in ui.notice
            ui.command('انتظر 1')
            assert 'اكتمل عمل كارلوس' not in ui.notice
            assert 'استلم كارلوس أجرًا' not in ui.notice
            assert store.verify(shared_world).to_dict() == store.load(shared_world).to_dict()
        finally:
            clock.close_session(shared_world)
