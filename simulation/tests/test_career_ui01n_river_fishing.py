"""01N: an independent catch, a paid player catch, and carried food."""
import json
from pathlib import Path
import sys

from carlos_sim import SQLiteEventStore, TimeEngine

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'scenarios' / 'test_village'))
from play_physical_supply import WORLD, PLAYER
from play_village_browser import BrowserPlaySession
from play_village_local import create_session
from play_village_river_genesis import (
    RIVER, ROAD, FISHER, PLAYER_RECIPE, NPC_RECIPE, SECONDS, RIVER_COPPER,
)


def _rows(store):
    return tuple(store.db.execute(
        'SELECT seq, command_id, payload, hash FROM events WHERE world_id=? ORDER BY seq', (WORLD,)))


def test_finite_river_fishing_and_trade(tmp_path):
    database = tmp_path / 'river.sqlite'
    with SQLiteEventStore(database) as store:
        clock = TimeEngine(store)
        gateway = create_session(store, clock, player_needs_enabled=True, career_river=True)
        ui = BrowserPlaySession(gateway)
        try:
            def state():
                s = store.load(WORLD)
                assert sum(stock.get('coin_copper', 0) for stock in s.resources.values()) == RIVER_COPPER == 32
                return s

            def command(line):
                ui.command(line)
                assert 'رُفض الأمر' not in ui.notice, (line, ui.notice)
                return state()

            def travel(route, duration):
                command('اذهب ' + route)
                return command('انتظر ' + str(duration))

            def reject(line):
                before = _rows(store)
                ui.command(line)
                assert 'رُفض الأمر' in ui.notice
                assert _rows(store) == before

            opening = store.verify(WORLD)
            assert len(opening.locations) == 15 and len(opening.npcs) == 16
            assert opening.resources[RIVER]['food'] == 0
            assert opening.resources[RIVER]['fish_stock'] == 2
            assert PLAYER_RECIPE not in ui.page().decode('utf-8')
            assert 'درب النهر' not in ui.page().decode('utf-8')
            reject('اعمل ' + PLAYER_RECIPE)
            travel('home-carpentry', 120)
            travel('carpentry-ridge', 480)
            travel('ridge-workshop-market', 30)
            assert 'درب النهر' in ui.page().decode('utf-8')
            arrived = travel(ROAD, 180)
            assert arrived.entities[PLAYER]['location_id'] == RIVER
            page = ui.page().decode('utf-8')
            assert 'ضفة النهر' in page and 'ابدأ العمل: صياد' in page and 'رامي' in page
            npc_jobs = [j for j in arrived.production_jobs.values()
                        if j['recipe_id'] == NPC_RECIPE and j['npc_id'] == FISHER]
            npc_job, = npc_jobs
            assert npc_job['status'] == 'completed'
            assert npc_job['output_after'] - npc_job['output_before'] == 2
            assert npc_job['work_wage']['amount'] == 1
            assert arrived.resources[RIVER]['fish_stock'] == 1
            assert arrived.resources[RIVER]['coin_copper'] == 2
            started = command('اعمل ' + PLAYER_RECIPE)
            jid, = [k for k, j in started.production_jobs.items()
                    if k not in arrived.production_jobs and j['npc_id'] == PLAYER]
            assert started.resources[RIVER]['fish_stock'] == 0
            early = command('انتظر ' + str(SECONDS - 1))
            assert early.production_jobs[jid]['status'] == 'running'
            assert 'work_wage' not in early.production_jobs[jid]
            assert early.resources[PLAYER]['coin_copper'] == 0
            finished = command('انتظر 1')
            job = finished.production_jobs[jid]
            assert job['status'] == 'completed'
            assert job['output_after'] - job['output_before'] == 2
            assert job['work_wage']['amount'] == 2
            assert finished.resources[PLAYER]['coin_copper'] == 2
            assert finished.resources[RIVER]['coin_copper'] == 0
            reject('اعمل ' + PLAYER_RECIPE)
            quotes = [o for o in gateway.offers().details['offers']
                      if o['seller_id'] == FISHER and o['resource'] == 'food']
            quote, = quotes
            assert quote['unit_price'] == 2
            bought = command('اشتر ' + quote['offer_id'] + ' 1 2')
            assert bought.resources[PLAYER]['coin_copper'] == 0
            assert bought.resources[PLAYER]['food'] == finished.resources[PLAYER]['food'] + 1
            trade, = [t for t in bought.market_trades.values() if t['buyer_id'] == PLAYER]
            assert (trade['stock_owner_id'], trade['resource'], trade['total_paid']) == (RIVER, 'food', 2)
            travel(ROAD, 180)
            travel('ridge-workshop-market', 30)
            travel('carpentry-ridge', 480)
            returned = travel('home-carpentry', 120)
            assert returned.entities[PLAYER]['location_id'] == 'home'
            assert returned.resources[PLAYER]['food'] == bought.resources[PLAYER]['food']
            final = command('كل')
            assert final.resources[PLAYER]['food'] == returned.resources[PLAYER]['food'] - 1
            assert final.resources[RIVER]['fish_stock'] == 0
            saved = _rows(store)
            events = [json.loads(row[2]) for row in saved]
            assert any(e['event_type'] == 'ProductionStarted' and e['actor_id'] == FISHER
                       and e['cause'].startswith('autonomous production:') for e in events)
            assert store.verify(WORLD).to_dict() == final.to_dict()
            store.snapshot(WORLD)
            assert store.db.execute('PRAGMA integrity_check').fetchone() == ('ok',)
        finally:
            clock.close_session(WORLD)
    with SQLiteEventStore(database) as reopened:
        assert reopened.verify(WORLD).to_dict() == final.to_dict()
        assert _rows(reopened) == saved
