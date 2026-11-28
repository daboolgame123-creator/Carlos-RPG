"""01Z: practically inexhaustible source, using the existing finite ledger.

Owner-approved gameplay simplification: no geological scarcity at the
one-year playable horizon. The number is an explicit time-zero stock,
not a silent runtime refill or a change to the production authority.
"""
from dataclasses import replace

from play_village_aquifer_genesis import (
    prepare_career_aquifer_genesis, WELL, INITIAL_RESERVE, AQUIFER_COPPER,
)
from play_village_economic_genesis import CASH

ABUNDANT_RESERVE = 1_000_000


def prepare_career_abundant_well_genesis(events):
    result = list(events)
    prepare_career_aquifer_genesis(result)
    i, = [i for i, e in enumerate(result)
          if e.event_type == 'ResourceChanged' and e.data['owner_id'] == WELL
          and e.data['resource'] == 'groundwater_reserve']
    old = result[i]
    if (old.data['previous'] is not None or old.data['source'] != 'initialization'
            or old.data['current'] != INITIAL_RESERVE):
        raise ValueError('unexpected 01Y geological opening reserve')
    result[i] = replace(old, cause='trusted opt-in 01Z practically inexhaustible well source',
                        data={**old.data, 'current': ABUNDANT_RESERVE})
    if sum(e.data['current'] for e in result if e.event_type == 'ResourceChanged'
           and e.data['resource'] == CASH) != AQUIFER_COPPER:
        raise ValueError('abundant well must preserve the existing cash allocation')
    events[:] = result
