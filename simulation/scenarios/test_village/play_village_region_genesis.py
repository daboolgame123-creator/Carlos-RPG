"""01L: a second settlement connected by a real bounded trade road."""
from dataclasses import replace

from play_village_farm_carpentry_genesis import (
    prepare_career_farm_carpentry_genesis, CARPENTRY, TOTAL_COPPER,
)
from play_village_economic_genesis import CASH

RIDGE_WORKSHOP = 'ridge_workshop'
RIDGE_MARKET = 'ridge_market'
RIDGE_HOME = 'ridge_home'
RIDGE_ROAD = 'carpentry-ridge'
RIDGE_ROAD_SECONDS = 480
KEEPER = 'carpentry_keeper'
CARPENTER = 'ridge_carpenter'
MERCHANT = 'ridge_merchant'
RESIDENT = 'ridge_resident'
CRATE_RECIPE = 'ridge-finite-crate'
REGION_COPPER = TOTAL_COPPER + 5


def prepare_career_region_genesis(events):
    result = list(events)
    prepare_career_farm_carpentry_genesis(result)
    template = next(e for e in result if e.event_type == 'LocationCreated')
    cause = 'trusted opt-in 01L second settlement and finite regional opening stock'

    def add(kind, data):
        result.append(replace(template, event_type=kind, cause=cause, data=data))

    for site, name in (
        (RIDGE_WORKSHOP, 'Ridge village workshop'),
        (RIDGE_MARKET, 'Ridge village market'),
        (RIDGE_HOME, 'Ridge village homes'),
    ):
        add('LocationCreated', {'id': site, 'name': name})
    for road, start, end, seconds in (
        (RIDGE_ROAD, CARPENTRY, RIDGE_WORKSHOP, RIDGE_ROAD_SECONDS),
        ('ridge-workshop-market', RIDGE_WORKSHOP, RIDGE_MARKET, 30),
        ('ridge-market-homes', RIDGE_MARKET, RIDGE_HOME, 60),
    ):
        add('RouteCreated', {'id': road, 'a': start, 'b': end, 'seconds': seconds})
    for who, name, role, site, home, coins, food, hunger in (
        (KEEPER, 'Yusuf', 'carpenter', CARPENTRY, 'home', 0, 2, 10),
        (CARPENTER, 'Mazen', 'carpenter', RIDGE_WORKSHOP, RIDGE_HOME, 2, 2, 10),
        (MERCHANT, 'Maryam', 'merchant', RIDGE_MARKET, RIDGE_HOME, 0, 2, 10),
        (RESIDENT, 'Saeed', 'resident', RIDGE_MARKET, RIDGE_HOME, 2, 0, 80),
    ):
        add('EntityCreated', {'id': who, 'name': name, 'controller': 'npc', 'location_id': site})
        add('NPCConfigured', {'npc_id': who, 'role': role,
            'needs': {'hunger': hunger, 'fatigue': 0, 'safety': 0},
            'goals': {'earn': 40, 'explore': 10, 'survive': 30}})
        if who != RESIDENT:
            add('NPCRoutineConfigured', {'npc_id': who, 'home_id': home,
                'workplace_id': site, 'work_start': 0, 'work_end': 20000})
        for item, quantity in (('labor_units', 0), ('investigation_attempts', 0),
                               ('food', food), (CASH, coins)):
            add('ResourceChanged', {'owner_id': who, 'resource': item,
                'previous': None, 'current': quantity, 'source': 'initialization'})
    # No opening planks or crates. The second settlement starts with two
    # loaves, a finite household purchasing budget, and an actual worksite.
    for owner, stock in (
        (CARPENTER, {'plank': 0}),
        (RIDGE_WORKSHOP, {'plank': 0, 'crate': 0, 'hammer': 1, CASH: 1}),
        (RIDGE_MARKET, {'food': 2, CASH: 0}),
    ):
        for item, quantity in stock.items():
            add('ResourceChanged', {'owner_id': owner, 'resource': item,
                'previous': None, 'current': quantity, 'source': 'initialization'})
    add('MarketStallConfigured', {'site_id': CARPENTRY, 'keeper_id': KEEPER})
    add('MarketStallConfigured', {'site_id': RIDGE_MARKET, 'keeper_id': MERCHANT})
    add('ProductionRecipeConfigured', {
        'id': CRATE_RECIPE, 'site_id': RIDGE_WORKSHOP, 'role': 'carpenter',
        'input_resource': 'plank', 'input_amount': 1,
        'output_resource': 'crate', 'output_amount': 1,
        'tool_resource': 'hammer', 'duration_seconds': 120, 'wage_coin': 1,
    })
    if sum(e.data['current'] for e in result if e.event_type == 'ResourceChanged'
           and e.data['resource'] == CASH) != REGION_COPPER:
        raise ValueError('regional opening copper must be conserved')
    events[:] = result
