"""01W: a finite flax harvest is bought and processed using real sale proceeds."""
from dataclasses import replace

from play_village_cove_payroll_genesis import prepare_career_cove_payroll_genesis, PAYROLL_COPPER
from play_village_earned_trade_genesis import WORKSHOP
from play_village_regional_trader_genesis import SQUARE
from play_village_economic_genesis import CASH

FARM = 'flax_farm'
GROWER = 'flax_grower'
WORKER = 'rope_worker'
ROAD = 'flax-rope-workshop'
ROAD_SECONDS = 180
HARVEST_RECIPE = 'murad-harvest-flax'
HARVEST_SECONDS = 120
FLAX_COPPER = PAYROLL_COPPER + 2


def prepare_career_flax_genesis(events):
    result = list(events)
    prepare_career_cove_payroll_genesis(result)
    template = next(e for e in result if e.event_type == 'LocationCreated')
    cause = 'trusted opt-in 01W finite flax harvest and repeat rope payroll'

    def add(kind, data):
        result.append(replace(template, event_type=kind, cause=cause, data=data))

    add('LocationCreated', {'id': FARM, 'name': 'Flax farm'})
    add('RouteCreated', {'id': ROAD, 'a': FARM, 'b': WORKSHOP, 'seconds': ROAD_SECONDS})
    for who, name, role, home, work in (
        (GROWER, 'Murad', 'flax_grower', SQUARE, FARM),
        (WORKER, 'Rasha', 'rope_maker', FARM, WORKSHOP),
    ):
        add('EntityCreated', {'id': who, 'name': name, 'controller': 'npc',
                              'location_id': FARM})
        add('NPCConfigured', {'npc_id': who, 'role': role,
            'needs': {'hunger': 10, 'fatigue': 0, 'safety': 0},
            'goals': {'earn': 40, 'explore': 10, 'survive': 30}})
        add('NPCRoutineConfigured', {'npc_id': who, 'home_id': home,
            'workplace_id': work, 'work_start': 0, 'work_end': 20000})
        stocks = {'food': 2, 'labor_units': 0, 'investigation_attempts': 0,
                  CASH: int(who == WORKER)}
        if who == WORKER:
            stocks['flax'] = 0
        for item, quantity in stocks.items():
            add('ResourceChanged', {'owner_id': who, 'resource': item,
                'previous': None, 'current': quantity, 'source': 'initialization'})
    # An already standing, finite plant is declared at world creation.
    # No ready flax or rope is granted during the run.
    for item, quantity in ((CASH, 1), ('standing_flax', 1), ('flax', 0), ('sickle', 1)):
        add('ResourceChanged', {'owner_id': FARM, 'resource': item,
            'previous': None, 'current': quantity, 'source': 'initialization'})
    add('MarketStallConfigured', {'site_id': FARM, 'keeper_id': GROWER})
    add('ProductionRecipeConfigured', {
        'id': HARVEST_RECIPE, 'site_id': FARM, 'role': 'flax_grower',
        'input_resource': 'standing_flax', 'input_amount': 1,
        'output_resource': 'flax', 'output_amount': 1,
        'tool_resource': 'sickle', 'duration_seconds': HARVEST_SECONDS, 'wage_coin': 1,
    })
    if sum(e.data['current'] for e in result if e.event_type == 'ResourceChanged'
           and e.data['resource'] == CASH) != FLAX_COPPER:
        raise ValueError('flax profile must preserve declared opening copper')
    events[:] = result
