"""02F: compose two verified, existing time-zero scenario capabilities."""
from play_village_daily_needs_genesis import add_daily_needs_policy
from play_village_earned_provisions_genesis import prepare_career_earned_provisions_genesis


def prepare_career_daily_livelihoods_genesis(events):
    result = list(events)
    prepare_career_earned_provisions_genesis(result)
    add_daily_needs_policy(result)
    events[:] = result
