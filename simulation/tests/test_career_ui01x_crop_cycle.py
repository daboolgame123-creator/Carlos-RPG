"""Real 01X water -> two plants -> harvests -> courier -> additional bread."""
from pathlib import Path
import json
import sys

from carlos_sim import SQLiteEventStore, TimeEngine

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'scenarios' / 'test_village'))
from play_physical_supply import WORLD, PLAYER
from play_village_local import create_session
from play_village_flax_genesis import FLAX_COPPER
from play_village_crop_cycle_genesis import (
    FARM, FARMER, HARVEST, PLANT, EAST_FIELD, GROWTH_SECONDS, FARM_SHIFT_END,
)


def run_rows(store):
    return tuple(store.db.execute(
        'SELECT seq, command_id, payload, hash FROM events WHERE world_id=? ORDER BY seq',
        (WORLD,)))


def test_repeat_crops_and_extra_bread_use_existing_seed_water_and_paid_harvest(tmp_path):
    path = tmp_path / 'crop-cycle.sqlite'
    with SQLiteEventStore(path) as store:
        clock = TimeEngine(store)
        gateway = create_session(store, clock, player_needs_enabled=True,
                                 career_crop_cycle=True)
        try:
            state = store.verify(WORLD)
            opening = state
            initial_grain = sum(b.get('grain', 0) for b in opening.resources.values())
            assert initial_grain == 6
            assert opening.farm_plots[FARM]['growth_seconds'] == GROWTH_SECONDS == 1800
            assert opening.npc_routines[FARMER]['work_end'] == FARM_SHIFT_END
            assert opening.resources['well']['water'] == 2
            assert opening.resources[FARM]['seed'] == 1
            assert opening.resources[FARM]['water'] == 0
            assert opening.resources[FARM]['coin_copper'] == 1
            assert opening.resources[EAST_FIELD]['coin_copper'] == 3
            assert opening.resources[FARMER]['coin_copper'] == 0
            assert opening.production_recipes[HARVEST]['wage_coin'] == 1

            def completed(recipe):
                return sorted((j for j in state.production_jobs.values()
                               if j['recipe_id'] == recipe and j['status'] == 'completed'),
                              key=lambda j: j['finished_at'])

            def wait_to(target):
                nonlocal state
                serial = 0
                while state.time < target:
                    serial += 1
                    previous = (state.time, state.revision)
                    gateway.wait(target-state.time, expected_revision=state.revision,
                                 command_id=f'crop-{target}-{serial}')
                    state = store.load(WORLD)
                    assert previous < (state.time, state.revision)
                    assert previous[0] <= state.time <= target
                    assert sum(b.get('coin_copper', 0) for b in state.resources.values()) == FLAX_COPPER
                    assert state.resources['well']['water'] + state.resources[FARM]['water'] + state.resources['huda']['water'] + state.farm_plots[FARM]['started'] == 2
                    store.snapshot(WORLD)

            wait_to(1800)
            assert not completed(HARVEST)
            assert state.farm_plots[FARM]['matured'] == 0
            for target in range(2400, 21601, 600):
                wait_to(target)
                harvests = completed(HARVEST)
                receipts = state.supply_circuits['huda']['grain_purchase']['receipts']
                if (len(harvests) == 2 and all('work_wage' in j for j in harvests)
                        and len(completed('grain-to-bread')) > initial_grain
                        and len([r for r in receipts if r['received_at'] is not None]) >= 2):
                    break

            receipts = state.supply_circuits['huda']['grain_purchase']['receipts']
            trace = json.dumps({'time': state.time,
                'farm': dict(state.resources[FARM]), 'well': dict(state.resources['well']),
                'nora': dict(state.resources[FARMER]),
                'nora_needs': dict(state.npcs[FARMER]['needs']),
                'nora_position': state.entities[FARMER]['location_id'],
                'plot': dict(state.farm_plots[FARM]),
                'courier': dict(state.resources['huda']),
                'bakery': dict(state.resources['bakery']),
                'market': dict(state.resources['market']),
                'plantings': [dict(j) for j in completed(PLANT)],
                'harvests': [dict(j) for j in completed(HARVEST)],
                'bakes': len(completed('grain-to-bread')),
                'grain_receipts': [dict(r) for r in receipts],
            }, default=str)
            plants, harvests, bakes = completed(PLANT), completed(HARVEST), completed('grain-to-bread')
            assert len(plants) == len(harvests) == 2, trace
            assert state.farm_plots[FARM]['started'] == state.farm_plots[FARM]['matured'] == 2
            assert state.resources[FARM]['seed'] == 1
            assert state.resources['well']['water'] == state.resources[FARM]['water'] == state.resources['huda']['water'] == 0
            assert state.resources[FARM]['crop_seeded'] == state.resources[FARM]['crop_ready'] == 0
            assert all(j['npc_id'] == FARMER for j in plants + harvests)
            assert all(j['output_after'] - j['output_before'] == 3 for j in harvests)
            assert all(j['work_wage']['worker_id'] == FARMER and j['work_wage']['amount'] == 1
                       for j in harvests), trace
            for planted, harvested in zip(plants, harvests):
                assert planted['finished_at'] + GROWTH_SECONDS <= harvested['started_at']
                assert harvested['finished_at'] <= harvested['work_wage']['paid_at']
            assert harvests[0]['finished_at'] <= plants[1]['started_at']
            assert len(bakes) > initial_grain, trace
            assert all(j['npc_id'] == 'basim' for j in bakes)
            assert sum(b.get('grain', 0) for b in state.resources.values()) + len(bakes) + sum(
                j['status'] == 'running' and j['recipe_id'] == 'grain-to-bread'
                for j in state.production_jobs.values()) == initial_grain + 6
            assert len(receipts) >= 2 and sum(r['received_at'] is not None for r in receipts) >= 2, trace
            assert any(r['delivered_at'] >= harvests[0]['finished_at']
                       and r['received_at'] is not None for r in receipts)
            saved = run_rows(store)
            events = [json.loads(row[2]) for row in saved]
            grow = [e for e in events if e['event_type'] == 'CropGrowthStarted' and e['data']['site_id'] == FARM]
            assert len(grow) == 2
            assert all(e['time'] >= p['finished_at'] for e, p in zip(grow, plants))
            water_drops = [e for e in events if e['event_type'] == 'SupplyCargoDelivered'
                           and e['actor_id'] == 'huda' and e['data']['resource'] == 'water']
            assert len(water_drops) == 2
            assert all(d['time'] <= g['time'] for d, g in zip(water_drops, grow))
            assert state.entities[PLAYER]['location_id'] == 'home'
            assert dict(state.resources[PLAYER]) == dict(opening.resources[PLAYER])
            assert not any(t['buyer_id'] == PLAYER or t['seller_id'] == PLAYER for t in state.market_trades.values())
            assert not any(j['npc_id'] == PLAYER for j in state.production_jobs.values())
            assert store.verify(WORLD).to_dict() == state.to_dict()
            store.snapshot(WORLD)
            assert store.db.execute('PRAGMA integrity_check').fetchone() == ('ok',)
            print('REGIONAL_CROP_CYCLE ' + json.dumps({
                'time': state.time, 'harvests': len(harvests), 'grown_grain': 6,
                'bread_jobs': len(bakes), 'settled_grain': sum(r['received_at'] is not None for r in receipts),
                'nora_harvest_wages': 2, 'seed_remaining': 1, 'well_water_remaining': 0,
                'total_copper': FLAX_COPPER,
            }), flush=True)
        finally:
            clock.close_session(WORLD)
    with SQLiteEventStore(path) as reopened:
        assert reopened.verify(WORLD).to_dict() == state.to_dict()
        assert run_rows(reopened) == saved
