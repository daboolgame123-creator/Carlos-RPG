"""01H: finite mining and smithing player contracts in the expanded village.

A separate experimental genesis, with declared opening industrial inventory.
It does not claim that mine ore and NPC charcoal have reached the forge.
"""
from dataclasses import replace

from play_village_charcoal_genesis import prepare_career_charcoal_genesis, KILN
from play_village_economic_genesis import CASH, OPENING_COPPER

MINE = 'mine'
FORGE = 'forge'
MINE_RECIPE = 'carlos-mine-iron'
FORGE_RECIPE = 'carlos-forge-fitting'
INDUSTRY_COPPER = OPENING_COPPER + 4
MINE_SECONDS = 120
FORGE_SECONDS = 90


def prepare_career_industry_genesis(events):
    result = list(events)
    prepare_career_charcoal_genesis(result)
    if any(e.event_type == 'LocationCreated' and e.data['id'] in (MINE, FORGE)
           or e.event_type == 'ProductionRecipeConfigured'
           and e.data['id'] in (MINE_RECIPE, FORGE_RECIPE)
           for e in result):
        raise ValueError('unexpected existing industrial trial setup')
    template = next(e for e in result if e.event_type == 'LocationCreated')
    cause = 'trusted opt-in 01H finite industrial opening stock'

    def add(kind, data):
        result.append(replace(template, event_type=kind, data=data, cause=cause))

    for site, name in ((MINE, 'Iron mine'), (FORGE, 'Forge')):
        add('LocationCreated', {'id': site, 'name': name})
    for road, a, b, seconds in (
        ('home-mine', 'home', MINE, 60),
        ('mine-forge', MINE, FORGE, 30),
        ('forge-kiln', FORGE, KILN, 40),
    ):
        add('RouteCreated', {'id': road, 'a': a, 'b': b, 'seconds': seconds})
    # Two extra employers, each with a finite opening payroll of two coins.
    # The forge already owns one ore and one charcoal at t=0. They are
    # independent opening stock; future work will connect physical suppliers.
    for owner, stocks in (
        (MINE, {'iron_ore_reserve': 1, 'iron_ore': 0, 'pickaxe': 1, CASH: 2}),
        (FORGE, {'iron_ore': 1, 'charcoal': 1, 'iron_fitting': 0, 'anvil': 1, CASH: 2}),
    ):
        for resource, quantity in stocks.items():
            add('ResourceChanged', {'owner_id': owner, 'resource': resource,
                'previous': None, 'current': quantity, 'source': 'initialization'})
    add('ProductionRecipeConfigured', {
        'id': MINE_RECIPE, 'site_id': MINE, 'role': 'miner',
        'input_resource': 'iron_ore_reserve', 'input_amount': 1,
        'output_resource': 'iron_ore', 'output_amount': 1,
        'tool_resource': 'pickaxe', 'duration_seconds': MINE_SECONDS,
        'wage_coin': 2, 'player_worker_id': 'carlos',
    })
    add('ProductionRecipeConfigured', {
        'id': FORGE_RECIPE, 'site_id': FORGE, 'role': 'blacksmith',
        'inputs': [{'resource': 'iron_ore', 'amount': 1},
                   {'resource': 'charcoal', 'amount': 1}],
        'output_resource': 'iron_fitting', 'output_amount': 1,
        'tool_resource': 'anvil', 'duration_seconds': FORGE_SECONDS,
        'wage_coin': 2, 'player_worker_id': 'carlos',
    })
    if sum(e.data['current'] for e in result if e.event_type == 'ResourceChanged'
           and e.data['resource'] == CASH) != INDUSTRY_COPPER:
        raise ValueError('industrial opening copper must be conserved')
    events[:] = result
