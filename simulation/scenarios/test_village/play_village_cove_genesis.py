"""01U: the manufactured net becomes an installed fishing tool."""
from dataclasses import replace

from play_village_net_genesis import prepare_career_net_genesis, NET_SHOP, NET_MAKER, NET_COPPER
from play_village_region_genesis import RIDGE_HOME
from play_village_economic_genesis import CASH

COVE = 'reed_cove'
FISHER = 'cove_fisher'
ROAD = 'net-cove'
ROAD_SECONDS = 600
INSTALL_RECIPE = 'yasin-install-net'
FISH_RECIPE = 'yasin-catch-fish'
INSTALL_SECONDS = 60
FISH_SECONDS = 120
COVE_COPPER = NET_COPPER + 6


def prepare_career_cove_genesis(events):
    result = list(events)
    prepare_career_net_genesis(result)
    template = next(e for e in result if e.event_type == 'LocationCreated')
    cause = 'trusted opt-in 01U manufactured net enables finite fishing'

    def add(kind, data):
        result.append(replace(template, event_type=kind, cause=cause, data=data))

    add('LocationCreated', {'id': COVE, 'name': 'Dew cove'})
    # One personally surveyable inter-village road; no remote stock knowledge.
    add('RouteCreated', {'id': ROAD, 'a': NET_SHOP, 'b': COVE, 'seconds': ROAD_SECONDS})
    add('EntityCreated', {'id': FISHER, 'name': 'Yasin',
                          'controller': 'npc', 'location_id': COVE})
    add('NPCConfigured', {'npc_id': FISHER, 'role': 'fisher',
        'needs': {'hunger': 10, 'fatigue': 0, 'safety': 0},
        'goals': {'earn': 40, 'explore': 10, 'survive': 30}})
    add('NPCRoutineConfigured', {'npc_id': FISHER, 'home_id': RIDGE_HOME,
        'workplace_id': COVE, 'work_start': 0, 'work_end': 20000})
    for owner, stocks in (
        (COVE, {CASH: 2, 'net_kit': 0, 'net': 0, 'fish_stock': 1, 'food': 0,
                'net_frame': 1}),
        (FISHER, {CASH: 4, 'net_kit': 0, 'food': 2, 'labor_units': 0,
                  'investigation_attempts': 0}),
    ):
        for item, quantity in stocks.items():
            add('ResourceChanged', {'owner_id': owner, 'resource': item,
                'previous': None, 'current': quantity, 'source': 'initialization'})
    add('MarketStallConfigured', {'site_id': NET_SHOP, 'keeper_id': NET_MAKER})
    add('MarketStallConfigured', {'site_id': COVE, 'keeper_id': FISHER})
    for ident, input_item, output, count, tool, duration in (
        (INSTALL_RECIPE, 'net_kit', 'net', 1, 'net_frame', INSTALL_SECONDS),
        (FISH_RECIPE, 'fish_stock', 'food', 2, 'net', FISH_SECONDS),
    ):
        add('ProductionRecipeConfigured', {
            'id': ident, 'site_id': COVE, 'role': 'fisher',
            'input_resource': input_item, 'input_amount': 1,
            'output_resource': output, 'output_amount': count,
            'tool_resource': tool, 'duration_seconds': duration, 'wage_coin': 1,
        })
    if sum(e.data['current'] for e in result if e.event_type == 'ResourceChanged'
           and e.data['resource'] == CASH) != COVE_COPPER:
        raise ValueError('cove profile must preserve declared opening copper')
    events[:] = result
