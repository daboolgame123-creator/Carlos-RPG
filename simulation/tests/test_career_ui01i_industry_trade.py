"""01I: real player products, autonomous charcoal, local purchase/deposit/forge."""
import json
from pathlib import Path
import sys

from carlos_sim import SQLiteEventStore, TimeEngine

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'scenarios' / 'test_village'))
from play_physical_supply import WORLD, PLAYER
from play_village_browser import BrowserPlaySession
from play_village_local import create_session
from play_village_woodcutter_genesis import WOOD_RECIPE, FOREST_ROUTE
from play_village_charcoal_genesis import KILN, KILN_ROUTE, KILN_ROAD_SECONDS, CHARCOAL_RECIPE, BURNER
from play_village_industry_genesis import MINE, FORGE, MINE_RECIPE, FORGE_RECIPE
from play_village_industry_trade_genesis import MINE_KEEPER


def test_player_supplies_forge_with_real_production(tmp_path):
    path = tmp_path / 'trade.sqlite'
    with SQLiteEventStore(path) as store:
        clock = TimeEngine(store)
        gateway = create_session(store, clock, player_needs_enabled=True,
                                 career_industry_trade=True)
        ui = BrowserPlaySession(gateway)
        try:
            def state():
                s = store.verify(WORLD)
                assert sum(v.get('coin_copper', 0) for v in s.resources.values()) == 16
                return s

            def rows():
                return tuple(store.db.execute(
                    'SELECT seq, command_id, payload, hash FROM events WHERE world_id=? ORDER BY seq',
                    (WORLD,)))

            def command(line):
                ui.command(line)
                assert 'رُفض الأمر' not in ui.notice, (line, ui.notice)
                return state()

            def reject(line):
                before = rows()
                ui.command(line)
                assert 'رُفض الأمر' in ui.notice
                assert rows() == before

            def travel(route, seconds):
                command('اذهب ' + route)
                return command('انتظر ' + str(seconds))

            def work(recipe, seconds):
                before = state()
                s = command('اعمل ' + recipe)
                job_id, = [k for k, j in s.production_jobs.items()
                            if k not in before.production_jobs and j['npc_id'] == PLAYER]
                early = command('انتظر ' + str(seconds - 1))
                assert early.production_jobs[job_id]['status'] == 'running'
                assert 'work_wage' not in early.production_jobs[job_id]
                done = command('انتظر 1')
                job = done.production_jobs[job_id]
                assert job['status'] == 'completed'
                assert job['output_after'] - job['output_before'] == 1
                assert job['work_wage']['amount'] == 2
                return done

            def buy(item, seller):
                for _ in range(12):
                    quotes = [o for o in gateway.offers().details['offers']
                              if o['resource'] == item and o['seller_id'] == seller]
                    if quotes:
                        break
                    command('انتظر 60')
                assert len(quotes) == 1, (item, state().time, gateway.offers().details)
                q, = quotes
                assert q['unit_price'] == 1
                return command('اشتر ' + q['offer_id'] + ' 1 1')

            opening = state()
            assert len(opening.npcs) == 10 and PLAYER not in opening.npcs
            assert opening.resources[FORGE]['iron_ore'] == opening.resources[FORGE]['charcoal'] == 0
            assert opening.resources[KILN]['charcoal'] == opening.resources[MINE]['iron_ore'] == 0
            reject('اعمل ' + FORGE_RECIPE)
            travel(FOREST_ROUTE, 60)
            work(WOOD_RECIPE, 120)
            travel(FOREST_ROUTE, 60)
            travel('home-mine', 60)
            work(MINE_RECIPE, 120)
            bought_ore = buy('iron_ore', MINE_KEEPER)
            assert bought_ore.resources[PLAYER]['iron_ore'] == 1
            assert bought_ore.resources[MINE]['iron_ore'] == 0
            reject('أودع ' + FORGE_RECIPE + ' iron_ore 1')
            travel('home-mine', 60)
            travel(FOREST_ROUTE, 60)
            at_kiln = travel(KILN_ROUTE, KILN_ROAD_SECONDS)
            assert at_kiln.entities[PLAYER]['location_id'] == KILN
            bought_fuel = buy('charcoal', BURNER)
            assert bought_fuel.resources[PLAYER]['charcoal'] == 1
            assert bought_fuel.resources[KILN]['charcoal'] == 0
            assert any(j['recipe_id'] == CHARCOAL_RECIPE and j['npc_id'] == BURNER
                       and j['status'] == 'completed' for j in bought_fuel.production_jobs.values())
            travel(KILN_ROUTE, KILN_ROAD_SECONDS)
            travel(FOREST_ROUTE, 60)
            travel('home-mine', 60)
            travel('mine-forge', 30)
            reject('اعمل ' + FORGE_RECIPE)
            command('أودع ' + FORGE_RECIPE + ' iron_ore 1')
            reject('اعمل ' + FORGE_RECIPE)
            ready = command('أودع ' + FORGE_RECIPE + ' charcoal 1')
            assert ready.resources[PLAYER]['iron_ore'] == ready.resources[PLAYER]['charcoal'] == 0
            assert ready.resources[FORGE]['iron_ore'] == ready.resources[FORGE]['charcoal'] == 1
            final = work(FORGE_RECIPE, 90)
            assert final.resources[FORGE]['iron_fitting'] == 1
            assert final.resources[FORGE]['iron_ore'] == final.resources[FORGE]['charcoal'] == 0
            assert final.resources[PLAYER]['coin_copper'] == 4
            reject('اعمل ' + FORGE_RECIPE)
            trades = [t for t in final.market_trades.values() if t['resource'] in ('wood','iron_ore','charcoal')]
            assert {(t['buyer_id'], t['resource'], t['total_paid']) for t in trades} == {
                (BURNER, 'wood', 1), (PLAYER, 'iron_ore', 1), (PLAYER, 'charcoal', 1)}
            assert len(trades) == 3
            saved_rows = rows()
            events = [json.loads(row[2]) for row in saved_rows]
            assert len([e for e in events if e['event_type'] == 'WorkshopMaterialDeposited'
                        and e['actor_id'] == PLAYER]) == 2
            store.snapshot(WORLD)
            assert store.load(WORLD).to_dict() == final.to_dict()
            assert store.db.execute('PRAGMA integrity_check').fetchone() == ('ok',)
        finally:
            clock.close_session(WORLD)
    with SQLiteEventStore(path) as reopened:
        assert reopened.verify(WORLD).to_dict() == final.to_dict()
        assert tuple(reopened.db.execute(
            'SELECT seq, command_id, payload, hash FROM events WHERE world_id=? ORDER BY seq',
            (WORLD,))) == saved_rows
