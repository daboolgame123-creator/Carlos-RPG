"""01AE: a real source grain trade, journey, deposit and paid bread production."""
import json
from pathlib import Path
import sys

import pytest

from carlos_sim import SQLiteEventStore, TimeEngine

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'scenarios' / 'test_village'))
from play_physical_supply import WORLD, PLAYER
from play_village_local import create_session
from play_village_career_genesis import CAREER_RECIPE
from play_village_ridge_farm_genesis import FIELD, KIT, GROWTH_SECONDS
from play_village_bakery_region_genesis import (
    FARMER, BAKER, BAKERY, BAKERY_ROAD, BAKER_RECIPE, BREAD_SECONDS,
)
from play_village_tools_genesis import TOOLS, KEEPER
from play_village_toolmaker_autonomy_genesis import NPC_TOOL
from play_village_farm_autonomy_genesis import NPC_INSTALL, NPC_PLANT, NPC_HARVEST
from play_village_bread_autonomy_genesis import BAKER_SHIFT_START
from play_village_flax_genesis import FLAX_COPPER

HORIZON = 14400


def ledger(store):
    return tuple(store.db.execute(
        'SELECT seq, command_id, payload, hash FROM events WHERE world_id=? ORDER BY seq', (WORLD,)))


def completed(state, recipe):
    return [j for j in state.production_jobs.values()
            if j['recipe_id'] == recipe and j['status'] == 'completed']


