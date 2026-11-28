"""01G-A preparation only: finite lumberyard attached to the 01F village.

The 01F acceptance gate must pass before this separate candidate is enabled.
No automatic tree growth, sale, employer subsidy or new engine rule.
"""
from dataclasses import replace

from play_village_economic_genesis import (
    CASH, OPENING_COPPER, prepare_career_economy_genesis,
)

FOREST = 'lumberyard'
FOREST_ROUTE = 'home-lumberyard'
WOOD_RECIPE = 'carlos-finite-woodcutting'
TIMBER = 1
WOOD_WAGE = 2
WOOD_SECONDS = 120


def prepare_career_woodcutter_genesis(events):
    """Extend the opt-in economy only, with one finite paid timber job."""
    result = list(events)
    prepare_career_economy_genesis(result)
    if any(e.event_type == 'LocationCreated' and e.data['id'] == FOREST
           or e.event_type == 'RouteCreated' and e.data['id'] == FOREST_ROUTE
           or e.event_type == 'ProductionRecipeConfigured' and e.data['id'] == WOOD_RECIPE
           for e in result):
        raise ValueError('unexpected existing woodcutter trial setup')

    copper = [i for i, e in enumerate(result)
              if e.event_type == 'ResourceChanged'
              and e.data['owner_id'] == 'carlos' and e.data['resource'] == CASH]
    if len(copper) != 1:
        raise ValueError('unexpected woodcutter trial player wallet')
    i = copper[0]
    template = result[i]
    if (template.data['current'] != 4 or template.data['previous'] is not None
            or template.data['source'] != 'initialization'):
        raise ValueError('woodcutter trial requires the declared 01F allocation')
    cause = 'trusted opt-in 01G-A finite lumberyard opening allocation'
    # Reassign two of the original twelve coins at genesis. No in-world grant.
    result[i] = replace(template, cause=cause,
                        data={**template.data, 'current': 2})

    def add(kind, data):
        result.append(replace(template, event_type=kind, cause=cause, data=data))

    add('LocationCreated', {'id': FOREST, 'name': 'Lumberyard'})
    add('RouteCreated', {'id': FOREST_ROUTE, 'a': 'home', 'b': FOREST, 'seconds': 60})
    for resource, amount in (('standing_timber', TIMBER), ('wood', 0),
                             ('axe', 1), (CASH, WOOD_WAGE)):
        add('ResourceChanged', {'owner_id': FOREST, 'resource': resource,
            'previous': None, 'current': amount, 'source': 'initialization'})
    add('ProductionRecipeConfigured', {
        'id': WOOD_RECIPE, 'site_id': FOREST, 'role': 'woodcutter',
        'input_resource': 'standing_timber', 'input_amount': 1,
        'output_resource': 'wood', 'output_amount': 1, 'tool_resource': 'axe',
        'duration_seconds': WOOD_SECONDS, 'wage_coin': WOOD_WAGE,
        'player_worker_id': 'carlos',
    })
    if sum(e.data['current'] for e in result
           if e.event_type == 'ResourceChanged' and e.data['resource'] == CASH) != OPENING_COPPER:
        raise ValueError('woodcutter trial must conserve opening copper')
    events[:] = result
