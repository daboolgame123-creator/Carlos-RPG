"""01K: independent bounded farming and carpentry player contracts."""
from dataclasses import replace

from play_village_industry_autonomy_genesis import (
    prepare_career_industry_autonomy_genesis, AUTONOMY_COPPER,
)
from play_village_economic_genesis import CASH

FIELD = 'east_field'
CARPENTRY = 'carpentry'
PLANT_RECIPE = 'carlos-east-plant'
HARVEST_RECIPE = 'carlos-east-harvest'
CARPENTRY_RECIPE = 'carlos-cut-planks'
GROWTH_SECONDS = 1800
TOTAL_COPPER = AUTONOMY_COPPER + 6


def prepare_career_farm_carpentry_genesis(events):
    result = list(events)
    prepare_career_industry_autonomy_genesis(result)
    cause = 'trusted opt-in 01K farm and carpentry opening allocations'
    template = next(e for e in result if e.event_type == 'LocationCreated')

    def add(kind, data):
        result.append(replace(template, event_type=kind, cause=cause, data=data))

    for site, name, road in (
        (FIELD, 'East field', 'home-east-field'),
        (CARPENTRY, 'Carpentry workshop', 'home-carpentry'),
    ):
        add('LocationCreated', {'id': site, 'name': name})
        add('RouteCreated', {'id': road, 'a': 'home', 'b': site, 'seconds': 120})
    for owner, stocks in (
        (FIELD, {'seed': 1, 'water': 1, 'crop_seeded': 0, 'crop_ready': 0,
                 'grain': 0, 'hoe': 1, 'sickle': 1, CASH: 4}),
        (CARPENTRY, {'wood': 1, 'plank': 0, 'saw': 1, CASH: 2}),
    ):
        for item, qty in stocks.items():
            add('ResourceChanged', {'owner_id': owner, 'resource': item,
                'previous': None, 'current': qty, 'source': 'initialization'})
    for rid, site, role, material, product, qty, tool, duration in (
        (PLANT_RECIPE, FIELD, 'farmer', 'seed', 'crop_seeded', 1, 'hoe', 60),
        (HARVEST_RECIPE, FIELD, 'farmer', 'crop_ready', 'grain', 3, 'sickle', 60),
        (CARPENTRY_RECIPE, CARPENTRY, 'carpenter', 'wood', 'plank', 2, 'saw', 120),
    ):
        add('ProductionRecipeConfigured', {
            'id': rid, 'site_id': site, 'role': role,
            'input_resource': material, 'input_amount': 1,
            'output_resource': product, 'output_amount': qty,
            'tool_resource': tool, 'duration_seconds': duration,
            'wage_coin': 2, 'player_worker_id': 'carlos',
        })
    add('FarmPlotConfigured', {'site_id': FIELD,
                               'growth_seconds': GROWTH_SECONDS, 'capacity': 1})
    if sum(e.data['current'] for e in result if e.event_type == 'ResourceChanged'
           and e.data['resource'] == CASH) != TOTAL_COPPER:
        raise ValueError('farm and carpentry opening copper must be conserved')
    events[:] = result
