"""01AB: paid plank manufacture, regional delivery and actual crate production."""
import json
from pathlib import Path
import sys

import pytest

from carlos_sim import SQLiteEventStore, TimeEngine

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'scenarios' / 'test_village'))
from play_physical_supply import WORLD, PLAYER
from play_village_local import create_session
from play_village_farm_carpentry_genesis import CARPENTRY, CARPENTRY_RECIPE
from play_village_region_genesis import (
    KEEPER, CARPENTER, RIDGE_WORKSHOP, RIDGE_ROAD, CRATE_RECIPE,
)
from play_village_flax_genesis import FLAX_COPPER
from play_village_carpentry_autonomy_genesis import NPC_PLANKS

HORIZON = 7200


def ledger(store):
    return tuple(store.db.execute(
        'SELECT seq, command_id, payload, hash FROM events WHERE world_id=? ORDER BY seq', (WORLD,)))


def test_yusuf_supplies_mazen_without_player_work(tmp_path):
    path = tmp_path / 'carpentry.sqlite'
    with SQLiteEventStore(path) as store:
        clock = TimeEngine(store)
        gateway = create_session(store, clock, player_needs_enabled=True,
                                 career_carpentry_autonomy=True)
        try:
            opening = store.verify(WORLD)
            assert len(opening.npcs) == 26 and len(opening.locations) == 23
            assert opening.resources[CARPENTRY]['wood'] == 1
            assert opening.resources[CARPENTRY]['plank'] == 0
            assert opening.resources[CARPENTRY]['coin_copper'] == 2
            assert opening.resources[KEEPER]['coin_copper'] == 0
            assert opening.resources[CARPENTER]['coin_copper'] == 2
            assert opening.resources[RIDGE_WORKSHOP]['plank'] == opening.resources[RIDGE_WORKSHOP]['crate'] == 0
            old = dict(opening.production_recipes[CARPENTRY_RECIPE])
            assert old.pop('player_worker_id') == PLAYER
            old['id'] = NPC_PLANKS
            assert old == dict(opening.production_recipes[NPC_PLANKS])
            state = opening
            serial = 0
            while state.time < HORIZON:
                before = state.time
                seconds = min(120, HORIZON - before)
                serial += 1
                gateway.wait(seconds, command_id=f'carpentry-{serial}',
                             expected_revision=state.revision)
                state = store.load(WORLD)
                assert before < state.time <= before + seconds
                assert sum(v.get('coin_copper', 0) for v in state.resources.values()) == FLAX_COPPER
                store.snapshot(WORLD)
            jobs = [j for j in state.production_jobs.values() if j['recipe_id'] == NPC_PLANKS]
            crates = [j for j in state.production_jobs.values() if j['recipe_id'] == CRATE_RECIPE]
            trades = [t for t in state.market_trades.values()
                      if t['resource'] == 'plank' and t['stock_owner_id'] == CARPENTRY]
            trace = json.dumps({
                'time': state.time, 'plank_jobs': [dict(j) for j in jobs],
                'crate_jobs': [dict(j) for j in crates], 'plank_sales': [dict(t) for t in trades],
                'carpentry': dict(state.resources[CARPENTRY]),
                'ridge_shop': dict(state.resources[RIDGE_WORKSHOP]),
                'mazen': dict(state.resources[CARPENTER]),
                'mazen_location': state.entities[CARPENTER]['location_id'],
            }, default=str)
            assert len(jobs) == len(crates) == len(trades) == 1, trace
            plank, = jobs
            crate, = crates
            trade, = trades
            assert plank['status'] == 'completed' and plank['npc_id'] == KEEPER, trace
            assert plank['input_before'] - plank['input_after'] == 1
            assert plank['output_after'] - plank['output_before'] == 2
            assert plank['work_wage']['amount'] == 2
            assert (trade['seller_id'], trade['buyer_id'], trade['site_id'],
                    trade['quantity'], trade['total_paid']) == (KEEPER, CARPENTER, CARPENTRY, 1, 2)
            assert crate['status'] == 'completed' and crate['npc_id'] == CARPENTER
            assert crate['input_before'] - crate['input_after'] == 1
            assert crate['output_after'] - crate['output_before'] == 1
            assert crate['work_wage']['amount'] == 1
            assert plank['finished_at'] <= trade['executed_at'] < crate['started_at']
            assert state.resources[CARPENTRY]['wood'] == 0
            assert state.resources[CARPENTRY]['plank'] == 1
            assert state.resources[CARPENTRY]['coin_copper'] == 2
            assert state.resources[RIDGE_WORKSHOP]['plank'] == state.resources[CARPENTER]['plank'] == 0
            assert state.resources[RIDGE_WORKSHOP]['crate'] == 1
            assert state.resources[RIDGE_WORKSHOP]['coin_copper'] == 0
            assert any(t['npc_id'] == CARPENTER and t['route_id'] == RIDGE_ROAD
                       and t['destination'] == CARPENTRY and t['status'] == 'arrived'
                       for t in state.travels.values())
            assert any(t['npc_id'] == CARPENTER and t['route_id'] == RIDGE_ROAD
                       and t['destination'] == RIDGE_WORKSHOP and t['status'] == 'arrived'
                       for t in state.travels.values())
            assert not any(j['npc_id'] == PLAYER for j in state.production_jobs.values())
            assert not any(t['buyer_id'] == PLAYER or t['seller_id'] == PLAYER
                           for t in state.market_trades.values())
            assert state.resources[PLAYER]['coin_copper'] == 0
            assert state.entities[PLAYER]['location_id'] == 'home'
            saved = ledger(store)
            deposits = [e for e in (json.loads(row[2]) for row in saved)
                        if e['event_type'] == 'WorkshopMaterialDeposited'
                        and e['actor_id'] == CARPENTER]
            assert len(deposits) == 1
            assert deposits[0]['data'] == {'site_id': RIDGE_WORKSHOP, 'resource': 'plank', 'quantity': 1}
            assert trade['executed_at'] <= deposits[0]['time'] <= crate['started_at']
            assert store.verify(WORLD).to_dict() == state.to_dict()
            assert store.db.execute('PRAGMA integrity_check').fetchone() == ('ok',)
            print('AUTONOMOUS_CARPENTRY ' + trace, flush=True)
        finally:
            clock.close_session(WORLD)
    with SQLiteEventStore(path) as reopened:
        assert reopened.verify(WORLD).to_dict() == state.to_dict()
        assert ledger(reopened) == saved


def test_predecessor_keeps_carpentry_player_only(tmp_path):
    with SQLiteEventStore(tmp_path / 'control.sqlite') as store:
        clock = TimeEngine(store)
        gateway = create_session(store, clock, player_needs_enabled=True, career_raw_materials=True)
        try:
            opening = store.verify(WORLD)
            assert NPC_PLANKS not in opening.production_recipes
            gateway.wait(600, command_id='control', expected_revision=opening.revision)
            state = store.verify(WORLD)
            assert state.resources[CARPENTRY]['wood'] == 1
            assert state.resources[CARPENTRY]['plank'] == 0
        finally:
            clock.close_session(WORLD)


def test_carpentry_profile_requires_trusted_exclusive_flag(tmp_path):
    with SQLiteEventStore(tmp_path / 'invalid.sqlite') as store:
        clock = TimeEngine(store)
        with pytest.raises(ValueError, match='trusted boolean'):
            create_session(store, clock, career_carpentry_autonomy=1)
        with pytest.raises(ValueError, match='mutually exclusive'):
            create_session(store, clock, career_carpentry_autonomy=True, career_raw_materials=True)
