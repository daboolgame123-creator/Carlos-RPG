"""PIXEL-WORLD-01: explicit finite opening content for the playable village.

Only the trusted, disposable world's first bootstrap calls this function.
Production, wages, custody, trade, travel and repair use existing reducers.
The display clock starts at 06:00; elapsed engine time remains zero here.
"""
from carlos_sim import DomainEvent


MINE = 'iron_mine'
FORGE = 'smithy'
KILN = 'charcoal_kiln'
FOREST = 'lumberyard'
SMITH = 'smith_hassan'
MINERS = ('miner_yusuf', 'miner_sami')
BURNER = 'burner_rashid'
WOODCUTTER = 'woodcutter_faris'
MINE_CONTRACT = 'carlos-world01-mining'
FORGE_CONTRACT = 'carlos-world01-forging'
WOOD_CONTRACT = 'carlos-world01-woodcutting'
REPAIR_SERVICE = 'world01-hassan-repair'

NAMES = {MINERS[0]: 'يوسف', MINERS[1]: 'سامي', SMITH: 'حسن',
         BURNER: 'راشد', WOODCUTTER: 'فارس'}
PLACE_NAMES = {MINE: 'منجم الحديد', FORGE: 'الحدادة',
               KILN: 'فرن الفحم', FOREST: 'ساحة الحطابين'}


def configure_world_content(events):
    """Declare bounded material origins and funded work before first append.

    New opening copper is 24: mine6, forge4, kiln4, forest4, smith4,
    burner2. Together with the existing twelve coins this world owns36.
    Ore/fuel/fittings start at zero in every workshop. Twelve ore-reserve
    units and twelve standing trees are the only new extraction sources.
    The smith's separate two fittings and two wood units are an explicitly
    declared finite opening repair reserve, never workshop output or a refill.
    """
    if (not events or any(e.time != 0 or e.actor_id is not None for e in events)
            or any(e.event_type == 'LocationCreated' and e.data['id'] in PLACE_NAMES
                   for e in events)):
        raise ValueError('world content requires an unextended trusted time-zero bootstrap')
    players = [e for e in events if e.event_type == 'EntityCreated'
               and e.data['id'] == 'carlos' and e.data['controller'] == 'player']
    if len(players) != 1:
        raise ValueError('world content requires the existing Carlos player')

    def event(kind, data):
        return DomainEvent(kind, None, 'PIXEL-WORLD-01 declared finite opening content', 0, data)

    additions = [event('LocationCreated', {'id': site, 'name': name})
                 for site, name in PLACE_NAMES.items()]
    additions += [event('RouteCreated', {'id': ident, 'a': a, 'b': b, 'seconds': seconds})
                  for ident, a, b, seconds in (
                      ('market-mine', 'market', MINE, 90),
                      ('mine-smithy', MINE, FORGE, 120),
                      ('smithy-kiln', FORGE, KILN, 40),
                      ('kiln-lumberyard', KILN, FOREST, 35),
                  )]
    people = [(MINERS[0], 'miner', MINE), (MINERS[1], 'miner', MINE),
              (SMITH, 'blacksmith', FORGE), (BURNER, 'charcoal_burner', KILN),
              (WOODCUTTER, 'woodcutter', FOREST)]
    for who, role, site in people:
        additions += [
            event('EntityCreated', {'id': who, 'name': NAMES[who],
                                   'location_id': site, 'controller': 'npc'}),
            event('NPCConfigured', {'npc_id': who, 'role': role,
                                   'needs': {'hunger': 10, 'fatigue': 0, 'safety': 0},
                                   'goals': {'earn': 10, 'explore': 10, 'survive': 30}}),
            event('NPCRoutineConfigured', {'npc_id': who, 'home_id': 'home',
                                          'workplace_id': site,
                                          'work_start': 0, 'work_end': 12 * 3600}),
        ]

    stocks = {
        MINE: {'iron_ore_reserve': 12, 'iron_ore': 0, 'pickaxe': 3, 'coin_copper': 6},
        FOREST: {'standing_timber': 12, 'wood': 0, 'axe': 2, 'coin_copper': 4},
        KILN: {'wood': 0, 'charcoal': 0, 'kiln_tool': 2, 'coin_copper': 4},
        FORGE: {'iron_ore': 0, 'charcoal': 0, 'iron_fitting': 0, 'anvil': 2, 'coin_copper': 4},
        SMITH: {'coin_copper': 4, 'food': 2, 'iron_ore': 0, 'charcoal': 0,
                'iron_fitting': 2, 'wood': 2, 'anvil': 1},
        BURNER: {'coin_copper': 2, 'food': 2, 'wood': 0},
        MINERS[0]: {'coin_copper': 0, 'food': 2},
        MINERS[1]: {'coin_copper': 0, 'food': 2},
        WOODCUTTER: {'coin_copper': 0, 'food': 2},
        'carlos': {'iron_ore': 0, 'charcoal': 0, 'iron_fitting': 0, 'wood': 0},
    }
    for who, _, _ in people:
        stocks[who].update(labor_units=0, investigation_attempts=0)
    for owner, values in stocks.items():
        for resource, amount in values.items():
            if any(e.event_type == 'ResourceChanged' and e.data['owner_id'] == owner
                   and e.data['resource'] == resource for e in events):
                raise ValueError('world content would reinitialize an existing resource')
            additions.append(event('ResourceChanged', {'owner_id': owner, 'resource': resource,
                                                       'previous': None, 'current': amount,
                                                       'source': 'initialization'}))
    for site, keeper in ((MINE, MINERS[0]), (FORGE, SMITH),
                         (KILN, BURNER), (FOREST, WOODCUTTER)):
        additions.append(event('MarketStallConfigured', {'site_id': site, 'keeper_id': keeper}))

    recipes = [
        dict(id='world01-finite-mining', site_id=MINE, role='miner',
             input_resource='iron_ore_reserve', input_amount=1,
             output_resource='iron_ore', output_amount=1, tool_resource='pickaxe',
             duration_seconds=120, wage_coin=1),
        dict(id='world01-finite-timber', site_id=FOREST, role='woodcutter',
             input_resource='standing_timber', input_amount=1,
             output_resource='wood', output_amount=1, tool_resource='axe',
             duration_seconds=120, wage_coin=1),
        dict(id='world01-finite-charcoal', site_id=KILN, role='charcoal_burner',
             input_resource='wood', input_amount=1,
             output_resource='charcoal', output_amount=1, tool_resource='kiln_tool',
             duration_seconds=120, wage_coin=1),
        dict(id='world01-iron-fitting', site_id=FORGE, role='blacksmith',
             inputs=[{'resource': 'iron_ore', 'amount': 1}, {'resource': 'charcoal', 'amount': 1}],
             output_resource='iron_fitting', output_amount=1, tool_resource='anvil',
             duration_seconds=90, wage_coin=1),
    ]
    for recipe in recipes:
        additions.append(event('ProductionRecipeConfigured', recipe))
    for recipe, ident in ((recipes[0], MINE_CONTRACT), (recipes[1], WOOD_CONTRACT),
                          (recipes[3], FORGE_CONTRACT)):
        additions.append(event('ProductionRecipeConfigured', {
            **recipe, 'id': ident, 'player_worker_id': 'carlos'}))
    additions.append(event('EquipmentRepairServiceConfigured', {
        'id': REPAIR_SERVICE, 'smith_id': SMITH, 'site_id': FORGE, 'unit_price': 1}))
    events.extend(additions)
