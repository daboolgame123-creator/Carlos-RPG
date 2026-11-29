"""01Z: isolate background hunger timing from food supply and activity costs.

Reuse the exact 01X 25-NPC diagnostic and its wait/replay/conservation gates.
Only a supported time-zero metabolism setting changes. No engine changes,
additional food, opening copper, jobs, or new behavior flags.
"""
from dataclasses import replace

import play_village_local
import test_career_ui01x_day_diagnostic as day
from play_physical_supply import WORLD
from play_village_cove_market_genesis import prepare_career_cove_market_genesis
from carlos_sim.survival import ALLOWED_HUNGER_PERIODS, HUNGER_SECONDS_PER_POINT

PERIOD = 3600


def prepare_calibrated_cove(events):
    result = list(events)
    prepare_career_cove_market_genesis(result)
    if any(e.event_type == 'MetabolismPolicyConfigured' for e in result):
        raise ValueError('01X baseline already defines a metabolism policy')
    template = next(e for e in result if e.event_type == 'LocationCreated')
    result.append(replace(template, event_type='MetabolismPolicyConfigured',
        cause='01Z existing supported slower background metabolism diagnostic',
        data={'hunger_seconds_per_point': PERIOD}))
    events[:] = result


def test_cove_day_existing_hourly_hunger_policy(tmp_path, monkeypatch):
    assert HUNGER_SECONDS_PER_POINT == 300
    assert PERIOD in ALLOWED_HUNGER_PERIODS
    monkeypatch.setattr(play_village_local, 'prepare_career_cove_market_genesis',
                        prepare_calibrated_cove)
    original = day.create_session

    def checked_session(store, clock, **kwargs):
        gateway = original(store, clock, **kwargs)
        opening = store.verify(WORLD)
        assert dict(opening.metabolism_policy) == {'hunger_seconds_per_point': PERIOD}
        assert sum(v.get('coin_copper', 0) for v in opening.resources.values()) == 58
        assert sum(opening.resources[n].get('food', 0) for n in opening.npcs) == 34
        print('CAREER_METABOLISM_ARM hourly_background_only; activity_percent=100', flush=True)
        return gateway

    monkeypatch.setattr(day, 'create_session', checked_session)
    day.test_cove_market_twentyfour_hour_diagnostic(tmp_path)
