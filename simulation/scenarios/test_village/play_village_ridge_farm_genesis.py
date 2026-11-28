"""01P-B: the regional manufactured kit becomes a working agricultural tool."""
from dataclasses import replace

from play_village_tools_genesis import prepare_career_tools_genesis, TOOLS, KEEPER, TOOL_RECIPE, TOOLS_COPPER
from play_village_economic_genesis import CASH

FIELD = 'ridge_field'
FIELD_ROAD = 'ridge-tools-field'
KIT = 'hoe_kit'
INSTALL = 'carlos-ridge-install-hoe'
PLANT = 'carlos-ridge-plant'
HARVEST = 'carlos-ridge-harvest'
GROWTH_SECONDS = 600
FARM_COPPER = TOOLS_COPPER + 3


def prepare_career_ridge_farm_genesis(events):
    result = list(events)
    prepare_career_tools_genesis(result)
    cause = 'trusted opt-in 01P-B regional manufactured tool and crop chain'
    template = next(e for e in result if e.event_type == 'LocationCreated')

    def add(kind, data):
        result.append(replace(template, event_type=kind, cause=cause, data=data))

    i, = [i for i, e in enumerate(result)
          if e.event_type == 'ProductionRecipeConfigured' and e.data['id'] == TOOL_RECIPE]
    recipe = result[i]
    if recipe.data['output_resource'] != 'hoe':
        raise ValueError('unexpected previous tool recipe output')
    result[i] = replace(recipe, cause=cause, data={**recipe.data, 'output_resource': KIT})
    i, = [i for i, e in enumerate(result) if e.event_type == 'ResourceChanged'
          and e.data['owner_id'] == TOOLS and e.data['resource'] == 'hoe']
    stock = result[i]
    if stock.data['current'] != 0:
        raise ValueError('no opening manufactured tools allowed')
    result[i] = replace(stock, cause=cause, data={**stock.data, 'resource': KIT})
    add('MarketStallConfigured', {'site_id': TOOLS, 'keeper_id': KEEPER})
    add('LocationCreated', {'id': FIELD, 'name': 'Ridge field'})
    add('RouteCreated', {'id': FIELD_ROAD, 'a': TOOLS, 'b': FIELD, 'seconds': 120})
    for owner, stocks in (
        ('carlos', {KIT: 0}),
        (FIELD, {KIT: 0, 'hoe': 0, 'workbench': 1, 'seed': 1,
                 'water': 1, 'crop_seeded': 0, 'crop_ready': 0,
                 'grain': 0, 'sickle': 1, CASH: 3}),
    ):
        for resource, quantity in stocks.items():
            add('ResourceChanged', {'owner_id': owner, 'resource': resource,
                'previous': None, 'current': quantity, 'source': 'initialization'})
    for ident, item, output, tool, quantity in (
        (INSTALL, KIT, 'hoe', 'workbench', 1),
        (PLANT, 'seed', 'crop_seeded', 'hoe', 1),
        (HARVEST, 'crop_ready', 'grain', 'sickle', 3),
    ):
        add('ProductionRecipeConfigured', {
            'id': ident, 'site_id': FIELD, 'role': 'farmer',
            'input_resource': item, 'input_amount': 1,
            'output_resource': output, 'output_amount': quantity, 'tool_resource': tool,
            'duration_seconds': 60, 'wage_coin': 1, 'player_worker_id': 'carlos',
        })
    add('FarmPlotConfigured', {'site_id': FIELD, 'growth_seconds': GROWTH_SECONDS, 'capacity': 1})
    if sum(e.data['current'] for e in result if e.event_type == 'ResourceChanged'
           and e.data['resource'] == CASH) != FARM_COPPER:
        raise ValueError('regional farm opening copper must be conserved')
    events[:] = result
