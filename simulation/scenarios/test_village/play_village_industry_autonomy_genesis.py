"""01J: one independent smith purchases real player-produced industrial inputs."""
from dataclasses import replace

from play_village_industry_trade_genesis import prepare_career_industry_trade_genesis
from play_village_industry_genesis import MINE, FORGE, FORGE_RECIPE, INDUSTRY_COPPER
from play_village_charcoal_genesis import KILN
from play_village_economic_genesis import CASH

SMITH = 'forge_worker'
SMITH_RECIPE = 'npc-finite-iron-fitting'
AUTONOMY_COPPER = INDUSTRY_COPPER + 2


def prepare_career_industry_autonomy_genesis(events):
    result = list(events)
    prepare_career_industry_trade_genesis(result)
    cause = 'trusted opt-in 01J autonomous industrial procurement'
    # Separate trial geography: a distant forge with two real suppliers.
    # Kiln still chooses the shorter 240-second forest road first.
    i, = [i for i, e in enumerate(result)
          if e.event_type == 'RouteCreated' and e.data['id'] == 'mine-forge']
    road = result[i]
    result[i] = replace(road, cause=cause, data={**road.data, 'seconds': 480})
    template = next(e for e in result if e.event_type == 'LocationCreated')

    def add(kind, data):
        result.append(replace(template, event_type=kind, cause=cause, data=data))

    add('RouteCreated', {'id': 'forge-kiln', 'a': FORGE, 'b': KILN, 'seconds': 600})
    add('EntityCreated', {'id': SMITH, 'name': 'Forge worker',
                          'controller': 'npc', 'location_id': FORGE})
    add('NPCConfigured', {'npc_id': SMITH, 'role': 'blacksmith',
        'needs': {'hunger': 10, 'fatigue': 0, 'safety': 0},
        'goals': {'earn': 40, 'explore': 10, 'survive': 30}})
    add('NPCRoutineConfigured', {'npc_id': SMITH, 'home_id': 'home',
        'workplace_id': FORGE, 'work_start': 0, 'work_end': 20000})
    # Explicit finite personal buying budget. The forge's existing two
    # copper pay either worker, never both without more real income.
    for item, qty in (('labor_units', 0), ('investigation_attempts', 0),
                      ('food', 2), (CASH, 2), ('iron_ore', 0), ('charcoal', 0)):
        add('ResourceChanged', {'owner_id': SMITH, 'resource': item,
            'previous': None, 'current': qty, 'source': 'initialization'})
    recipe, = [e for e in result if e.event_type == 'ProductionRecipeConfigured'
               and e.data['id'] == FORGE_RECIPE]
    terms = dict(recipe.data)
    del terms['player_worker_id']
    add('ProductionRecipeConfigured', {**terms, 'id': SMITH_RECIPE})
    if sum(e.data['current'] for e in result if e.event_type == 'ResourceChanged'
           and e.data['resource'] == CASH) != AUTONOMY_COPPER:
        raise ValueError('autonomous industry must conserve declared opening copper')
    events[:] = result
