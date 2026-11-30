"""01AD: trace an actual manufactured kit into a planted and harvested crop."""
import json
from pathlib import Path
import sys

import pytest

from carlos_sim import SQLiteEventStore, TimeEngine

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'scenarios' / 'test_village'))
from play_physical_supply import WORLD, PLAYER
from play_village_local import create_session
from play_village_farm_carpentry_genesis import (
    FIELD as EAST_FIELD, PLANT_RECIPE as EAST_PLANT, HARVEST_RECIPE as EAST_HARVEST,
)
from play_village_river_genesis import RIVER, PLAYER_RECIPE as RIVER_PLAYER, NPC_RECIPE as RAMI
from play_village_ridge_farm_genesis import (
    FIELD, FIELD_ROAD, KIT, INSTALL, PLANT, HARVEST, GROWTH_SECONDS,
)
from play_village_bakery_region_genesis import FARMER
from play_village_tools_genesis import TOOLS, KEEPER
from play_village_toolmaker_autonomy_genesis import NPC_TOOL
from play_village_flax_genesis import FLAX_COPPER
from play_village_farm_autonomy_genesis import (
    NPC_INSTALL, NPC_PLANT, NPC_HARVEST, FARM_SHIFT_START,
)

HORIZON = 14400


def ledger(store):
    return tuple(store.db.execute(
        'SELECT seq, command_id, payload, hash FROM events WHERE world_id=? ORDER BY seq', (WORLD,)))


def completed(state, recipe):
    return [j for j in state.production_jobs.values()
            if j['recipe_id'] == recipe and j['status'] == 'completed']


def test_safiya_buys_installs_and_harvests_without_player(tmp_path):
    path = tmp_path / 'farm.sqlite'
    with SQLiteEventStore(path) as store:
        clock = TimeEngine(store)
        gateway = create_session(store, clock, player_needs_enabled=True, career_farm_autonomy=True)
        try:
            opening = store.verify(WORLD)
            assert len(opening.npcs) == 26 and len(opening.locations) == 23
            assert opening.resources[EAST_FIELD]['coin_copper'] == 0
            assert opening.resources[RIVER]['coin_copper'] == 1
            assert RIVER_PLAYER not in opening.production_recipes
            assert opening.production_recipes[RAMI]['wage_coin'] == 1
            assert all('player_worker_id' not in opening.production_recipes[r]
                       for r in (EAST_PLANT, EAST_HARVEST))
            assert not any(r['workplace_id'] == EAST_FIELD for r in opening.npc_routines.values())
            assert all(opening.resources[r['site_id']]['coin_copper'] >= r['wage_coin']
                       for r in opening.production_recipes.values() if 'player_worker_id' in r)
            assert opening.resources[FIELD]['coin_copper'] == 3
            assert opening.resources[FARMER]['coin_copper'] == 2
            assert opening.resources[FARMER][KIT] == opening.resources[TOOLS][KIT] == 0
            assert all(opening.resources[FIELD][item] == 0
                       for item in (KIT, 'hoe', 'grain', 'crop_seeded', 'crop_ready'))
            assert opening.resources[FIELD]['seed'] == opening.resources[FIELD]['water'] == 1
            assert opening.farm_plots[FIELD]['matured'] == 0
            assert opening.npc_routines[FARMER]['work_start'] == FARM_SHIFT_START
            assert all(r not in opening.production_recipes for r in (INSTALL, PLANT, HARVEST))
            assert all(r in opening.production_recipes for r in (NPC_INSTALL, NPC_PLANT, NPC_HARVEST))
            assert sum(v.get('coin_copper', 0) for v in opening.resources.values()) == FLAX_COPPER
            state = opening
            serial = 0
            while state.time < HORIZON:
                before = state.time
                seconds = min(120, HORIZON-before)
                serial += 1
                gateway.wait(seconds, command_id=f'farm-auto-{serial}', expected_revision=state.revision)
                state = store.load(WORLD)
                assert before < state.time <= before + seconds
                assert sum(v.get('coin_copper', 0) for v in state.resources.values()) == FLAX_COPPER
                if not completed(state, NPC_INSTALL):
                    assert state.resources[FIELD]['hoe'] == 0
                    assert not completed(state, NPC_PLANT)
                if not completed(state, NPC_HARVEST):
                    assert state.resources[FIELD]['grain'] == 0
                store.snapshot(WORLD)
                if completed(state, NPC_HARVEST):
                    break

            buys = [t for t in state.market_trades.values() if t['buyer_id'] == FARMER and t['resource'] == KIT]
            trips = [t for t in state.travels.values() if t['npc_id'] == FARMER]
            jobs = [j for j in state.production_jobs.values()
                    if j['recipe_id'] in (NPC_TOOL, NPC_INSTALL, NPC_PLANT, NPC_HARVEST)]
            trace = json.dumps({
                'time': state.time, 'jobs': [dict(j) for j in jobs],
                'kit_sales': [dict(t) for t in buys], 'trips': [dict(t) for t in trips],
                'field': dict(state.resources[FIELD]), 'plot': dict(state.farm_plots[FIELD]),
                'tools': dict(state.resources[TOOLS]), 'farmer': dict(state.resources[FARMER]),
                'location': state.entities[FARMER]['location_id'],
                'needs': dict(state.npcs[FARMER]['needs']),
            }, default=str)
            print('AUTONOMOUS_FARM ' + trace, flush=True)
            assert len(buys) == 1, trace
            assert all(len(completed(state, r)) == 1 for r in (NPC_TOOL, NPC_INSTALL, NPC_PLANT, NPC_HARVEST)), trace
            tool, = completed(state, NPC_TOOL)
            installed, = completed(state, NPC_INSTALL)
            planted, = completed(state, NPC_PLANT)
            harvested, = completed(state, NPC_HARVEST)
            sale, = buys
            assert tool['npc_id'] == KEEPER
            assert (sale['seller_id'], sale['stock_owner_id'], sale['site_id'],
                    sale['quantity'], sale['total_paid']) == (KEEPER, TOOLS, TOOLS, 1, 2)
            assert sale['pay_source_before'] == 2 and sale['pay_source_after'] == 0
            assert sale['pay_target_before'] == 0 and sale['pay_target_after'] == 2
            assert tool['finished_at'] <= sale['executed_at'] <= installed['started_at']
            assert installed['started_at'] >= FARM_SHIFT_START
            assert installed['finished_at'] <= planted['started_at']
            assert planted['finished_at'] + GROWTH_SECONDS <= harvested['started_at']
            assert state.farm_plots[FIELD]['last_matured_at'] == harvested['started_at'] or (
                planted['finished_at'] <= state.farm_plots[FIELD]['last_matured_at'] <= harvested['started_at'])
            for job, amount in ((installed, 1), (planted, 1), (harvested, 3)):
                assert job['npc_id'] == FARMER
                assert job['input_before'] - job['input_after'] == 1
                assert job['output_after'] - job['output_before'] == amount
                assert job['work_wage']['worker_id'] == FARMER and job['work_wage']['amount'] == 1
            assert [j['work_wage']['site_before'] for j in (installed, planted, harvested)] == [3, 2, 1]
            assert [j['work_wage']['site_after'] for j in (installed, planted, harvested)] == [2, 1, 0]
            assert [j['work_wage']['worker_before'] for j in (installed, planted, harvested)] == [0, 1, 2]
            assert [j['work_wage']['worker_after'] for j in (installed, planted, harvested)] == [1, 2, 3]
            assert state.farm_plots[FIELD]['started'] == state.farm_plots[FIELD]['matured'] == 1
            assert state.resources[FIELD]['water'] == 0 and state.resources[FIELD]['seed'] == 1
            assert state.resources[FIELD]['crop_seeded'] == state.resources[FIELD]['crop_ready'] == 0
            assert state.resources[FIELD]['hoe'] == 1
            assert state.resources[FIELD][KIT] == state.resources[FARMER][KIT] == state.resources[TOOLS][KIT] == 0
            assert state.resources[FIELD]['grain'] + sum(
                t['quantity'] for t in state.market_trades.values()
                if t['stock_owner_id'] == FIELD and t['resource'] == 'grain') == 3
            assert any(t['route_id'] == FIELD_ROAD and t['destination'] == TOOLS
                       and t['status'] == 'arrived' and t['arrived_at'] <= sale['executed_at'] for t in trips)
            assert any(t['route_id'] == FIELD_ROAD and t['destination'] == FIELD
                       and t['status'] == 'arrived' and t['arrived_at'] >= sale['executed_at']
                       and t['arrived_at'] <= installed['started_at'] for t in trips)
            assert not any(j['npc_id'] == PLAYER for j in state.production_jobs.values())
            assert not any(t['buyer_id'] == PLAYER or t['seller_id'] == PLAYER for t in state.market_trades.values())
            assert state.entities[PLAYER]['location_id'] == 'home'
            assert state.resources[PLAYER]['coin_copper'] == 0
            saved = ledger(store)
            deposits = [e for e in (json.loads(row[2]) for row in saved)
                        if e['event_type'] == 'WorkshopMaterialDeposited' and e['actor_id'] == FARMER]
            assert len(deposits) == 1
            assert deposits[0]['data'] == {'site_id': FIELD, 'resource': KIT, 'quantity': 1}
            assert sale['executed_at'] <= deposits[0]['time'] <= installed['started_at']
            assert store.verify(WORLD).to_dict() == state.to_dict()
            assert store.db.execute('PRAGMA integrity_check').fetchone() == ('ok',)
            assert store.db.execute('PRAGMA foreign_key_check').fetchall() == []
        finally:
            clock.close_session(WORLD)
    with SQLiteEventStore(path) as reopened:
        assert reopened.verify(WORLD).to_dict() == state.to_dict()
        assert ledger(reopened) == saved


