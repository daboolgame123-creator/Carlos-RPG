"""01W: real crop maturity, sale, physical deposit and second paid rope."""
import itertools
import json
from pathlib import Path
import sys

import pytest

from carlos_sim import SQLiteEventStore, TimeEngine
from carlos_sim.store import InvalidEvent

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'scenarios' / 'test_village'))
from play_physical_supply import WORLD, PLAYER
from play_village_local import create_session
from play_village_woodcutter_genesis import FOREST, FOREST_ROUTE, WOOD_RECIPE, WOOD_SECONDS, WOOD_WAGE
from play_village_earned_trade_genesis import WORKSHOP, WORK_ROAD, ROPE_RECIPE, SECOND_CUSTOMER
from play_village_cove_genesis import COVE, FISH_RECIPE
from play_village_cove_market_genesis import COVE_BUYER
from play_village_flax_genesis import (
    FLAX_FIELD, FLAX_FARMER, FLAX_ROAD, PLANT, HARVEST, PLAYER_ROPE, FLAX_COPPER,
    GROWTH_SECONDS,
)


def ledger(store):
    return tuple(store.db.execute(
        'SELECT seq, command_id, payload, hash FROM events WHERE world_id=? ORDER BY seq', (WORLD,)))


def test_second_rope_uses_purchased_planted_flax(tmp_path):
    path = tmp_path / 'flax.sqlite'
    with SQLiteEventStore(path) as store:
        clock = TimeEngine(store)
        gateway = create_session(store, clock, player_needs_enabled=True, career_flax=True)
        seq = itertools.count()

        def read():
            s = store.load(WORLD)
            assert sum(v.get('coin_copper', 0) for v in s.resources.values()) == FLAX_COPPER
            return s

        def call(method, *args):
            method(*args, command_id='flax-' + str(next(seq)),
                   expected_revision=read().revision)
            s = read()
            store.snapshot(WORLD)
            return s

        def reject(method, *args):
            before = ledger(store)
            with pytest.raises((InvalidEvent, ValueError, PermissionError)):
                call(method, *args)
            assert ledger(store) == before

        def jobs(s, recipe):
            return [j for j in s.production_jobs.values()
                    if j['recipe_id'] == recipe and j['status'] == 'completed']

        try:
            opening = read()
            assert len(opening.locations) == 23 and len(opening.npcs) == 26
            assert opening.resources[FLAX_FIELD]['flax'] == opening.resources[PLAYER]['flax'] == 0
            assert opening.resources[FLAX_FIELD]['water'] == opening.resources[FLAX_FIELD]['seed'] == 1
            assert opening.resources[WORKSHOP]['flax'] == 1
            reject(gateway.work, PLAYER_ROPE)
            state = opening
            # Preserve the existing NPC chain. No player action except waiting
            # until the initial rope is sold and the new crop is harvested.
            while state.time < 9000:
                if (jobs(state, HARVEST) and jobs(state, FISH_RECIPE)
                        and any(t['stock_owner_id'] == COVE and t['buyer_id'] == COVE_BUYER
                                for t in state.market_trades.values())
                        and any(t['resource'] == 'rope' for t in state.market_trades.values())):
                    break
                state = call(gateway.wait, min(120, 9000-state.time))

            trace = json.dumps({
                'time': state.time, 'field': dict(state.resources[FLAX_FIELD]),
                'workshop': dict(state.resources[WORKSHOP]),
                'jobs': [dict(j) for j in state.production_jobs.values()
                         if j['recipe_id'] in (PLANT, HARVEST, ROPE_RECIPE, FISH_RECIPE)],
                'farmer_location': state.entities[FLAX_FARMER]['location_id'],
            }, default=str)
            assert len(jobs(state, PLANT)) == len(jobs(state, HARVEST)) == 1, trace
            plant, = jobs(state, PLANT)
            harvest, = jobs(state, HARVEST)
            first, = jobs(state, ROPE_RECIPE)
            assert plant['npc_id'] == harvest['npc_id'] == FLAX_FARMER
            assert first['npc_id'] == SECOND_CUSTOMER
            assert plant['finished_at'] + GROWTH_SECONDS <= harvest['started_at']
            assert harvest['output_after'] - harvest['output_before'] == 1
            assert state.farm_plots[FLAX_FIELD]['matured'] == 1
            assert state.resources[FLAX_FIELD]['water'] == 0
            assert state.resources[FLAX_FIELD]['seed'] == 1
            assert state.resources[FLAX_FIELD]['flax'] == 1
            assert state.resources[FLAX_FIELD]['coin_copper'] == 0
            assert state.resources[WORKSHOP]['rope'] == state.resources[WORKSHOP]['flax'] == 0
            assert state.resources[WORKSHOP]['coin_copper'] == 3
            assert jobs(state, FISH_RECIPE)
            assert any(t['stock_owner_id'] == COVE and t['buyer_id'] == COVE_BUYER
                       for t in state.market_trades.values())
            assert not jobs(state, PLAYER_ROPE)
            assert state.entities[PLAYER]['location_id'] == 'home'
            quote, = [(ident, o) for ident, o in state.market_offers.items()
                      if o['site_id'] == FLAX_FIELD and o['resource'] == 'flax' and o['status'] == 'open']
            offer_id, offer = quote
            assert offer['seller_id'] == FLAX_FARMER and offer['unit_price'] == 1
            reject(gateway.buy, offer_id, 1, 1)
            # 01G-B allocated Carlos's opening wallet to real employers.
            # Earn the first purchasing coin using the existing signed wood job.
            assert state.resources[PLAYER]['coin_copper'] == 0
            assert state.resources[FOREST]['coin_copper'] == WOOD_WAGE
            call(gateway.move, FOREST_ROUTE)
            at_forest = call(gateway.wait, 60)
            assert at_forest.entities[PLAYER]['location_id'] == FOREST
            call(gateway.work, WOOD_RECIPE)
            cutting = call(gateway.wait, WOOD_SECONDS - 1)
            assert cutting.resources[PLAYER]['coin_copper'] == 0
            earned = call(gateway.wait, 1)
            wood, = jobs(earned, WOOD_RECIPE)
            assert wood['npc_id'] == PLAYER and wood['work_wage']['amount'] == WOOD_WAGE
            assert earned.resources[PLAYER]['coin_copper'] == WOOD_WAGE
            assert earned.resources[FOREST]['coin_copper'] == 0
            player_cash = earned.resources[PLAYER]['coin_copper']
            call(gateway.move, FOREST_ROUTE)
            call(gateway.wait, 60)
            call(gateway.move, 'home-trade-square')
            call(gateway.wait, 60)
            call(gateway.move, FLAX_ROAD)
            at_field = call(gateway.wait, 60)
            assert at_field.entities[PLAYER]['location_id'] == FLAX_FIELD
            assert at_field.resources[PLAYER]['coin_copper'] == WOOD_WAGE
            assert at_field.resources[FLAX_FIELD]['flax'] == 1
            reject(gateway.buy, offer_id, 2, 1)
            bought = call(gateway.buy, offer_id, 1, 1)
            assert bought.resources[PLAYER]['flax'] == 1
            assert bought.resources[PLAYER]['coin_copper'] == player_cash - 1
            assert bought.resources[FLAX_FIELD]['flax'] == 0
            assert bought.resources[FLAX_FIELD]['coin_copper'] == 1
            reject(gateway.deposit_material, PLAYER_ROPE, 'flax', 1)
            call(gateway.move, FLAX_ROAD)
            call(gateway.wait, 60)
            call(gateway.move, WORK_ROAD)
            arrived = call(gateway.wait, 60)
            assert arrived.entities[PLAYER]['location_id'] == WORKSHOP
            reject(gateway.work, PLAYER_ROPE)
            reject(gateway.deposit_material, PLAYER_ROPE, 'flax', 2)
            deposited = call(gateway.deposit_material, PLAYER_ROPE, 'flax', 1)
            assert deposited.resources[PLAYER]['flax'] == 0
            assert deposited.resources[WORKSHOP]['flax'] == 1
            call(gateway.work, PLAYER_ROPE)
            early = call(gateway.wait, 119)
            assert not jobs(early, PLAYER_ROPE)
            assert early.resources[PLAYER]['coin_copper'] == player_cash - 1
            final = call(gateway.wait, 1)
            second, = jobs(final, PLAYER_ROPE)
            trade, = [t for t in final.market_trades.values() if t['resource'] == 'flax']
            assert second['npc_id'] == PLAYER and second['work_wage']['amount'] == 3
            assert second['output_after'] - second['output_before'] == 1
            assert harvest['finished_at'] <= trade['executed_at'] < second['started_at']
            assert wood['finished_at'] <= trade['executed_at']
            assert first['finished_at'] < second['started_at']
            assert final.resources[WORKSHOP]['flax'] == 0
            assert final.resources[WORKSHOP]['coin_copper'] == 0
            assert final.resources[PLAYER]['coin_copper'] == player_cash + 2
            assert final.resources[WORKSHOP]['rope'] == 1
            saved = ledger(store)
            deposits = [json.loads(row[2]) for row in saved
                        if json.loads(row[2])['event_type'] == 'WorkshopMaterialDeposited'
                        and json.loads(row[2])['actor_id'] == PLAYER]
            assert len(deposits) == 1
            assert deposits[0]['data'] == {'site_id': WORKSHOP, 'resource': 'flax', 'quantity': 1}
            assert trade['executed_at'] <= deposits[0]['time'] <= second['started_at']
            assert store.verify(WORLD).to_dict() == final.to_dict()
            assert store.db.execute('PRAGMA integrity_check').fetchone() == ('ok',)
            print('FLAX_TO_SECOND_ROPE ' + json.dumps({
                'harvest_at': harvest['finished_at'], 'sale_at': trade['executed_at'],
                'second_rope_at': second['finished_at'], 'total_copper': FLAX_COPPER,
                'farm_revenue': 1, 'rope_wage': 3,
            }), flush=True)
        finally:
            clock.close_session(WORLD)
    with SQLiteEventStore(path) as reopened:
        assert reopened.verify(WORLD).to_dict() == final.to_dict()
        assert ledger(reopened) == saved


def test_flax_profile_requires_trusted_exclusive_flag(tmp_path):
    with SQLiteEventStore(tmp_path / 'invalid.sqlite') as store:
        clock = TimeEngine(store)
        with pytest.raises(ValueError, match='trusted boolean'):
            create_session(store, clock, career_flax=1)
        with pytest.raises(ValueError, match='mutually exclusive'):
            create_session(store, clock, career_flax=True, career_cove_market=True)
