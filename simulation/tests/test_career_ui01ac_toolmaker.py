"""01AC: actual local purchases, journeys, material deposits and tool manufacture."""
import json
from pathlib import Path
import sys

import pytest

from carlos_sim import SQLiteEventStore, TimeEngine

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'scenarios' / 'test_village'))
from play_physical_supply import WORLD, PLAYER
from play_village_local import create_session
from play_village_ar import ROUTE_NAMES
from play_village_farm_carpentry_genesis import FIELD as EAST_FIELD, CARPENTRY
from play_village_ridge_farm_genesis import FIELD as RIDGE_FIELD, KIT
from play_village_industry_genesis import FORGE
from play_village_industry_autonomy_genesis import SMITH, SMITH_RECIPE
from play_village_region_genesis import KEEPER as CARPENTER_KEEPER, CARPENTER, CRATE_RECIPE
from play_village_carpentry_autonomy_genesis import NPC_PLANKS
from play_village_tools_genesis import TOOLS, KEEPER, TOOL_RECIPE
from play_village_flax_genesis import FLAX_COPPER
from play_village_toolmaker_autonomy_genesis import (
    NPC_TOOL, PLANK_ROAD, IRON_ROAD, PLANK_ROAD_SECONDS, IRON_ROAD_SECONDS,
)

HORIZON = 10800


def ledger(store):
    return tuple(store.db.execute(
        'SELECT seq, command_id, payload, hash FROM events WHERE world_id=? ORDER BY seq', (WORLD,)))


