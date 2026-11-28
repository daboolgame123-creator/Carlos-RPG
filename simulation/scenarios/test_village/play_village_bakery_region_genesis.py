"""01Q: real harvested grain becomes bread at the second settlement."""
from dataclasses import replace

from play_village_ridge_farm_genesis import prepare_career_ridge_farm_genesis, FIELD, FARM_COPPER
from play_village_region_genesis import RIDGE_HOME
from play_village_economic_genesis import CASH

BAKERY = 'ridge_bakery'
BAKERY_ROAD = 'ridge-field-bakery'
FARMER = 'ridge_farmer'
BAKER = 'ridge_baker'
BAKER_RECIPE = 'fahad-ridge-bread'
PLAYER_BREAD_RECIPE = 'carlos-ridge-bread'
BREAD_SECONDS = 90
BAKERY_COPPER = FARM_COPPER + 1


def prepare_career_bakery_region_genesis(events):
    result = list(events)
    prepare_career_ridge_farm_genesis(result)
    cause = 'trusted opt-in 01Q real regional crop to bread'
    template = next(e for e in result if e.event_type == 'LocationCreated')

    def add(kind, data):
        result.append(replace(template, event_type=kind, cause=cause, data=data))

    add('LocationCreated', {'id': BAKERY, 'name': 'Tannur bakery'})
    add('RouteCreated', {'id': BAKERY_ROAD, 'a': FIELD, 'b': BAKERY, 'seconds': 180})
    for who, name, role, site in (
        (FARMER, 'Safiya', 'farmer', FIELD),
        (BAKER, 'Fahad', 'baker', BAKERY),
    ):
        add('EntityCreated', {'id': who, 'name': name, 'controller': 'npc', 'location_id': site})
        add('NPCConfigured', {'npc_id': who, 'role': role,
            'needs': {'hunger': 10, 'fatigue': 0, 'safety': 0},
            'goals': {'earn': 40, 'explore': 10, 'survive': 30}})
        add('NPCRoutineConfigured', {'npc_id': who, 'home_id': RIDGE_HOME,
            'workplace_id': site, 'work_start': 0, 'work_end': 20000})
        for resource, quantity in (('labor_units', 0), ('investigation_attempts', 0),
                                   ('food', 2), (CASH, 0)):
            add('ResourceChanged', {'owner_id': who, 'resource': resource,
                'previous': None, 'current': quantity, 'source': 'initialization'})
    for resource, quantity in (('grain', 0), ('food', 0), ('oven', 1), (CASH, 1)):
        add('ResourceChanged', {'owner_id': BAKERY, 'resource': resource,
            'previous': None, 'current': quantity, 'source': 'initialization'})
    # A purchase must have a declared player balance, not an inferred bag.
    existing = [e for e in result if e.event_type == 'ResourceChanged'
                and e.data['owner_id'] == 'carlos' and e.data['resource'] == 'grain']
    if not existing:
        add('ResourceChanged', {'owner_id': 'carlos', 'resource': 'grain',
            'previous': None, 'current': 0, 'source': 'initialization'})
    elif len(existing) != 1 or existing[0].data['current'] != 0:
        raise ValueError('unexpected opening player grain')
    add('MarketStallConfigured', {'site_id': FIELD, 'keeper_id': FARMER})
    add('MarketStallConfigured', {'site_id': BAKERY, 'keeper_id': BAKER})
    terms = {'site_id': BAKERY, 'role': 'baker',
             'input_resource': 'grain', 'input_amount': 1,
             'output_resource': 'food', 'output_amount': 2,
             'tool_resource': 'oven', 'duration_seconds': BREAD_SECONDS, 'wage_coin': 1}
    add('ProductionRecipeConfigured', {**terms, 'id': BAKER_RECIPE})
    # Carlos may work the same local contract or deliver owned grain.
    # No guaranteed priority over the autonomous baker.
    add('ProductionRecipeConfigured', {**terms, 'id': PLAYER_BREAD_RECIPE,
                                      'player_worker_id': 'carlos'})
    if sum(e.data['current'] for e in result if e.event_type == 'ResourceChanged'
           and e.data['resource'] == CASH) != BAKERY_COPPER:
        raise ValueError('regional bakery opening copper must be conserved')
    events[:] = result
