"""01X: actual renewable seed cycles, finite water, funded harvests.

This is a separate accelerated-play trial, not a claim that biological
wheat grows in half an hour. The existing east field already uses this
demo interval. All material and money totals remain exactly 01W's.
"""
from dataclasses import replace

from play_village_flax_genesis import prepare_career_flax_genesis, FLAX_COPPER
from play_village_farm_carpentry_genesis import FIELD as EAST_FIELD, GROWTH_SECONDS
from play_village_economic_genesis import CASH

FARM = 'farm'
FARMER = 'nora'
HARVEST = 'finite-harvest'
PLANT = 'seed-planting'
FARM_SHIFT_END = 21600
HARVEST_WAGE = 1


def prepare_career_crop_cycle_genesis(events):
    result = list(events)
    prepare_career_flax_genesis(result)
    template = next(e for e in result if e.event_type == 'LocationCreated')
    cause = 'trusted opt-in 01X bounded crop-cycle balance and harvest wage'

    def modify(kind, predicate, expected, updates):
        i, = [i for i, e in enumerate(result)
              if e.event_type == kind and predicate(e.data)]
        old = result[i]
        if any(old.data.get(key) != value for key, value in expected.items()):
            raise ValueError('unexpected 01W base event: ' + kind)
        result[i] = replace(old, cause=cause, data={**old.data, **updates})

    modify('FarmPlotConfigured', lambda d: d['site_id'] == FARM,
           {'growth_seconds': 86400, 'capacity': 1},
           {'growth_seconds': GROWTH_SECONDS})
    modify('NPCRoutineConfigured', lambda d: d['npc_id'] == FARMER,
           {'workplace_id': FARM, 'work_end': 3000},
           {'work_end': FARM_SHIFT_END})
    # Reallocate ONE existing coin from an idle player-only east-field till.
    # Three remain there, sufficient for its individual two-coin contracts.
    modify('ResourceChanged', lambda d: d['owner_id'] == EAST_FIELD and d['resource'] == CASH,
           {'previous': None, 'current': 4, 'source': 'initialization'},
           {'current': 3})
    modify('ResourceChanged', lambda d: d['owner_id'] == FARM and d['resource'] == CASH,
           {'previous': None, 'current': 0, 'source': 'initialization'},
           {'current': 1})
    # Initialize previously unknown Nora cash explicitly at zero before the
    # prospective signed harvest wage. No retrospective money or new coins.
    if any(e.event_type == 'ResourceChanged' and e.data['owner_id'] == FARMER
           and e.data['resource'] == CASH for e in result):
        raise ValueError('unexpected pre-existing Nora wallet')
    result.append(replace(template, event_type='ResourceChanged', cause=cause,
        data={'owner_id': FARMER, 'resource': CASH, 'previous': None,
              'current': 0, 'source': 'initialization'}))
    result.append(replace(template, event_type='ProductionCashWageSigned', cause=cause,
        data={'recipe_id': HARVEST, 'amount': HARVEST_WAGE}))
    if sum(e.data['current'] for e in result if e.event_type == 'ResourceChanged'
           and e.data['resource'] == CASH) != FLAX_COPPER:
        raise ValueError('crop-cycle profile must preserve 01W opening copper')
    events[:] = result
