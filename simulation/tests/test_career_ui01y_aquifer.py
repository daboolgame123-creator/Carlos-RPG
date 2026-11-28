"""01Y: genuine groundwater pumping enables a third crop; no artificial rain."""
from pathlib import Path
import json
import sys

import pytest

from carlos_sim import SQLiteEventStore, TimeEngine
from carlos_sim.economic_autonomy import choose_local_production

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'scenarios' / 'test_village'))
from play_physical_supply import WORLD, PLAYER
from play_village_local import create_session
from play_village_crop_cycle_genesis import FARM, FARMER, HARVEST, PLANT, GROWTH_SECONDS
from play_village_aquifer_genesis import (
    WELL, PUMPER, PUMP_RECIPE, PUMP_SECONDS, PUMP_PAYROLL,
    INITIAL_RESERVE, INITIAL_SURFACE, AQUIFER_COPPER,
)
from play_village_abundant_well_genesis import ABUNDANT_RESERVE


@pytest.mark.parametrize('abundant', [False, True], ids=['01Y-finite', '01Z-abundant'])
def test_paid_pumping_moves_finite_groundwater_through_real_courier_to_third_crop(tmp_path, abundant):
    database = tmp_path / 'aquifer.sqlite'
    with SQLiteEventStore(database) as store:
        clock = TimeEngine(store)
        gateway = create_session(store, clock, player_needs_enabled=True,
                                 career_aquifer=not abundant, career_abundant_well=abundant)
        opening_reserve = ABUNDANT_RESERVE if abundant else INITIAL_RESERVE
        try:
            opening = store.verify(WORLD)
            assert len(opening.npcs) == 29 and len(opening.locations) == 23
            assert opening.resources[WELL]['water'] == INITIAL_SURFACE
            assert opening.resources[WELL]['groundwater_reserve'] == opening_reserve
            assert opening.resources[WELL]['coin_copper'] == PUMP_PAYROLL
            assert opening.resources[PUMPER]['coin_copper'] == 0
            assert opening.hydrology_sources[WELL]['capacity'] == INITIAL_SURFACE
            assert choose_local_production(opening, PUMPER, finite_aquifer_enabled=True) is None
            initial_water = sum(b.get('water', 0) for b in opening.resources.values())
            state = opening
            serial = 0

            def jobs(recipe, status=None):
                return sorted((j for j in state.production_jobs.values()
                               if j['recipe_id'] == recipe and
                               (status is None or j['status'] == status)),
                              key=lambda j: j['started_at'])

            def conserve():
                stock = state.resources
                pumps = jobs(PUMP_RECIPE)
                completed = jobs(PUMP_RECIPE, 'completed')
                pending = jobs(PUMP_RECIPE, 'running')
                assert stock[WELL]['groundwater_reserve'] + len(pumps) == opening_reserve
                assert (sum(b.get('water', 0) for b in stock.values())
                        + sum(p['started'] for p in state.farm_plots.values())
                        + stock[WELL]['groundwater_reserve'] + len(pending)
                        == initial_water + opening_reserve)
                assert 0 <= stock[WELL]['water'] <= INITIAL_SURFACE
                assert state.hydrology_sources[WELL]['received_total'] == 0
                assert len(pumps) <= PUMP_PAYROLL
                assert all(b['started_at'] - a['started_at'] >= 4*3600
                           for a, b in zip(pumps, pumps[1:]))
                assert all(j['work_wage']['worker_id'] == PUMPER and
                           j['work_wage']['amount'] == 1 and
                           j['finished_at'] - j['started_at'] == PUMP_SECONDS
                           for j in completed)
                assert stock[WELL]['coin_copper'] == PUMP_PAYROLL - len(completed)
                assert sum(b.get('coin_copper', 0) for b in stock.values()) == AQUIFER_COPPER

            conserve()
            for target in range(600, 21601, 600):
                while state.time < target:
                    serial += 1
                    before = (state.time, state.revision)
                    gateway.wait(target-state.time, expected_revision=state.revision,
                                 command_id=f'aquifer-{serial}')
                    state = store.load(WORLD)
                    assert before < (state.time, state.revision)
                    assert state.time <= target
                    conserve()
                    store.snapshot(WORLD)
                if len(jobs(HARVEST, 'completed')) >= 3:
                    break
            pumps = jobs(PUMP_RECIPE, 'completed')
            plants = jobs(PLANT, 'completed')
            harvests = jobs(HARVEST, 'completed')
            trace = json.dumps({'time': state.time,
                'well': dict(state.resources[WELL]), 'farm': dict(state.resources[FARM]),
                'pumper': dict(state.resources[PUMPER]), 'nora': dict(state.resources[FARMER]),
                'pumper_needs': dict(state.npcs[PUMPER]['needs']),
                'nora_needs': dict(state.npcs[FARMER]['needs']),
                'huda_needs': dict(state.npcs['huda']['needs']),
                'plot': dict(state.farm_plots[FARM]), 'pumps': [dict(j) for j in jobs(PUMP_RECIPE)],
                'plants': [dict(j) for j in plants], 'harvests': [dict(j) for j in harvests],
                'grain_receipts': [dict(r) for r in state.supply_circuits['huda']['grain_purchase']['receipts']],
            }, default=str)
            assert pumps and len(plants) >= 3 and len(harvests) >= 3, trace
            third = harvests[2]
            assert third['npc_id'] == FARMER
            assert third['output_after'] - third['output_before'] == 3
            assert third['work_wage']['amount'] == 1
            assert state.farm_plots[FARM]['matured'] >= 3
            assert plants[2]['finished_at'] + GROWTH_SECONDS <= third['started_at']
            saved = tuple(store.db.execute(
                'SELECT seq, command_id, payload, hash FROM events WHERE world_id=? ORDER BY seq', (WORLD,)))
            events = [json.loads(row[2]) for row in saved]
            drops = [e for e in events if e['event_type'] == 'SupplyCargoDelivered'
                     and e['actor_id'] == 'huda' and e['data']['resource'] == 'water']
            growth = [e for e in events if e['event_type'] == 'CropGrowthStarted'
                      and e['data']['site_id'] == FARM]
            assert len(drops) >= 3 and len(growth) >= 3
            assert pumps[0]['finished_at'] <= drops[2]['time'] <= growth[2]['time']
            assert growth[2]['time'] + GROWTH_SECONDS <= third['started_at']
            assert not any(e['event_type'] == 'RainWaterRecorded' for e in events)
            assert state.entities[PLAYER]['location_id'] == 'home'
            assert dict(state.resources[PLAYER]) == dict(opening.resources[PLAYER])
            assert not any(j['npc_id'] == PLAYER for j in state.production_jobs.values())
            assert not any(t['buyer_id'] == PLAYER or t['seller_id'] == PLAYER
                           for t in state.market_trades.values())
            assert store.verify(WORLD).to_dict() == state.to_dict()
            store.snapshot(WORLD)
            assert store.db.execute('PRAGMA integrity_check').fetchone() == ('ok',)
            print('REGIONAL_AQUIFER_CROP ' + json.dumps({
                'time': state.time, 'pump_jobs': len(pumps),
                'abundant': abundant, 'opening_groundwater': opening_reserve,
                'groundwater_remaining': state.resources[WELL]['groundwater_reserve'],
                'water_deliveries': len(drops), 'harvests': len(harvests),
                'third_harvest_finished_at': third['finished_at'],
                'third_harvest_wage': third['work_wage']['amount'],
                'total_copper': AQUIFER_COPPER,
            }), flush=True)
        finally:
            clock.close_session(WORLD)
    with SQLiteEventStore(database) as reopened:
        assert reopened.verify(WORLD).to_dict() == state.to_dict()
        assert tuple(reopened.db.execute(
            'SELECT seq, command_id, payload, hash FROM events WHERE world_id=? ORDER BY seq',
            (WORLD,))) == saved


def test_abundant_source_covers_hundreds_of_years_without_free_surface_water(tmp_path):
    # Max one started pump per four hours, even with continuously funded
    # wages, no hunger, full staffing and immediate removal of every unit.
    # At six starts/day, 400 leap-length years still cannot exhaust this stock.
    assert ABUNDANT_RESERVE > 400 * 366 * 6
    with SQLiteEventStore(tmp_path / 'abundant-opening.sqlite') as store:
        clock = TimeEngine(store)
        create_session(store, clock, player_needs_enabled=True, career_abundant_well=True)
        try:
            s = store.verify(WORLD)
            assert s.resources[WELL]['groundwater_reserve'] == ABUNDANT_RESERVE
            assert s.resources[WELL]['water'] == INITIAL_SURFACE
            assert s.resources[WELL]['coin_copper'] == PUMP_PAYROLL
            assert s.resources[PUMPER]['coin_copper'] == 0
            assert choose_local_production(s, PUMPER, finite_aquifer_enabled=True) is None
            assert sum(b.get('coin_copper', 0) for b in s.resources.values()) == AQUIFER_COPPER
            assert not s.production_jobs
        finally:
            clock.close_session(WORLD)
