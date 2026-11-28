"""01N: a finite fishery at Ridge village, with independent and player jobs."""
from dataclasses import replace

from play_village_region_genesis import prepare_career_region_genesis, RIDGE_MARKET, RIDGE_HOME, REGION_COPPER
from play_village_economic_genesis import CASH

RIVER = 'ridge_river'
ROAD = 'ridge-market-river'
FISHER = 'river_fisher'
PLAYER_RECIPE = 'carlos-river-fishing'
NPC_RECIPE = 'rami-river-fishing'
SECONDS = 120
RIVER_COPPER = REGION_COPPER + 3


def prepare_career_river_genesis(events):
    result = list(events)
    prepare_career_region_genesis(result)
    template = next(e for e in result if e.event_type == 'LocationCreated')
    cause = 'trusted opt-in 01N finite river fishing stock and payroll'

    def add(kind, data):
        result.append(replace(template, event_type=kind, cause=cause, data=data))

    add('LocationCreated', {'id': RIVER, 'name': 'River bank'})
    add('RouteCreated', {'id': ROAD, 'a': RIDGE_MARKET, 'b': RIVER, 'seconds': 180})
    add('EntityCreated', {'id': FISHER, 'name': 'Rami',
                          'controller': 'npc', 'location_id': RIVER})
    add('NPCConfigured', {'npc_id': FISHER, 'role': 'fisher',
        'needs': {'hunger': 10, 'fatigue': 0, 'safety': 0},
        'goals': {'earn': 40, 'explore': 10, 'survive': 30}})
    add('NPCRoutineConfigured', {'npc_id': FISHER, 'home_id': RIDGE_HOME,
        'workplace_id': RIVER, 'work_start': 0, 'work_end': 20000})
    # Two finite catch units are present at bootstrap. Each produces two
    # portions of ordinary food; fish is not a distinct commodity yet.
    # One coin for Rami's job, two for Carlos's named contract.
    for owner, stock in (
        (RIVER, {'fish_stock': 2, 'food': 0, 'net': 2, CASH: 3}),
        (FISHER, {'food': 2, 'labor_units': 0, 'investigation_attempts': 0, CASH: 0}),
    ):
        for resource, quantity in stock.items():
            add('ResourceChanged', {'owner_id': owner, 'resource': resource,
                'previous': None, 'current': quantity, 'source': 'initialization'})
    terms = {'site_id': RIVER, 'role': 'fisher', 'input_resource': 'fish_stock',
             'input_amount': 1, 'output_resource': 'food', 'output_amount': 2,
             'tool_resource': 'net', 'duration_seconds': SECONDS}
    add('ProductionRecipeConfigured', {**terms, 'id': NPC_RECIPE, 'wage_coin': 1})
    add('ProductionRecipeConfigured', {**terms, 'id': PLAYER_RECIPE,
                                      'wage_coin': 2, 'player_worker_id': 'carlos'})
    add('MarketStallConfigured', {'site_id': RIVER, 'keeper_id': FISHER})
    if sum(e.data['current'] for e in result if e.event_type == 'ResourceChanged'
           and e.data['resource'] == CASH) != RIVER_COPPER:
        raise ValueError('fishery must conserve declared opening copper')
    events[:] = result
