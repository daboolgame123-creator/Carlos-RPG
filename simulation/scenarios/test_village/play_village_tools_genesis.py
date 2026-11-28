"""01O: a regional tools workshop using genuinely manufactured components."""
from dataclasses import replace

from play_village_river_genesis import prepare_career_river_genesis, RIVER_COPPER
from play_village_region_genesis import RIDGE_HOME, RIDGE_ROAD
from play_village_industry_genesis import FORGE
from play_village_industry_autonomy_genesis import SMITH
from play_village_economic_genesis import CASH

TOOLS = 'ridge_tools'
KEEPER = 'tool_keeper'
TOOL_RECIPE = 'carlos-assemble-hoe'
TOOL_SECONDS = 120
REGIONAL_SECONDS = 900
TOOLS_COPPER = RIVER_COPPER + 2


def prepare_career_tools_genesis(events):
    result = list(events)
    prepare_career_river_genesis(result)
    template = next(e for e in result if e.event_type == 'LocationCreated')
    cause = 'trusted opt-in 01O regional tools supply'
    # The longer regional road allows both the initial mining and timber
    # work and the first plank production before the distant buyer arrives.
    i, = [i for i, e in enumerate(result)
          if e.event_type == 'RouteCreated' and e.data['id'] == RIDGE_ROAD]
    road = result[i]
    result[i] = replace(road, cause=cause, data={**road.data, 'seconds': REGIONAL_SECONDS})

    def add(kind, data):
        result.append(replace(template, event_type=kind, cause=cause, data=data))

    add('LocationCreated', {'id': TOOLS, 'name': 'Ridge tool workshop'})
    add('RouteCreated', {'id': 'ridge-homes-tools', 'a': RIDGE_HOME, 'b': TOOLS, 'seconds': 90})
    add('EntityCreated', {'id': KEEPER, 'name': 'Nader',
                          'controller': 'npc', 'location_id': TOOLS})
    add('NPCConfigured', {'npc_id': KEEPER, 'role': 'toolmaker',
        'needs': {'hunger': 10, 'fatigue': 0, 'safety': 0},
        'goals': {'earn': 40, 'explore': 10, 'survive': 30}})
    add('NPCRoutineConfigured', {'npc_id': KEEPER, 'home_id': RIDGE_HOME,
        'workplace_id': TOOLS, 'work_start': 0, 'work_end': 20000})
    # Nader is the workshop steward; the first tool contract is for Carlos.
    # No opening manufactured inputs or finished hoes at this worksite.
    for owner, stock in (
        (KEEPER, {'labor_units': 0, 'investigation_attempts': 0, 'food': 2, CASH: 0}),
        (TOOLS, {'plank': 0, 'iron_fitting': 0, 'hoe': 0, 'workbench': 1, CASH: 2}),
        ('carlos', {'plank': 0, 'iron_fitting': 0}),
    ):
        for item, quantity in stock.items():
            add('ResourceChanged', {'owner_id': owner, 'resource': item,
                'previous': None, 'current': quantity, 'source': 'initialization'})
    # Existing finished-goods selector already supports iron fittings.
    add('MarketStallConfigured', {'site_id': FORGE, 'keeper_id': SMITH})
    add('ProductionRecipeConfigured', {
        'id': TOOL_RECIPE, 'site_id': TOOLS, 'role': 'toolmaker',
        'inputs': [{'resource': 'plank', 'amount': 1}, {'resource': 'iron_fitting', 'amount': 1}],
        'output_resource': 'hoe', 'output_amount': 1, 'tool_resource': 'workbench',
        'duration_seconds': TOOL_SECONDS, 'wage_coin': 2, 'player_worker_id': 'carlos',
    })
    if sum(e.data['current'] for e in result if e.event_type == 'ResourceChanged'
           and e.data['resource'] == CASH) != TOOLS_COPPER:
        raise ValueError('tools opening copper must be conserved')
    events[:] = result
