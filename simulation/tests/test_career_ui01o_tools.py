"""01O: physical wood and iron chains converge on an actual manufactured hoe."""
import json
from pathlib import Path
import sys

from carlos_sim import SQLiteEventStore, TimeEngine

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'scenarios' / 'test_village'))
from play_physical_supply import WORLD, PLAYER
from play_village_browser import BrowserPlaySession
from play_village_local import create_session
from play_village_woodcutter_genesis import FOREST_ROUTE, WOOD_RECIPE
from play_village_industry_genesis import MINE_RECIPE, FORGE
from play_village_industry_autonomy_genesis import SMITH, SMITH_RECIPE
from play_village_farm_carpentry_genesis import CARPENTRY, CARPENTRY_RECIPE
from play_village_region_genesis import CARPENTER, CRATE_RECIPE, RIDGE_ROAD
from play_village_tools_genesis import TOOLS, KEEPER, TOOL_RECIPE, TOOL_SECONDS, REGIONAL_SECONDS, TOOLS_COPPER


def _rows(store):
    return tuple(store.db.execute(
        'SELECT seq, command_id, payload, hash FROM events WHERE world_id=? ORDER BY seq', (WORLD,)))


def test_manufacture_tools_from_regional_trade(tmp_path):
    path = tmp_path / 'tools.sqlite'
    with SQLiteEventStore(path) as store:
        clock = TimeEngine(store)
        gateway = create_session(store, clock, player_needs_enabled=True, career_tools=True)
        ui = BrowserPlaySession(gateway)
        try:
            def read():
                s = store.load(WORLD)
                assert sum(v.get('coin_copper', 0) for v in s.resources.values()) == TOOLS_COPPER == 34
                return s

            def command(line):
                ui.command(line)
                assert 'رُفض الأمر' not in ui.notice, (line, ui.notice)
                return read()

            def travel(route, seconds):
                command('اذهب ' + route)
                return command('انتظر ' + str(seconds))

            def reject(line):
                before = _rows(store)
                ui.command(line)
                assert 'رُفض الأمر' in ui.notice
                assert _rows(store) == before

            def work(recipe, seconds, amount):
                before = read()
                started = command('اعمل ' + recipe)
                jid, = [k for k, j in started.production_jobs.items()
                        if k not in before.production_jobs and j['npc_id'] == PLAYER]
                early = command('انتظر ' + str(seconds - 1))
                assert early.production_jobs[jid]['status'] == 'running'
                assert 'work_wage' not in early.production_jobs[jid]
                done = command('انتظر 1')
                job = done.production_jobs[jid]
                assert job['status'] == 'completed'
                assert job['output_after'] - job['output_before'] == amount
                assert job['work_wage']['amount'] == 2
                return done, job

            def buy(item, seller, limit):
                s = read()
                while True:
                    quotes = [o for o in gateway.offers().details['offers']
                              if o['resource'] == item and o['seller_id'] == seller]
                    if quotes or s.time >= limit:
                        break
                    s = command('انتظر ' + str(min(120, limit - s.time)))
                    store.snapshot(WORLD)
                assert len(quotes) == 1, json.dumps({
                    'time': s.time, 'item': item,
                    'quotes': gateway.offers().details,
                    'jobs': [dict(j) for j in s.production_jobs.values() if j['npc_id'] == SMITH],
                    'forge': dict(s.resources[FORGE])}, default=str)
                q, = quotes
                assert q['unit_price'] == 2
                return command('اشتر ' + q['offer_id'] + ' 1 2')

            opening = store.verify(WORLD)
            assert len(opening.locations) == 16 and len(opening.npcs) == 17
            assert all(opening.resources[TOOLS][item] == 0 for item in ('plank', 'iron_fitting', 'hoe'))
            assert opening.resources[FORGE]['iron_fitting'] == 0
            assert opening.resources[CARPENTRY]['plank'] == 0
            assert 'ورشة الأدوات' not in ui.page().decode('utf-8')
            travel(FOREST_ROUTE, 60)
            work(WOOD_RECIPE, 120, 1)
            travel(FOREST_ROUTE, 60)
            travel('home-mine', 60)
            work(MINE_RECIPE, 120, 1)
            travel('home-mine', 60)
            travel('home-carpentry', 120)
            planks, plank_job = work(CARPENTRY_RECIPE, 120, 2)
            assert planks.resources[PLAYER]['coin_copper'] == 6
            bought_plank = buy('plank', 'carpentry_keeper', 1800)
            assert bought_plank.resources[PLAYER]['plank'] == 1
            travel('home-carpentry', 120)
            travel('home-mine', 60)
            travel('mine-forge', 480)
            bought_fitting = buy('iron_fitting', SMITH, 9000)
            assert bought_fitting.resources[PLAYER]['iron_fitting'] == 1
            assert bought_fitting.resources[PLAYER]['plank'] == 1
            assert bought_fitting.resources[PLAYER]['coin_copper'] == 2
            smith_job, = [j for j in bought_fitting.production_jobs.values()
                          if j['recipe_id'] == SMITH_RECIPE and j['npc_id'] == SMITH
                          and j['status'] == 'completed']
            assert smith_job['work_wage']['amount'] == 2
            reject('أودع ' + TOOL_RECIPE + ' plank 1')
            travel('mine-forge', 480)
            travel('home-mine', 60)
            travel('home-carpentry', 120)
            travel(RIDGE_ROAD, REGIONAL_SECONDS)
            travel('ridge-workshop-market', 30)
            travel('ridge-market-homes', 60)
            arrived = travel('ridge-homes-tools', 90)
            assert arrived.entities[PLAYER]['location_id'] == TOOLS
            page = ui.page().decode('utf-8')
            assert 'ورشة الأدوات' in page and 'ابدأ العمل: صانع الأدوات' in page
            reject('اعمل ' + TOOL_RECIPE)
            command('أودع ' + TOOL_RECIPE + ' plank 1')
            reject('اعمل ' + TOOL_RECIPE)
            ready = command('أودع ' + TOOL_RECIPE + ' iron_fitting 1')
            assert ready.resources[PLAYER]['plank'] == ready.resources[PLAYER]['iron_fitting'] == 0
            final, tool_job = work(TOOL_RECIPE, TOOL_SECONDS, 1)
            assert final.resources[TOOLS]['hoe'] == 1
            assert final.resources[TOOLS]['plank'] == final.resources[TOOLS]['iron_fitting'] == 0
            assert final.resources[TOOLS]['coin_copper'] == 0
            assert final.resources[PLAYER]['coin_copper'] == 4
            reject('اعمل ' + TOOL_RECIPE)
            trades = [t for t in final.market_trades.values() if t['buyer_id'] == PLAYER]
            assert len(trades) == 2
            assert {(t['stock_owner_id'], t['resource'], t['total_paid']) for t in trades} == {
                (CARPENTRY, 'plank', 2), (FORGE, 'iron_fitting', 2)}
            assert next(t['executed_at'] for t in trades if t['resource'] == 'plank') >= plank_job['finished_at']
            assert next(t['executed_at'] for t in trades if t['resource'] == 'iron_fitting') >= smith_job['finished_at']
            # Preserve the already-proven inter-village carpenter's real demand.
            assert any(j['npc_id'] == CARPENTER and j['recipe_id'] == CRATE_RECIPE
                       and j['status'] == 'completed' and 'work_wage' in j
                       for j in final.production_jobs.values())
            saved = _rows(store)
            events = [json.loads(row[2]) for row in saved]
            deposits = [e for e in events if e['event_type'] == 'WorkshopMaterialDeposited'
                        and e['actor_id'] == PLAYER]
            assert len(deposits) == 2
            assert all(e['data']['site_id'] == TOOLS and e['time'] <= tool_job['started_at']
                       for e in deposits)
            assert store.verify(WORLD).to_dict() == final.to_dict()
            store.snapshot(WORLD)
            assert store.db.execute('PRAGMA integrity_check').fetchone() == ('ok',)
        finally:
            clock.close_session(WORLD)
    with SQLiteEventStore(path) as reopened:
        assert reopened.verify(WORLD).to_dict() == final.to_dict()
        assert _rows(reopened) == saved
