"""02A: identical opening world and strictly optional local shopping."""
from pathlib import Path
import sys

import pytest
from carlos_sim import SQLiteEventStore, TimeEngine

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'scenarios' / 'test_village'))
from play_physical_supply import WORLD
from play_village_local import create_session
from play_village_abundant_well_genesis import ABUNDANT_RESERVE


def test_shopping_profile_changes_only_trusted_planner_flags(tmp_path):
    openings = []
    for profile in ('control', 'shopping', 'bounded'):
        active = profile != 'control'
        with SQLiteEventStore(tmp_path / f'shopping-{profile}.sqlite') as store:
            clock = TimeEngine(store)
            gateway = create_session(store, clock, player_needs_enabled=True,
                                     career_abundant_well=not active, career_food_access=profile == 'shopping',
                                     career_bounded_food_access=profile == 'bounded')
            try:
                s = store.verify(WORLD)
                openings.append(s.to_dict())
                assert s.time == 0 and len(s.npcs) == 29 and len(s.locations) == 23
                assert sum(b.get('coin_copper', 0) for b in s.resources.values()) == 64
                assert s.resources['well']['groundwater_reserve'] == ABUNDANT_RESERVE
                assert gateway.engine.shopping_routes_enabled is active
                assert gateway.engine.bounded_shopping_legs_enabled is (profile == 'bounded')
                assert gateway.engine.seek_alternative_food_market_enabled is active
                assert gateway.engine.remember_unbought_stalls_enabled is active
                assert gateway.engine.finite_aquifer_pumping_enabled is True
                assert gateway.engine.professional_full_life_enabled is True
            finally:
                clock.close_session(WORLD)
    assert openings[0] == openings[1] == openings[2]


@pytest.mark.parametrize('flags', [
    {'career_food_access': 'true'},
    {'career_food_access': 1},
    {'career_food_access': True, 'career_abundant_well': True},
    {'career_food_access': True, 'career_crop_cycle': True},
    {'career_bounded_food_access': 'true'},
    {'career_bounded_food_access': True, 'career_food_access': True},
    {'career_regional_livelihoods': 'true'},
    {'career_regional_livelihoods': True, 'career_bounded_food_access': True},
    {'career_regional_livelihoods': True, 'career_earned_provisions': True},
    {'career_earned_provisions': 1},
])
def test_food_access_is_only_trusted_exclusive_bootstrap(tmp_path, flags):
    with SQLiteEventStore(tmp_path / 'invalid.sqlite') as store:
        clock = TimeEngine(store)
        with pytest.raises(ValueError):
            create_session(store, clock, **flags)
