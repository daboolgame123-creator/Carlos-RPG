"""01W: one planted flax crop supplies a second physical rope batch."""
from dataclasses import replace

from play_village_cove_market_genesis import (
    prepare_career_cove_market_genesis, COVE_MARKET_COPPER,
)
from play_village_earned_trade_genesis import WORKSHOP, ROPE_RECIPE
from play_village_regional_trader_genesis import SQUARE
from play_village_economic_genesis import CASH

FLAX_FIELD = 'flax_field'
FLAX_FARMER = 'flax_farmer'
FLAX_ROAD = 'square-flax-field'
PLANT = 'flax-plant'
HARVEST = 'flax-harvest'
PLAYER_ROPE = 'carlos-twist-rope'
FLAX_COPPER = COVE_MARKET_COPPER + 2
GROWTH_SECONDS = 600


def prepare_career_flax_genesis(events):
    result = list(events)
    prepare_career_cove_market_genesis(result)
    template = next(e for e in result if e.event_type == 'LocationCreated')
    cause = 'trusted opt-in 01W planted flax for a second rope batch'

    def add(kind, data):
        result.append(replace(template, event_type=kind, cause=cause, data=data))

    add('LocationCreated', {'id': FLAX_FIELD, 'name': 'حقل الخزامى'})
    add('RouteCreated', {'id': FLAX_ROAD, 'a': SQUARE, 'b': FLAX_FIELD, 'seconds': 60})
    add('EntityCreated', {'id': FLAX_FARMER, 'name': 'ريم',
                          'controller': 'npc', 'location_id': FLAX_FIELD})
    add('NPCConfigured', {'npc_id': FLAX_FARMER, 'role': 'farmer',
        'needs': {'hunger': 10, 'fatigue': 0, 'safety': 0},
        'goals': {'earn': 40, 'explore': 10, 'survive': 30}})
    add('NPCRoutineConfigured', {'npc_id': FLAX_FARMER, 'home_id': SQUARE,
        'workplace_id': FLAX_FIELD, 'work_start': 0, 'work_end': 20000})
    for owner, stocks in (
        (FLAX_FIELD, {CASH: 2, 'seed': 1, 'water': 1, 'crop_seeded': 0,
                      'crop_ready': 0, 'hoe': 1, 'sickle': 1, 'flax': 0}),
        (FLAX_FARMER, {CASH: 0, 'food': 2, 'labor_units': 0,
                       'investigation_attempts': 0}),
        ('carlos', {'flax': 0}),
    ):
        for item, quantity in stocks.items():
            add('ResourceChanged', {'owner_id': owner, 'resource': item,
                'previous': None, 'current': quantity, 'source': 'initialization'})
    for ident, input_item, output, tool in (
        (PLANT, 'seed', 'crop_seeded', 'hoe'),
        (HARVEST, 'crop_ready', 'flax', 'sickle'),
    ):
        add('ProductionRecipeConfigured', {
            'id': ident, 'site_id': FLAX_FIELD, 'role': 'farmer',
            'input_resource': input_item, 'input_amount': 1,
            'output_resource': output, 'output_amount': 1,
            'tool_resource': tool, 'duration_seconds': 60, 'wage_coin': 1,
        })
    add('FarmPlotConfigured', {'site_id': FLAX_FIELD,
        'growth_seconds': GROWTH_SECONDS, 'capacity': 1})
    add('MarketStallConfigured', {'site_id': FLAX_FIELD, 'keeper_id': FLAX_FARMER})
    original, = [e for e in result if e.event_type == 'ProductionRecipeConfigured'
                 and e.data['id'] == ROPE_RECIPE]
    if original.data['site_id'] != WORKSHOP or original.data['wage_coin'] != 3:
        raise ValueError('unexpected original rope recipe')
    add('ProductionRecipeConfigured', {
        **original.data, 'id': PLAYER_ROPE, 'player_worker_id': 'carlos',
    })
    if sum(e.data['current'] for e in result if e.event_type == 'ResourceChanged'
           and e.data['resource'] == CASH) != FLAX_COPPER:
        raise ValueError('flax profile must conserve declared opening copper')
    events[:] = result