def test_toolmaker_predecessor_preserves_field_player_contracts(tmp_path):
    with SQLiteEventStore(tmp_path / 'control.sqlite') as store:
        clock = TimeEngine(store)
        create_session(store, clock, player_needs_enabled=True, career_toolmaker_autonomy=True)
        try:
            s = store.verify(WORLD)
            assert s.resources[EAST_FIELD]['coin_copper'] == 2
            assert s.resources[RIVER]['coin_copper'] == 3
            assert all(s.production_recipes[r]['player_worker_id'] == PLAYER
                       for r in (EAST_PLANT, EAST_HARVEST, RIVER_PLAYER))
            assert s.resources[FIELD]['coin_copper'] == 1
            assert s.resources[FARMER]['coin_copper'] == 0
            assert s.npc_routines[FARMER]['work_start'] == 0
            assert all(s.production_recipes[r]['player_worker_id'] == PLAYER for r in (INSTALL, PLANT, HARVEST))
            assert all(r not in s.production_recipes for r in (NPC_INSTALL, NPC_PLANT, NPC_HARVEST))
        finally:
            clock.close_session(WORLD)


def test_farm_profile_requires_trusted_exclusive_flag(tmp_path):
    with SQLiteEventStore(tmp_path / 'invalid.sqlite') as store:
        clock = TimeEngine(store)
        with pytest.raises(ValueError, match='trusted boolean'):
            create_session(store, clock, career_farm_autonomy=1)
        with pytest.raises(ValueError, match='mutually exclusive'):
            create_session(store, clock, career_farm_autonomy=True, career_toolmaker_autonomy=True)
