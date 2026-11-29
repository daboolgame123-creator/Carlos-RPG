"""01V: explicit local demand for a genuine finite cove catch."""
from dataclasses import replace

from play_village_cove_genesis import (
    prepare_career_cove_genesis, COVE, COVE_COPPER,
)
from play_village_economic_genesis import CASH

COVE_BUYER = 'cove_resident_dima'
BUYER_COPPER = 2
COVE_MARKET_COPPER = COVE_COPPER + BUYER_COPPER


def prepare_career_cove_market_genesis(events, *, buyer_copper=BUYER_COPPER):
    """An isolated time-zero profile, not a post-bootstrap cash grant.

    The zero-copper variant is a test control only. The actual playable
    profile includes one additional resident and her two opening coins.
    """
    if type(buyer_copper) is not int or buyer_copper not in (0, BUYER_COPPER):
        raise ValueError('invalid opening buyer allocation')
    result = list(events)
    prepare_career_cove_genesis(result)
    template = next(e for e in result if e.event_type == 'LocationCreated')
    cause = 'trusted opt-in 01V local demand for cove catch'

    def add(kind, data):
        result.append(replace(template, event_type=kind, cause=cause, data=data))

    add('EntityCreated', {'id': COVE_BUYER, 'name': 'ديمة',
                          'controller': 'npc', 'location_id': COVE})
    add('NPCConfigured', {'npc_id': COVE_BUYER, 'role': 'resident',
        'needs': {'hunger': 80, 'fatigue': 0, 'safety': 0},
        'goals': {'earn': 0, 'explore': 0, 'survive': 30}})
    add('NPCRoutineConfigured', {'npc_id': COVE_BUYER, 'home_id': COVE,
        'workplace_id': None, 'work_start': 0, 'work_end': 0})
    for item, quantity in ((CASH, buyer_copper), ('food', 0),
                           ('labor_units', 0), ('investigation_attempts', 0)):
        add('ResourceChanged', {'owner_id': COVE_BUYER, 'resource': item,
            'previous': None, 'current': quantity, 'source': 'initialization'})
    if sum(e.data['current'] for e in result if e.event_type == 'ResourceChanged'
           and e.data['resource'] == CASH) != COVE_COPPER + buyer_copper:
        raise ValueError('cove market opening copper must be conserved')
    events[:] = result
