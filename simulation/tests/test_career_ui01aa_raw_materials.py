"""01AA: real autonomous extraction, with an unchanged player-only control."""
import json
from pathlib import Path
import sys

import pytest

from carlos_sim import SQLiteEventStore, TimeEngine

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'scenarios' / 'test_village'))
from play_physical_supply import WORLD, PLAYER
from play_village_local import create_session
from play_village_woodcutter_genesis import FOREST, WOOD_RECIPE, WOOD_SECONDS
from play_village_charcoal_genesis import KEEPER, BURNER, KILN, CHARCOAL_RECIPE
from play_village_industry_genesis import MINE, MINE_RECIPE, MINE_SECONDS
from play_village_industry_trade_genesis import MINE_KEEPER
from play_village_industry_autonomy_genesis import SMITH, SMITH_RECIPE
from play_village_flax_genesis import FLAX_COPPER
from play_village_raw_materials_genesis import NPC_WOOD, NPC_ORE

HORIZON = 3600


def ledger(store):
    return tuple(store.db.execute(
        'SELECT seq, command_id, payload, hash FROM events WHERE world_id=? ORDER BY seq', (WORLD,)))


def test_existing_workers_extract_finite_raw_materials_without_player(tmp_path):
    path = tmp_path / 'raw.sqlite'
    with SQLiteEventStore(path) as store:
        clock = TimeEngine(store)
        gateway = create_session(store, clock, player_needs_enabled=True,
                                 career_raw_materials=True)
        try:
            opening = store.verify(WORLD)
            assert len(opening.npcs) == 26 and len(opening.locations) == 23
            assert opening.resources[PLAYER]['coin_copper'] == 0
            for site, reserve, product, keeper, player_recipe, npc_recipe in (
                (FOREST, 'standing_timber', 'wood', KEEPER, WOOD_RECIPE, NPC_WOOD),
                (MINE, 'iron_ore_reserve', 'iron_ore', MINE_KEEPER, MINE_RECIPE, NPC_ORE),
            ):
                assert opening.resources[site][reserve] == 1
                assert opening.resources[site][product] == 0
                assert opening.resources[site]['coin_copper'] == 2
                assert opening.resources[keeper]['coin_copper'] == 0
                old = dict(opening.production_recipes[player_recipe])
                assert old.pop('player_worker_id') == PLAYER
                old['id'] = npc_recipe
                assert old == dict(opening.production_recipes[npc_recipe])
            state = opening
            i = 0
            while state.time < HORIZON:
                old_time = state.time
                wait = min(120, HORIZON - old_time)
                i += 1
                gateway.wait(wait, command_id=f'raw-{i}', expected_revision=state.revision)
                state = store.load(WORLD)
                assert old_time < state.time <= old_time + wait
                assert sum(v.get('coin_copper', 0) for v in state.resources.values()) == FLAX_COPPER
                assert not any(j['npc_id'] == PLAYER for j in state.production_jobs.values())
                assert state.entities[PLAYER]['location_id'] == 'home'
                store.snapshot(WORLD)

            trace = json.dumps({
                'time': state.time,
                'jobs': [dict(j) for j in state.production_jobs.values()
                         if j['recipe_id'] in (NPC_WOOD, NPC_ORE, CHARCOAL_RECIPE, SMITH_RECIPE)],
                'sales': [dict(t) for t in state.market_trades.values()
                          if t['resource'] in ('wood', 'iron_ore', 'charcoal')],
                'balances': {k: dict(state.resources[k]) for k in (FOREST, MINE, KEEPER, MINE_KEEPER, BURNER, KILN, SMITH)},
            }, default=str)
            for site, reserve, keeper, recipe, duration in (
                (FOREST, 'standing_timber', KEEPER, NPC_WOOD, WOOD_SECONDS),
                (MINE, 'iron_ore_reserve', MINE_KEEPER, NPC_ORE, MINE_SECONDS),
            ):
                jobs = [j for j in state.production_jobs.values() if j['recipe_id'] == recipe]
                assert len(jobs) == 1, trace
                job, = jobs
                assert job['npc_id'] == keeper and job['status'] == 'completed', trace
                assert job['due'] - job['started_at'] == duration
                assert job['input_before'] - job['input_after'] == 1
                assert job['output_after'] - job['output_before'] == 1
                assert state.resources[site][reserve] == 0
                wage = job['work_wage']
                assert wage['worker_id'] == keeper and wage['amount'] == 2
                assert job['finished_at'] <= wage['paid_at']
                assert not any(t['resource'] in ('wood', 'iron_ore')
                               and t['stock_owner_id'] == site and t['executed_at'] < job['finished_at']
                               for t in state.market_trades.values())

            wood_sales = [t for t in state.market_trades.values()
                          if t['resource'] == 'wood' and t['stock_owner_id'] == FOREST]
            charcoal_jobs = [j for j in state.production_jobs.values()
                             if j['recipe_id'] == CHARCOAL_RECIPE and j['status'] == 'completed']
            # The exact 01AA CI trace demonstrated all four workers and all
            # three physical material sales; retain that established chain.
            assert len(wood_sales) == len(charcoal_jobs) == 1, trace
            burn, = charcoal_jobs
            wood_trade, = wood_sales
            ore_trade, = [t for t in state.market_trades.values()
                          if t['resource'] == 'iron_ore' and t['stock_owner_id'] == MINE]
            coal_trade, = [t for t in state.market_trades.values()
                           if t['resource'] == 'charcoal' and t['stock_owner_id'] == KILN]
            fitting, = [j for j in state.production_jobs.values()
                        if j['recipe_id'] == SMITH_RECIPE and j['status'] == 'completed']
            assert (wood_trade['buyer_id'], wood_trade['seller_id'],
                    wood_trade['quantity'], wood_trade['total_paid']) == (BURNER, KEEPER, 1, 1)
            assert (ore_trade['buyer_id'], ore_trade['seller_id'],
                    ore_trade['quantity'], ore_trade['total_paid']) == (SMITH, MINE_KEEPER, 1, 1)
            assert (coal_trade['buyer_id'], coal_trade['seller_id'],
                    coal_trade['quantity'], coal_trade['total_paid']) == (SMITH, BURNER, 1, 1)
            assert wood_trade['executed_at'] <= burn['started_at']
            assert burn['finished_at'] <= coal_trade['executed_at'] <= fitting['started_at']
            assert ore_trade['executed_at'] <= fitting['started_at']
            assert burn['npc_id'] == BURNER and burn['work_wage']['amount'] == 1
            assert fitting['npc_id'] == SMITH and fitting['work_wage']['amount'] == 2
            assert dict(fitting['input_before_by_resource']) == {'charcoal': 1, 'iron_ore': 1}
            assert dict(fitting['input_after_by_resource']) == {'charcoal': 0, 'iron_ore': 0}
            assert fitting['output_after'] - fitting['output_before'] == 1
            assert state.resources['forge']['iron_fitting'] == 1
            deposits = [e for e in (json.loads(row[2]) for row in ledger(store))
                        if e['event_type'] == 'WorkshopMaterialDeposited'
                        and e['actor_id'] in (BURNER, SMITH)]
            for actor, site, resource, trade, consumer in (
                (BURNER, KILN, 'wood', wood_trade, burn),
                (SMITH, 'forge', 'iron_ore', ore_trade, fitting),
                (SMITH, 'forge', 'charcoal', coal_trade, fitting),
            ):
                deposit, = [e for e in deposits if e['actor_id'] == actor
                            and e['data']['resource'] == resource]
                assert deposit['data'] == {'site_id': site, 'resource': resource, 'quantity': 1}
                assert trade['executed_at'] <= deposit['time'] <= consumer['started_at']
            assert state.resources[PLAYER]['coin_copper'] == 0
            assert not any(t['buyer_id'] == PLAYER or t['seller_id'] == PLAYER
                           for t in state.market_trades.values())
            # Assert the now-observed complete causal chain.
            print('RAW_MATERIALS_AUTONOMY ' + trace, flush=True)
            saved = ledger(store)
            assert store.verify(WORLD).to_dict() == state.to_dict()
            assert store.db.execute('PRAGMA integrity_check').fetchone() == ('ok',)
        finally:
            clock.close_session(WORLD)
    with SQLiteEventStore(path) as reopened:
        assert reopened.verify(WORLD).to_dict() == state.to_dict()
        assert ledger(reopened) == saved


def test_original_flax_profile_has_no_new_extraction_contracts(tmp_path):
    with SQLiteEventStore(tmp_path / 'control.sqlite') as store:
        clock = TimeEngine(store)
        gateway = create_session(store, clock, player_needs_enabled=True, career_flax=True)
        try:
            state = store.verify(WORLD)
            assert NPC_WOOD not in state.production_recipes and NPC_ORE not in state.production_recipes
            gateway.wait(600, command_id='control', expected_revision=state.revision)
            final = store.verify(WORLD)
            assert final.resources[FOREST]['standing_timber'] == 1
            assert final.resources[MINE]['iron_ore_reserve'] == 1
        finally:
            clock.close_session(WORLD)


def test_raw_materials_requires_trusted_exclusive_flag(tmp_path):
    with SQLiteEventStore(tmp_path / 'invalid.sqlite') as store:
        clock = TimeEngine(store)
        with pytest.raises(ValueError, match='trusted boolean'):
            create_session(store, clock, career_raw_materials=1)
        with pytest.raises(ValueError, match='mutually exclusive'):
            create_session(store, clock, career_raw_materials=True, career_flax=True)
