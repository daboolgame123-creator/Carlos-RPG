"""01I: actual player-mediated industrial supply, not seeded forge inputs."""
from dataclasses import replace

from play_village_industry_genesis import (
    prepare_career_industry_genesis, MINE, FORGE, INDUSTRY_COPPER,
)
from play_village_charcoal_genesis import KILN, BURNER
from play_village_economic_genesis import CASH

MINE_KEEPER = 'mine_keeper'


def prepare_career_industry_trade_genesis(events):
    result = list(events)
    prepare_career_industry_genesis(result)
    cause = 'trusted opt-in 01I physical industrial supply'
    for item in ('iron_ore', 'charcoal'):
        matches = [i for i, e in enumerate(result)
                   if e.event_type == 'ResourceChanged'
                   and e.data['owner_id'] == FORGE and e.data['resource'] == item]
        i, = matches
        e = result[i]
        if e.data['current'] != 1:
            raise ValueError('unexpected forge opening inputs')
        result[i] = replace(e, cause=cause, data={**e.data, 'current': 0})
    # Keep the kiln's single forest road from the proven 01G-B profile.
    # In this trial the forge is accessible via the mine, not a shortcut
    # that would send the autonomous charcoal buyer away from the forest.
    routes = [i for i, e in enumerate(result)
              if e.event_type == 'RouteCreated' and e.data['id'] == 'forge-kiln']
    i, = routes
    result.pop(i)
    template = next(e for e in result if e.event_type == 'LocationCreated')

    def add(kind, data):
        result.append(replace(template, event_type=kind, cause=cause, data=data))

    add('EntityCreated', {'id': MINE_KEEPER, 'name': 'Mine keeper',
                          'controller': 'npc', 'location_id': MINE})
    add('NPCConfigured', {'npc_id': MINE_KEEPER, 'role': 'miner',
        'needs': {'hunger': 10, 'fatigue': 0, 'safety': 0},
        'goals': {'earn': 40, 'explore': 10, 'survive': 30}})
    add('NPCRoutineConfigured', {'npc_id': MINE_KEEPER, 'home_id': 'home',
        'workplace_id': MINE, 'work_start': 0, 'work_end': 20000})
    for owner, stock in (
        (MINE_KEEPER, {'labor_units': 0, 'investigation_attempts': 0, 'food': 2, CASH: 0}),
        ('carlos', {'iron_ore': 0, 'charcoal': 0}),
    ):
        for item, quantity in stock.items():
            add('ResourceChanged', {'owner_id': owner, 'resource': item,
                'previous': None, 'current': quantity, 'source': 'initialization'})
    add('MarketStallConfigured', {'site_id': MINE, 'keeper_id': MINE_KEEPER})
    add('MarketStallConfigured', {'site_id': KILN, 'keeper_id': BURNER})
    if sum(e.data['current'] for e in result if e.event_type == 'ResourceChanged'
           and e.data['resource'] == CASH) != INDUSTRY_COPPER:
        raise ValueError('industrial copper must remain conserved')
    events[:] = result
