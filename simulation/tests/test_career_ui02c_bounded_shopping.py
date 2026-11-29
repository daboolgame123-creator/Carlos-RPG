"""02C: one real completed directed leg, one bounded shopping revisit."""
from types import SimpleNamespace

import pytest

from carlos_sim import LivingWorldEngine, SQLiteEventStore, TimeEngine
from carlos_sim.market_navigation import (
    SHOPPING_LEG_REVISIT_SECONDS, shopping_leg_recently_repeated,
)


def state(*, now=900, here='farm', owner='nora', status='arrived', route='farm-bakery'):
    return SimpleNamespace(time=now, entities={'nora': {'location_id': here}},
        travels={'actual': {'npc_id': owner, 'route_id': route, 'origin': 'farm',
                            'destination': 'bakery', 'status': status,
                            'arrived_at': 600 if status == 'arrived' else None}})


def test_repeat_leg_delay_only_own_direction_and_actual_arrival():
    assert shopping_leg_recently_repeated(state(), 'nora', 'farm-bakery')
    # Returning along the same physical road is not a repeated direction.
    assert not shopping_leg_recently_repeated(state(here='bakery'), 'nora', 'farm-bakery')
    assert not shopping_leg_recently_repeated(state(owner='huda'), 'nora', 'farm-bakery')
    assert not shopping_leg_recently_repeated(state(status='traveling'), 'nora', 'farm-bakery')
    assert not shopping_leg_recently_repeated(state(), 'nora', 'farm-well')
    assert shopping_leg_recently_repeated(
        state(now=600 + SHOPPING_LEG_REVISIT_SECONDS - 1), 'nora', 'farm-bakery')
    assert not shopping_leg_recently_repeated(
        state(now=600 + SHOPPING_LEG_REVISIT_SECONDS), 'nora', 'farm-bakery')


@pytest.mark.parametrize('invalid', [True, 'true', 1, None])
def test_bounded_shopping_cannot_be_enabled_without_explicit_shopping(tmp_path, invalid):
    with SQLiteEventStore(tmp_path / 'bounds.sqlite') as store:
        with pytest.raises(ValueError, match='bounded shopping legs'):
            LivingWorldEngine(store, TimeEngine(store), bounded_shopping_legs_enabled=invalid)
