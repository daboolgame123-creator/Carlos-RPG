"""01J: the real full-life village, without player procurement for the smith."""
import json
from pathlib import Path
import sys

from carlos_sim import SQLiteEventStore, TimeEngine

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'scenarios' / 'test_village'))
from play_physical_supply import WORLD, PLAYER
from play_village_browser import BrowserPlaySession
from play_village_local import create_session
from play_village_woodcutter_genesis import WOOD_RECIPE, FOREST_ROUTE
from play_village_charcoal_genesis import KILN, BURNER, CHARCOAL_RECIPE
from play_village_industry_genesis import MINE, FORGE, MINE_RECIPE, FORGE_RECIPE
from play_village_industry_autonomy_genesis import SMITH, SMITH_RECIPE, AUTONOMY_COPPER


def _rows(store):
    return tuple(store.db.execute(
        'SELECT seq, command_id, payload, hash FROM events WHERE world_id=? ORDER BY seq',
        (WORLD,)))


def test_autonomous_smith_buys_and_forges(tmp_path):
    path = tmp_path / 'autonomous-smith.sqlite'
    with SQLiteEventStore(path) as store:
        clock = TimeEngine(store)
        gateway = create_session(store, clock, player_needs_enabled=True,
                                 career_industry_autonomy=True)
        ui = BrowserPlaySession(gateway)
        try:
            def read():
                state = store.load(WORLD)
                assert sum(s.get('coin_copper', 0) for s in state.resources.values()) == AUTONOMY_COPPER == 18
                return state

            def command(line):
                ui.command(line)
                assert 'رُفض الأمر' not in ui.notice, (line, ui.notice)
                return read()

            opening = store.verify(WORLD)
            assert len(opening.npcs) == 11 and PLAYER not in opening.npcs
            assert opening.resources[SMITH]['coin_copper'] == 2
            assert opening.resources[FORGE]['coin_copper'] == 2
            assert opening.resources[MINE]['iron_ore'] == 0
            assert opening.resources[KILN]['charcoal'] == 0
            assert opening.resources[FORGE]['iron_ore'] == opening.resources[FORGE]['charcoal'] == 0
            assert opening.resources[FORGE]['iron_fitting'] == 0
            for line in ('اذهب ' + FOREST_ROUTE, 'انتظر 60', 'اعمل ' + WOOD_RECIPE,
                         'انتظر 120', 'اذهب ' + FOREST_ROUTE, 'انتظر 60',
                         'اذهب home-mine', 'انتظر 60', 'اعمل ' + MINE_RECIPE, 'انتظر 120'):
                state = command(line)
            player_jobs = [j for j in state.production_jobs.values() if j['npc_id'] == PLAYER]
            assert {j['recipe_id'] for j in player_jobs} == {WOOD_RECIPE, MINE_RECIPE}
            assert all(j['status'] == 'completed' and j['work_wage']['amount'] == 2
                       for j in player_jobs)
            assert state.resources[PLAYER]['coin_copper'] == 4

            def completed(s):
                return [j for j in s.production_jobs.values()
                        if j['npc_id'] == SMITH and j['recipe_id'] == SMITH_RECIPE
                        and j['status'] == 'completed' and 'work_wage' in j]

            while state.time < 10800 and not completed(state):
                state = command('انتظر ' + str(min(180, 10800 - state.time)))
                store.snapshot(WORLD)
            purchases = [dict(t) for t in state.market_trades.values() if t['buyer_id'] == SMITH]
            trips = [dict(t) for t in state.travels.values() if t['npc_id'] == SMITH]
            trace = json.dumps({'time': state.time, 'purchases': purchases,
                'trips': trips, 'smith': dict(state.resources[SMITH]),
                'forge': dict(state.resources[FORGE]), 'kiln': dict(state.resources[KILN]),
                'mine': dict(state.resources[MINE]),
                'jobs': [dict(j) for j in state.production_jobs.values() if j['npc_id'] in (SMITH, BURNER)],
                'quotes': [dict(o) for o in state.market_offers.values() if o['resource'] in ('iron_ore', 'charcoal')]},
                ensure_ascii=False, default=str)
            assert len(completed(state)) == 1, trace
            job, = completed(state)
            assert job['work_wage']['amount'] == 2
            assert job['output_after'] - job['output_before'] == 1
            assert len(purchases) == 2, trace
            assert {(t['resource'], t['stock_owner_id'], t['quantity'], t['total_paid'])
                    for t in purchases} == {('iron_ore', MINE, 1, 1), ('charcoal', KILN, 1, 1)}
            assert {MINE, KILN, FORGE} <= {t['destination'] for t in trips if t['status'] == 'arrived'}
            assert state.resources[FORGE]['iron_fitting'] == 1
            assert state.resources[FORGE]['iron_ore'] == state.resources[FORGE]['charcoal'] == 0
            assert state.resources[SMITH]['iron_ore'] == state.resources[SMITH]['charcoal'] == 0
            assert state.resources[PLAYER]['coin_copper'] == 4
            assert not any(t['buyer_id'] == PLAYER for t in state.market_trades.values())
            assert not any(j['npc_id'] == PLAYER and j['recipe_id'] == FORGE_RECIPE
                           for j in state.production_jobs.values())
            final_rows = _rows(store)
            events = [json.loads(row[2]) for row in final_rows]
            deposits = [e for e in events if e['event_type'] == 'WorkshopMaterialDeposited'
                        and e['actor_id'] == SMITH]
            assert {e['data']['resource'] for e in deposits} == {'iron_ore', 'charcoal'}
            assert len(deposits) == 2
            assert all(e['time'] <= job['started_at'] for e in deposits)
            assert not any(e['event_type'] == 'WorkshopMaterialDeposited' and e['actor_id'] == PLAYER
                           for e in events)
            assert any(e['event_type'] == 'ProductionStarted' and e['actor_id'] == SMITH
                       and e['cause'].startswith('autonomous production:') for e in events)
            assert store.verify(WORLD).to_dict() == state.to_dict()
            store.snapshot(WORLD)
            assert store.load(WORLD).to_dict() == state.to_dict()
            assert store.db.execute('PRAGMA integrity_check').fetchone() == ('ok',)
        finally:
            clock.close_session(WORLD)
    with SQLiteEventStore(path) as reopened:
        assert reopened.verify(WORLD).to_dict() == state.to_dict()
        assert _rows(reopened) == final_rows