def test_fahad_buys_harvest_and_bakes_without_player(tmp_path):
    path = tmp_path / 'bread.sqlite'
    with SQLiteEventStore(path) as store:
        clock = TimeEngine(store)
        gateway = create_session(store, clock, player_needs_enabled=True,
                                 career_bread_autonomy=True)
        try:
            opening = store.verify(WORLD)
            assert len(opening.npcs) == 26 and len(opening.locations) == 23
            assert opening.resources['bakery']['coin_copper'] == 0
            assert CAREER_RECIPE not in opening.production_recipes
            assert opening.resources['bakery']['grain'] == 5
            assert opening.resources['bakery']['oven'] == 2
            assert 'grain-to-bread' in opening.production_recipes
            assert 'grain_purchase' in opening.supply_circuits['huda']
            assert opening.resources[BAKER]['coin_copper'] == 2
            assert opening.resources[BAKER]['grain'] == 0
            assert opening.resources[BAKERY]['grain'] == opening.resources[BAKERY]['food'] == 0
            assert opening.resources[BAKERY]['coin_copper'] == 1
            assert opening.resources[FIELD]['grain'] == opening.resources[FIELD]['hoe'] == 0
            assert opening.resources[TOOLS][KIT] == 0
            assert opening.npc_routines[BAKER]['work_start'] == BAKER_SHIFT_START
            assert all(opening.resources[r['site_id']]['coin_copper'] >= r['wage_coin']
                       for r in opening.production_recipes.values() if 'player_worker_id' in r)
            assert sum(v.get('coin_copper', 0) for v in opening.resources.values()) == FLAX_COPPER
            state = opening
            serial = 0
            while state.time < HORIZON:
                before = state.time
                seconds = min(120, HORIZON-before)
                serial += 1
                gateway.wait(seconds, command_id=f'bread-auto-{serial}', expected_revision=state.revision)
                state = store.load(WORLD)
                assert before < state.time <= before + seconds
                assert sum(v.get('coin_copper', 0) for v in state.resources.values()) == FLAX_COPPER
                if not completed(state, NPC_HARVEST):
                    assert state.resources[BAKERY]['grain'] == 0
                    assert not completed(state, BAKER_RECIPE)
                if not completed(state, BAKER_RECIPE):
                    assert state.resources[BAKERY]['food'] == 0
                store.snapshot(WORLD)
                if completed(state, BAKER_RECIPE):
                    break

            trades = [t for t in state.market_trades.values() if t['buyer_id'] == BAKER
                      and t['resource'] == 'grain']
            trips = [t for t in state.travels.values() if t['npc_id'] == BAKER]
            recipes = (NPC_TOOL, NPC_INSTALL, NPC_PLANT, NPC_HARVEST, BAKER_RECIPE)
            trace = json.dumps({
                'time': state.time, 'jobs': [dict(j) for j in state.production_jobs.values()
                                             if j['recipe_id'] in recipes],
                'grain_sales': [dict(t) for t in trades],
                'trips': [dict(t) for t in trips],
                'field': dict(state.resources[FIELD]),
                'bakery': dict(state.resources[BAKERY]),
                'baker': dict(state.resources[BAKER]),
                'needs': dict(state.npcs[BAKER]['needs']),
                'old_bakery': dict(state.resources['bakery']),
                'old_bakery_jobs': sum(j['site_id'] == 'bakery' and j['status'] == 'completed'
                                       for j in state.production_jobs.values()),
                'old_grain_receipts': [dict(r) for r in state.supply_circuits['huda']['grain_purchase']['receipts']],
            }, default=str)
            print('AUTONOMOUS_BREAD ' + trace, flush=True)
            assert len(trades) == 1, trace
            assert all(len(completed(state, r)) == 1 for r in recipes), trace
            tool, installed, planted, harvested, bread = (completed(state, r)[0] for r in recipes)
            sale, = trades
            assert tool['npc_id'] == KEEPER
            assert installed['npc_id'] == planted['npc_id'] == harvested['npc_id'] == FARMER
            assert tool['finished_at'] <= installed['started_at']
            assert installed['finished_at'] <= planted['started_at']
            assert planted['finished_at'] + GROWTH_SECONDS <= harvested['started_at']
            assert harvested['output_after'] - harvested['output_before'] == 3
            assert (sale['seller_id'], sale['stock_owner_id'], sale['site_id'],
                    sale['quantity'], sale['total_paid']) == (FARMER, FIELD, FIELD, 1, 2)
            assert sale['pay_source_before'] == 2 and sale['pay_source_after'] == 0
            assert sale['pay_target_before'] == 0 and sale['pay_target_after'] == 2
            assert harvested['finished_at'] <= sale['executed_at'] <= bread['started_at']
            assert bread['npc_id'] == BAKER and bread['started_at'] >= BAKER_SHIFT_START
            assert bread['finished_at'] - bread['started_at'] == BREAD_SECONDS
            assert bread['input_before'] - bread['input_after'] == 1
            assert bread['output_after'] - bread['output_before'] == 2
            wage = bread['work_wage']
            assert (wage['worker_id'], wage['amount'], wage['site_before'], wage['site_after'],
                    wage['worker_before'], wage['worker_after']) == (BAKER, 1, 1, 0, 0, 1)
            assert wage['paid_at'] >= bread['finished_at']
            assert state.resources[FIELD]['grain'] == 2
            assert state.resources[FIELD]['coin_copper'] == 2
            assert state.resources[FIELD]['hoe'] == 1 and state.resources[FIELD]['water'] == 0
            assert state.resources[BAKER]['grain'] == state.resources[BAKERY]['grain'] == 0
            assert state.resources[BAKER]['coin_copper'] == 1
            bread_sales = [t for t in state.market_trades.values()
                           if t['stock_owner_id'] == BAKERY and t['resource'] == 'food']
            assert state.resources[BAKERY]['food'] + sum(t['quantity'] for t in bread_sales) == 2
            assert any(t['route_id'] == BAKERY_ROAD and t['destination'] == FIELD
                       and t['status'] == 'arrived' and t['arrived_at'] <= sale['executed_at'] for t in trips)
            assert any(t['route_id'] == BAKERY_ROAD and t['destination'] == BAKERY
                       and t['status'] == 'arrived' and sale['executed_at'] <= t['arrived_at']
                       <= bread['started_at'] for t in trips)
            saved = ledger(store)
            deposits = [e for e in (json.loads(row[2]) for row in saved)
                        if e['event_type'] == 'WorkshopMaterialDeposited' and e['actor_id'] == BAKER]
            assert len(deposits) == 1
            assert deposits[0]['data'] == {'site_id': BAKERY, 'resource': 'grain', 'quantity': 1}
            assert sale['executed_at'] <= deposits[0]['time'] <= bread['started_at']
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


def test_farm_predecessor_preserves_original_bakery_payroll(tmp_path):
    with SQLiteEventStore(tmp_path / 'control.sqlite') as store:
        clock = TimeEngine(store)
        create_session(store, clock, player_needs_enabled=True, career_farm_autonomy=True)
        try:
            s = store.verify(WORLD)
            assert s.resources['bakery']['coin_copper'] == 2
            assert s.production_recipes[CAREER_RECIPE]['player_worker_id'] == PLAYER
            assert s.resources[BAKER]['coin_copper'] == 0
            assert s.npc_routines[BAKER]['work_start'] == 0
        finally:
            clock.close_session(WORLD)


def test_bread_profile_requires_trusted_exclusive_flag(tmp_path):
    with SQLiteEventStore(tmp_path / 'invalid.sqlite') as store:
        clock = TimeEngine(store)
        with pytest.raises(ValueError, match='trusted boolean'):
            create_session(store, clock, career_bread_autonomy=1)
        with pytest.raises(ValueError, match='mutually exclusive'):
            create_session(store, clock, career_bread_autonomy=True, career_farm_autonomy=True)
