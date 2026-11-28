"""01T: a local material sale refills the real payroll and feeds a second craft."""
from dataclasses import replace

from play_village_earned_trade_genesis import prepare_career_earned_trade_genesis, WORKSHOP
from play_village_regional_trader_genesis import SQUARE, SECOND_CUSTOMER, TRADER_COPPER
from play_village_economic_genesis import CASH

NET_SHOP = 'net_workshop'
NET_ROAD = 'rope-net-workshop'
NET_MAKER = 'net_maker'
NET_RECIPE = 'salim-weave-net'
NET_COPPER = TRADER_COPPER + 4


def prepare_career_net_genesis(events):
    result = list(events)
    prepare_career_earned_trade_genesis(result)
    template = next(e for e in result if e.event_type == 'LocationCreated')
    cause = 'trusted opt-in 01T rope sale and net workshop'

    def add(kind, data):
        result.append(replace(template, event_type=kind, cause=cause, data=data))

    add('LocationCreated', {'id': NET_SHOP, 'name': 'Net workshop'})
    add('RouteCreated', {'id': NET_ROAD, 'a': NET_SHOP, 'b': WORKSHOP, 'seconds': 60})
    add('EntityCreated', {'id': NET_MAKER, 'name': 'Salim',
                          'controller': 'npc', 'location_id': NET_SHOP})
    add('NPCConfigured', {'npc_id': NET_MAKER, 'role': 'net_maker',
        'needs': {'hunger': 10, 'fatigue': 0, 'safety': 0},
        'goals': {'earn': 40, 'explore': 10, 'survive': 30}})
    add('NPCRoutineConfigured', {'npc_id': NET_MAKER, 'home_id': SQUARE,
        'workplace_id': NET_SHOP, 'work_start': 0, 'work_end': 20000})
    for owner, stocks in (
        (NET_MAKER, {CASH: 3, 'rope': 0, 'food': 2, 'labor_units': 0,
                     'investigation_attempts': 0}),
        (NET_SHOP, {CASH: 1, 'rope': 0, 'net_kit': 0, 'net_frame': 1}),
    ):
        for item, quantity in stocks.items():
            add('ResourceChanged', {'owner_id': owner, 'resource': item,
                'previous': None, 'current': quantity, 'source': 'initialization'})
    # Bashir is the actual producer, and can sell only while present and free.
    # The existing off-shift homeward policy is enabled for this profile.
    add('MarketStallConfigured', {'site_id': WORKSHOP, 'keeper_id': SECOND_CUSTOMER})
    add('ProductionRecipeConfigured', {
        'id': NET_RECIPE, 'site_id': NET_SHOP, 'role': 'net_maker',
        'input_resource': 'rope', 'input_amount': 1,
        'output_resource': 'net_kit', 'output_amount': 1,
        'tool_resource': 'net_frame', 'duration_seconds': 120, 'wage_coin': 1,
    })
    if sum(e.data['current'] for e in result if e.event_type == 'ResourceChanged'
           and e.data['resource'] == CASH) != NET_COPPER:
        raise ValueError('net workshop must preserve declared opening copper')
    events[:] = result
