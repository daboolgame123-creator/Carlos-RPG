"""02E: test an existing calibrated NPC metabolism, not a new rule."""
from dataclasses import replace
from play_village_abundant_well_genesis import prepare_career_abundant_well_genesis

NPC_DAILY_NEEDS = {
    'hunger_seconds_per_point': 3600,
    'activity_hunger_percent': 20,
}


def add_daily_needs_policy(result):
    """Shared trusted time-zero policy; does not allocate any inventory."""
    if any(e.event_type == 'MetabolismPolicyConfigured' for e in result):
        raise ValueError('unexpected preconfigured metabolism')
    template = next(e for e in result if e.event_type == 'LocationCreated')
    result.append(replace(template, event_type='MetabolismPolicyConfigured',
                          actor_id=None, cause='trusted 02E NPC day-scale calibration',
                          data=dict(NPC_DAILY_NEEDS)))


def prepare_career_daily_needs_genesis(events):
    result = list(events)
    prepare_career_abundant_well_genesis(result)
    add_daily_needs_policy(result)
    events[:] = result
