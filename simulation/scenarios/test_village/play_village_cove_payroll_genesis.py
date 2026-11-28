"""01V: two genuine local food purchases fund the next fishing wage."""
from dataclasses import replace

from play_village_cove_genesis import prepare_career_cove_genesis, COVE, COVE_COPPER
from play_village_economic_genesis import CASH

BUYERS = ('cove_resident_amal', 'cove_resident_samer')
PAYROLL_COPPER = COVE_COPPER + 4


def prepare_career_cove_payroll_genesis(events):
    result = list(events)
    prepare_career_cove_genesis(result)
    template = next(e for e in result if e.event_type == 'LocationCreated')
    cause = 'trusted opt-in 01V repeat catch financed by physical sales'

    def add(kind, data):
        result.append(replace(template, event_type=kind, cause=cause, data=data))

    i, = [i for i, e in enumerate(result)
          if e.event_type == 'ResourceChanged' and e.data['owner_id'] == COVE
          and e.data['resource'] == 'fish_stock']
    old = result[i]
    if old.data['current'] != 1 or old.data['previous'] is not None:
        raise ValueError('unexpected cove opening catch reserve')
    # A second explicitly declared finite natural input, not regeneration.
    result[i] = replace(old, cause=cause, data={**old.data, 'current': 2})
    for who, name in zip(BUYERS, ('Amal', 'Samer')):
        add('EntityCreated', {'id': who, 'name': name,
                              'controller': 'npc', 'location_id': COVE})
        add('NPCConfigured', {'npc_id': who, 'role': 'resident',
            'needs': {'hunger': 80, 'fatigue': 0, 'safety': 0},
            'goals': {'earn': 40, 'explore': 10, 'survive': 30}})
        add('NPCRoutineConfigured', {'npc_id': who, 'home_id': COVE,
            'workplace_id': None, 'work_start': 0, 'work_end': 0})
        for item, quantity in ((CASH, 2), ('food', 0), ('labor_units', 0),
                               ('investigation_attempts', 0)):
            add('ResourceChanged', {'owner_id': who, 'resource': item,
                'previous': None, 'current': quantity, 'source': 'initialization'})
    if sum(e.data['current'] for e in result if e.event_type == 'ResourceChanged'
           and e.data['resource'] == CASH) != PAYROLL_COPPER:
        raise ValueError('cove payroll must preserve declared opening copper')
    events[:] = result
