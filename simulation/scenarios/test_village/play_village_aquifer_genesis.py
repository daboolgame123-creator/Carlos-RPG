"""01Y: an existing finite geological water reserve supports real paid work."""
from dataclasses import replace

from play_village_crop_cycle_genesis import prepare_career_crop_cycle_genesis
from play_village_flax_genesis import FLAX_COPPER
from play_village_economic_genesis import CASH

WELL = 'well'
PUMPER = 'well_pumper'
PUMP_RECIPE = 'finite-aquifer-to-well'
INITIAL_RESERVE = 4
INITIAL_SURFACE = 2
PUMP_PAYROLL = 2
PUMP_SECONDS = 1800
AQUIFER_COPPER = FLAX_COPPER + PUMP_PAYROLL


def prepare_career_aquifer_genesis(events):
    result = list(events)
    prepare_career_crop_cycle_genesis(result)
    template = next(e for e in result if e.event_type == 'LocationCreated')
    cause = 'trusted opt-in 01Y finite geological reserve and funded well work'

    def add(kind, data):
        result.append(replace(template, event_type=kind, cause=cause, data=data))

    add('EntityCreated', {'id': PUMPER, 'name': 'Amer', 'controller': 'npc',
                          'location_id': WELL})
    add('NPCConfigured', {'npc_id': PUMPER, 'role': 'well_pumper',
        'needs': {'hunger': 10, 'fatigue': 0, 'safety': 0},
        'goals': {'earn': 40, 'explore': 10, 'survive': 30}})
    add('NPCRoutineConfigured', {'npc_id': PUMPER, 'home_id': 'home',
        'workplace_id': WELL, 'work_start': 0, 'work_end': 36000})
    for owner, stock in (
        (PUMPER, {CASH: 0, 'food': 2, 'labor_units': 0, 'investigation_attempts': 0}),
        (WELL, {CASH: PUMP_PAYROLL, 'groundwater_reserve': INITIAL_RESERVE, 'hand_pump': 1}),
    ):
        for item, quantity in stock.items():
            if any(e.event_type == 'ResourceChanged' and e.data['owner_id'] == owner
                   and e.data['resource'] == item for e in result):
                raise ValueError('unexpected existing aquifer balance')
            add('ResourceChanged', {'owner_id': owner, 'resource': item,
                'previous': None, 'current': quantity, 'source': 'initialization'})
    add('WaterSourceConfigured', {'site_id': WELL, 'capacity': INITIAL_SURFACE})
    add('ProductionRecipeConfigured', {
        'id': PUMP_RECIPE, 'site_id': WELL, 'role': 'well_pumper',
        'input_resource': 'groundwater_reserve', 'input_amount': 1,
        'output_resource': 'water', 'output_amount': 1,
        'tool_resource': 'hand_pump', 'duration_seconds': PUMP_SECONDS, 'wage_coin': 1,
    })
    if sum(e.data['current'] for e in result if e.event_type == 'ResourceChanged'
           and e.data['resource'] == CASH) != AQUIFER_COPPER:
        raise ValueError('aquifer profile opening copper mismatch')
    events[:] = result
