"""Trusted session-only pilot; identical genesis and no changed defaults."""
from pathlib import Path
import sys

import pytest

from carlos_sim import SQLiteEventStore, TimeEngine

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'scenarios' / 'test_village'))
from play_physical_supply import WORLD
from play_village_local import create_session


def test_pilot_changes_only_shopping_flag_and_preserves_genesis(tmp_path):
    beginnings = []
    configurations = []
    for name, options in [('default', {}), ('off', {'food_shopping_pilot': False}),
                          ('on', {'food_shopping_pilot': True})]:
        with SQLiteEventStore(tmp_path / (name + '.sqlite')) as store:
            clock = TimeEngine(store)
            gateway = create_session(store, clock, player_needs_enabled=True,
                                     career_bread_autonomy=True, **options)
            try:
                state = store.verify(WORLD)
                beginnings.append((state.to_dict(), tuple(store.db.execute(
                    'SELECT seq,command_id,payload,hash FROM events WHERE world_id=? ORDER BY seq',
                    (WORLD,)))))
                configurations.append({k: v for k, v in vars(gateway.engine).items()
                                       if type(v) in (bool, int, str)})
            finally:
                clock.close_session(WORLD)
    assert beginnings[0] == beginnings[1] == beginnings[2]
    assert configurations[0] == configurations[1]
    assert {key for key in configurations[0]
            if configurations[0][key] != configurations[2][key]} == {'shopping_routes_enabled'}
    assert configurations[2]['shopping_routes_enabled'] is True
    assert configurations[0]['shopping_routes_enabled'] is False
    assert configurations[2]['remember_unbought_stalls_enabled'] is False
    assert configurations[2]['seek_alternative_food_market_enabled'] is False


@pytest.mark.parametrize('options', [
    {'food_shopping_pilot': 1}, {'food_shopping_pilot': 'yes'},
    {'food_shopping_pilot': None}, {'food_shopping_pilot': True},
    {'food_shopping_pilot': True, 'career_flax': True},
    {'food_shopping_pilot': True, 'career_bread_autonomy': True, 'career_flax': True},
])
def test_invalid_pilot_rejected_before_world_creation(tmp_path, options):
    with SQLiteEventStore(tmp_path / 'invalid.sqlite') as store:
        clock = TimeEngine(store)
        with pytest.raises(ValueError):
            create_session(store, clock, **options)
        assert store.db.execute('SELECT COUNT(*) FROM worlds').fetchone()[0] == 0
        assert store.db.execute('SELECT COUNT(*) FROM events').fetchone()[0] == 0