def test_nader_buys_and_builds_kit_without_carlos(tmp_path):
    path = tmp_path / 'toolmaker.sqlite'
    with SQLiteEventStore(path) as store:
        clock = TimeEngine(store)
        gateway = create_session(store, clock, player_needs_enabled=True,
                                 career_toolmaker_autonomy=True)
        try:
            opening = store.verify(WORLD)
            assert len(opening.npcs) == 26 and len(opening.locations) == 23
            assert sum(v.get('coin_copper', 0) for v in opening.resources.values()) == FLAX_COPPER == 60
            assert opening.resources[EAST_FIELD]['coin_copper'] == 2
            assert opening.resources[RIDGE_FIELD]['coin_copper'] == 1
            assert opening.resources[KEEPER]['coin_copper'] == 4
            assert opening.resources[TOOLS]['coin_copper'] == 2
            assert all(opening.resources[TOOLS][item] == 0 for item in ('plank', 'iron_fitting', KIT))
            assert all(opening.resources[KEEPER][item] == 0 for item in ('plank', 'iron_fitting'))
            assert opening.resources[CARPENTRY]['plank'] == opening.resources[FORGE]['iron_fitting'] == 0
            assert opening.resources[RIDGE_FIELD]['hoe'] == opening.resources[RIDGE_FIELD][KIT] == 0
            assert opening.resources[PLAYER]['coin_copper'] == 0
            assert not opening.navigation.get(KEEPER, {}).get('visited')
            assert not opening.navigation.get(KEEPER, {}).get('known_routes')
            old = dict(opening.production_recipes[TOOL_RECIPE])
            assert old.pop('player_worker_id') == PLAYER
            old['id'] = NPC_TOOL
            assert old == dict(opening.production_recipes[NPC_TOOL])
            for road, site, seconds in ((PLANK_ROAD, CARPENTRY, PLANK_ROAD_SECONDS),
                                        (IRON_ROAD, FORGE, IRON_ROAD_SECONDS)):
                assert dict(opening.routes[road]) == {'a': TOOLS, 'b': site, 'seconds': seconds}
                assert road in ROUTE_NAMES
            state = opening
            serial = 0
            while state.time < HORIZON:
                before = state.time
                seconds = min(120, HORIZON - before)
                serial += 1
                gateway.wait(seconds, command_id=f'toolmaker-{serial}',
                             expected_revision=state.revision)
                state = store.load(WORLD)
                assert before < state.time <= before + seconds
                assert sum(v.get('coin_copper', 0) for v in state.resources.values()) == FLAX_COPPER
                store.snapshot(WORLD)
                # Do not require further needless waits once both industries
                # have delivered their finished output.
                if all(any(j['recipe_id'] == recipe and j['status'] == 'completed'
                           and 'work_wage' in j for j in state.production_jobs.values())
                       for recipe in (NPC_TOOL, CRATE_RECIPE)):
                    break

            buys = [t for t in state.market_trades.values() if t['buyer_id'] == KEEPER
                    and t['resource'] in ('plank', 'iron_fitting')]
            jobs = [j for j in state.production_jobs.values() if j['recipe_id'] == NPC_TOOL]
            trips = [t for t in state.travels.values() if t['npc_id'] == KEEPER]
            trace = json.dumps({
                'time': state.time, 'tool_jobs': [dict(j) for j in jobs],
                'purchases': [dict(t) for t in buys],
                'trips': [dict(t) for t in trips],
                'toolmaker': dict(state.resources[KEEPER]),
                'workshop': dict(state.resources[TOOLS]),
                'needs': dict(state.npcs[KEEPER]['needs']),
                'location': state.entities[KEEPER]['location_id'],
                'source_planks': dict(state.resources[CARPENTRY]),
                'source_iron': dict(state.resources[FORGE]),
            }, default=str)
            print('TOOLMAKER_AUTONOMY ' + trace, flush=True)
            assert len(jobs) == 1 and len(buys) == 2, trace
            job, = jobs
            assert job['status'] == 'completed' and job['npc_id'] == KEEPER, trace
            assert dict(job['input_before_by_resource']) == {'plank': 1, 'iron_fitting': 1}
            assert dict(job['input_after_by_resource']) == {'plank': 0, 'iron_fitting': 0}
            assert job['output_after'] - job['output_before'] == 1
            assert job['work_wage']['amount'] == 2 and job['work_wage']['worker_id'] == KEEPER
            assert job['work_wage']['site_before'] == 2 and job['work_wage']['site_after'] == 0
            assert job['work_wage']['worker_before'] == 0 and job['work_wage']['worker_after'] == 2
            assert state.resources[TOOLS][KIT] == 1
            assert state.resources[TOOLS]['coin_copper'] == 0
            assert all(state.resources[TOOLS][item] == state.resources[KEEPER][item] == 0
                       for item in ('plank', 'iron_fitting'))
            assert state.resources[KEEPER]['coin_copper'] == 2
            assert any(j['recipe_id'] == CRATE_RECIPE and j['npc_id'] == CARPENTER
                       and j['status'] == 'completed' and 'work_wage' in j
                       for j in state.production_jobs.values())
            assert state.resources[CARPENTRY]['plank'] == 0
            assert state.resources[FORGE]['iron_fitting'] == 0
            saved = ledger(store)
            events = [json.loads(row[2]) for row in saved]
            deposits = [e for e in events if e['event_type'] == 'WorkshopMaterialDeposited'
                        and e['actor_id'] == KEEPER]
            assert len(deposits) == 2
            for item, site, seller, source_recipe, road in (
                ('plank', CARPENTRY, CARPENTER_KEEPER, NPC_PLANKS, PLANK_ROAD),
                ('iron_fitting', FORGE, SMITH, SMITH_RECIPE, IRON_ROAD),
            ):
                trade, = [t for t in buys if t['resource'] == item]
                source, = [j for j in state.production_jobs.values()
                           if j['recipe_id'] == source_recipe and j['status'] == 'completed']
                deposit, = [e for e in deposits if e['data']['resource'] == item]
                assert (trade['seller_id'], trade['site_id'], trade['stock_owner_id'],
                        trade['quantity'], trade['total_paid']) == (seller, site, site, 1, 2)
                assert source['finished_at'] <= trade['executed_at'] <= deposit['time'] <= job['started_at']
                assert deposit['data'] == {'site_id': TOOLS, 'resource': item, 'quantity': 1}
                assert any(t['destination'] == site and t['status'] == 'arrived'
                           and t['arrived_at'] <= trade['executed_at'] for t in trips)
                assert any(t['destination'] == TOOLS and t['status'] == 'arrived'
                           and trade['executed_at'] <= t['arrived_at'] <= deposit['time'] for t in trips)
                assert any(t['route_id'] == road and t['status'] == 'arrived' for t in trips)
            assert not any(j['npc_id'] == PLAYER for j in state.production_jobs.values())
            assert not any(t['buyer_id'] == PLAYER or t['seller_id'] == PLAYER for t in state.market_trades.values())
            assert state.entities[PLAYER]['location_id'] == 'home'
            assert state.resources[PLAYER]['coin_copper'] == 0
            assert store.verify(WORLD).to_dict() == state.to_dict()
            assert store.db.execute('PRAGMA integrity_check').fetchone() == ('ok',)
            assert store.db.execute('PRAGMA foreign_key_check').fetchall() == []
        finally:
            clock.close_session(WORLD)
    with SQLiteEventStore(path) as reopened:
        assert reopened.verify(WORLD).to_dict() == state.to_dict()
        assert ledger(reopened) == saved


def test_predecessor_retains_its_wallets_and_player_contract(tmp_path):
    with SQLiteEventStore(tmp_path / 'control.sqlite') as store:
        clock = TimeEngine(store)
        create_session(store, clock, player_needs_enabled=True, career_carpentry_autonomy=True)
        try:
            state = store.verify(WORLD)
            assert state.resources[EAST_FIELD]['coin_copper'] == 4
            assert state.resources[RIDGE_FIELD]['coin_copper'] == 3
            assert state.resources[KEEPER]['coin_copper'] == 0
            assert NPC_TOOL not in state.production_recipes
            assert PLANK_ROAD not in state.routes and IRON_ROAD not in state.routes
            assert state.production_recipes[TOOL_RECIPE]['player_worker_id'] == PLAYER
        finally:
            clock.close_session(WORLD)


def test_toolmaker_profile_requires_trusted_exclusive_flag(tmp_path):
    with SQLiteEventStore(tmp_path / 'invalid.sqlite') as store:
        clock = TimeEngine(store)
        with pytest.raises(ValueError, match='trusted boolean'):
            create_session(store, clock, career_toolmaker_autonomy=1)
        with pytest.raises(ValueError, match='mutually exclusive'):
            create_session(store, clock, career_toolmaker_autonomy=True, career_carpentry_autonomy=True)
