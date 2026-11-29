"""02E compares the same real regional opening with one existing policy."""
from pathlib import Path
import sys

import pytest
from carlos_sim import SQLiteEventStore, TimeEngine
from carlos_sim.survival import apply_survival_elapsed, hunger_period
from carlos_sim.consumption import HUNGER_RELIEF_PER_FOOD

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'scenarios' / 'test_village'))
from play_physical_supply import WORLD
from play_village_local import create_session
from play_village_daily_needs_genesis import NPC_DAILY_NEEDS


def test_daily_needs_profile_preserves_opening_resources_and_agents(tmp_path):
    openings = []
    for calibrated in (False, True):
        with SQLiteEventStore(tmp_path / f'daily-{calibrated}.sqlite') as store:
            clock = TimeEngine(store)
            gateway = create_session(store, clock, player_needs_enabled=True,
                                     career_bounded_food_access=not calibrated,
                                     career_daily_needs=calibrated)
            try:
                state = store.verify(WORLD)
                assert state.time == 0 and len(state.npcs) == 29 and len(state.locations) == 23
                assert dict(state.metabolism_policy) == (NPC_DAILY_NEEDS if calibrated else {})
                assert sum(b.get('coin_copper', 0) for b in state.resources.values()) == 64
                assert gateway.engine.bounded_shopping_legs_enabled is True
                assert gateway.engine.shopping_routes_enabled is True
                assert gateway.engine.integrated_livelihoods_enabled is False
                raw = state.to_dict()
                assert hunger_period(raw) == (3600 if calibrated else 300)
                openings.append(raw)
            finally:
                clock.close_session(WORLD)
        with SQLiteEventStore(tmp_path / f'daily-{calibrated}.sqlite') as reopened:
            assert reopened.verify(WORLD).to_dict() == openings[-1]
    first, second = openings
    for key in ('resources', 'npcs', 'entities', 'locations', 'routes',
                'production_recipes', 'supply_circuits', 'player_needs',
                'npc_routines', 'market_stalls', 'farm_plots'):
        assert first[key] == second[key], key
    assert HUNGER_RELIEF_PER_FOOD == 25
    for raw, expected in ((first, 12), (second, 1)):
        raw['npcs']['nora']['needs']['hunger'] = 0
        apply_survival_elapsed(raw, 3600)
        assert raw['npcs']['nora']['needs']['hunger'] == expected


@pytest.mark.parametrize('flags', [
    {'career_daily_needs': 1},
    {'career_daily_needs': True, 'career_bounded_food_access': True},
    {'career_daily_needs': True, 'career_abundant_well': True},
])
def test_daily_needs_requires_exclusive_trusted_setup(tmp_path, flags):
    with SQLiteEventStore(tmp_path / 'invalid.sqlite') as store:
        with pytest.raises(ValueError):
            create_session(store, TimeEngine(store), **flags)
