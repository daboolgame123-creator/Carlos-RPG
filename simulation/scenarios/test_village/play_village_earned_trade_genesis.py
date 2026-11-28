"""01S: the second buyer has to earn the money before consuming food."""
from dataclasses import replace

from play_village_regional_trader_genesis import (
    prepare_career_regional_trader_genesis, SQUARE, SECOND_CUSTOMER, TRADER_COPPER,
)
from play_village_economic_genesis import CASH

WORKSHOP = 'rope_workshop'
WORK_ROAD = 'square-rope-workshop'
ROPE_RECIPE = 'bashir-twist-rope'
WORK_SECONDS = 120
WORK_SHIFT_END = 180


def prepare_career_earned_trade_genesis(events):
    result = list(events)
    prepare_career_regional_trader_genesis(result)
    template = next(e for e in result if e.event_type == 'LocationCreated')
    cause = 'trusted opt-in 01S actual earned customer income'

    def add(kind, data):
        result.append(replace(template, event_type=kind, cause=cause, data=data))

    def replace_one(kind, predicate, updates):
        i, = [i for i, e in enumerate(result)
              if e.event_type == kind and predicate(e.data)]
        old = result[i]
        result[i] = replace(old, cause=cause, data={**old.data, **updates})

    # Define both endpoints before using them; preserve existing event order.
    square_index, = [i for i, e in enumerate(result)
                     if e.event_type == 'LocationCreated' and e.data['id'] == SQUARE]
    result[square_index+1:square_index+1] = [
        replace(template, cause=cause, data={'id': WORKSHOP, 'name': 'Rope workshop'}),
        replace(template, event_type='RouteCreated', cause=cause,
                data={'id': WORK_ROAD, 'a': SQUARE, 'b': WORKSHOP, 'seconds': 60}),
    ]
    replace_one('EntityCreated', lambda d: d['id'] == SECOND_CUSTOMER,
                {'location_id': WORKSHOP})
    replace_one('NPCConfigured', lambda d: d['npc_id'] == SECOND_CUSTOMER,
                {'role': 'rope_maker', 'needs': {'hunger': 70, 'fatigue': 0, 'safety': 0}})
    replace_one('NPCRoutineConfigured', lambda d: d['npc_id'] == SECOND_CUSTOMER,
                {'workplace_id': WORKSHOP, 'work_start': 0, 'work_end': WORK_SHIFT_END})
    i, = [i for i, e in enumerate(result)
          if e.event_type == 'ResourceChanged' and e.data['owner_id'] == SECOND_CUSTOMER
          and e.data['resource'] == CASH]
    if result[i].data['current'] != 3:
        raise ValueError('unexpected second customer opening cash')
    replace_one('ResourceChanged',
                lambda d: d['owner_id'] == SECOND_CUSTOMER and d['resource'] == CASH,
                {'current': 0})
    # Move exactly Bashir's three opening coins to the employer. No new cash.
    for item, quantity in ((CASH, 3), ('flax', 1), ('rope', 0), ('spindle', 1)):
        add('ResourceChanged', {'owner_id': WORKSHOP, 'resource': item,
            'previous': None, 'current': quantity, 'source': 'initialization'})
    add('ProductionRecipeConfigured', {
        'id': ROPE_RECIPE, 'site_id': WORKSHOP, 'role': 'rope_maker',
        'input_resource': 'flax', 'input_amount': 1,
        'output_resource': 'rope', 'output_amount': 1,
        'tool_resource': 'spindle', 'duration_seconds': WORK_SECONDS, 'wage_coin': 3,
    })
    if sum(e.data['current'] for e in result if e.event_type == 'ResourceChanged'
           and e.data['resource'] == CASH) != TRADER_COPPER:
        raise ValueError('earned-trade profile must preserve opening copper')
    events[:] = result
