"""01R: a self-funded itinerant food trader with a real regional road."""
from dataclasses import replace

from carlos_sim.food_peddler import REGIONAL_ROUTE
from play_village_bakery_region_genesis import prepare_career_bakery_region_genesis, BAKERY_COPPER
from play_village_economic_genesis import CASH

TRADER = REGIONAL_ROUTE.trader
SQUARE = REGIONAL_ROUTE.destination
RIVER = REGIONAL_ROUTE.source
CUSTOMER = 'square_resident'
SECOND_CUSTOMER = 'square_resident_bashir'
ROAD = 'river-trade-square'
ROAD_SECONDS = 900
TRADER_COPPER = BAKERY_COPPER + 8


def prepare_career_regional_trader_genesis(events):
    result = list(events)
    prepare_career_bakery_region_genesis(result)
    template = next(e for e in result if e.event_type == 'LocationCreated')
    cause = 'trusted opt-in 01R self-funded regional market trade'

    def add(kind, data):
        result.append(replace(template, event_type=kind, cause=cause, data=data))

    add('LocationCreated', {'id': SQUARE, 'name': 'Scale square'})
    add('RouteCreated', {'id': 'home-trade-square', 'a': 'home', 'b': SQUARE, 'seconds': 60})
    add('RouteCreated', {'id': ROAD, 'a': SQUARE, 'b': RIVER, 'seconds': ROAD_SECONDS})
    for who, name, role, wallet, hunger in (
        (TRADER, 'Louay', 'food_peddler', 2, 10),
        (CUSTOMER, 'Hala', 'resident', 3, 80),
        (SECOND_CUSTOMER, 'Bashir', 'resident', 3, 80),
    ):
        add('EntityCreated', {'id': who, 'name': name, 'controller': 'npc', 'location_id': SQUARE})
        add('NPCConfigured', {'npc_id': who, 'role': role,
            'needs': {'hunger': hunger, 'fatigue': 0, 'safety': 0},
            'goals': {'earn': 40, 'explore': 10, 'survive': 30}})
        # Louay has a supplier destination; both residents have work-free routines.
        add('NPCRoutineConfigured', {'npc_id': who, 'home_id': SQUARE,
            'workplace_id': RIVER if who == TRADER else None,
            'work_start': 0, 'work_end': 20000 if who == TRADER else 0})
        for resource, quantity in (('labor_units', 0), ('investigation_attempts', 0),
                                   ('food', 0), (CASH, wallet)):
            add('ResourceChanged', {'owner_id': who, 'resource': resource,
                'previous': None, 'current': quantity, 'source': 'initialization'})
    if sum(e.data['current'] for e in result if e.event_type == 'ResourceChanged'
           and e.data['resource'] == CASH) != TRADER_COPPER:
        raise ValueError('regional trader opening copper must be conserved')
    events[:] = result
