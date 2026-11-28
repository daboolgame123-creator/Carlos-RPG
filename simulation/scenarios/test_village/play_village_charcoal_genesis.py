"""01G-B: candidate finite player timber -> independent charcoal industry.

Build on 01G-A's exact opening resources. Add only a finite kiln and two
autonomous workers at genesis. Never grant runtime stock, money or knowledge.
"""
from dataclasses import replace

from play_village_economic_genesis import CASH, OPENING_COPPER
from play_village_woodcutter_genesis import (
    FOREST, prepare_career_woodcutter_genesis,
)

KILN = 'charcoal_kiln'
KILN_ROUTE = 'forest-kiln'
KEEPER = 'forest_keeper'
BURNER = 'charcoal_worker'
CHARCOAL_RECIPE = 'npc-finite-charcoal'
CHARCOAL_SECONDS = 120
KILN_ROAD_SECONDS = 240


def prepare_career_charcoal_genesis(events):
    """Separate experimental profile; leave A and all other profiles intact."""
    result = list(events)
    prepare_career_woodcutter_genesis(result)
    if any((e.event_type == 'LocationCreated' and e.data['id'] == KILN)
           or (e.event_type == 'RouteCreated' and e.data['id'] == KILN_ROUTE)
           or (e.event_type == 'EntityCreated' and e.data['id'] in (KEEPER, BURNER))
           or (e.event_type == 'MarketStallConfigured' and e.data['site_id'] == FOREST)
           or (e.event_type == 'ProductionRecipeConfigured' and e.data['id'] == CHARCOAL_RECIPE)
           for e in result):
        raise ValueError('unexpected existing charcoal trial setup')
    candidates = [i for i, e in enumerate(result)
                  if e.event_type == 'ResourceChanged'
                  and e.data['owner_id'] == 'carlos' and e.data['resource'] == CASH]
    if len(candidates) != 1:
        raise ValueError('unexpected charcoal trial player wallet')
    i = candidates[0]
    template = result[i]
    if (template.data['current'] != 2 or template.data['previous'] is not None
            or template.data['source'] != 'initialization'):
        raise ValueError('charcoal trial requires declared 01G-A allocation')
    cause = 'trusted opt-in 01G-B charcoal opening allocation'
    # Reassign the remaining two opening coins of Carlos: one real buyer
    # coin and one employer coin. His first woodcutting wage remains funded.
    result[i] = replace(template, cause=cause,
                        data={**template.data, 'current': 0})

    def add(kind, data):
        result.append(replace(template, event_type=kind, cause=cause, data=data))

    add('LocationCreated', {'id': KILN, 'name': 'Charcoal kiln'})
    add('RouteCreated', {'id': KILN_ROUTE, 'a': FOREST, 'b': KILN, 'seconds': KILN_ROAD_SECONDS})
    for who, name, role, site in (
        (KEEPER, 'Forest keeper', 'woodcutter', FOREST),
        (BURNER, 'Charcoal worker', 'charcoal_burner', KILN),
    ):
        add('EntityCreated', {'id': who, 'name': name,
                              'controller': 'npc', 'location_id': site})
        add('NPCConfigured', {'npc_id': who, 'role': role,
            'needs': {'hunger': 10, 'fatigue': 0, 'safety': 0},
            'goals': {'earn': 40, 'explore': 10, 'survive': 30}})
        add('NPCRoutineConfigured', {'npc_id': who, 'home_id': 'home',
            'workplace_id': site, 'work_start': 0, 'work_end': 20000})
        for resource, amount in (('labor_units', 0), ('investigation_attempts', 0),
                                 ('food', 2), (CASH, int(who == BURNER))):
            add('ResourceChanged', {'owner_id': who, 'resource': resource,
                'previous': None, 'current': amount, 'source': 'initialization'})

    # No opening wood or charcoal. Keeper has no NPC cutting recipe; only
    # Carlos's chosen player contract creates the first unit of wood.
    for owner, stock in ((KILN, {'wood': 0, 'charcoal': 0, 'kiln_tool': 1, CASH: 1}),
                         (BURNER, {'wood': 0})):
        for resource, amount in stock.items():
            add('ResourceChanged', {'owner_id': owner, 'resource': resource,
                'previous': None, 'current': amount, 'source': 'initialization'})

    add('MarketStallConfigured', {'site_id': FOREST, 'keeper_id': KEEPER})
    add('ProductionRecipeConfigured', {
        'id': CHARCOAL_RECIPE, 'site_id': KILN, 'role': 'charcoal_burner',
        'input_resource': 'wood', 'input_amount': 1,
        'output_resource': 'charcoal', 'output_amount': 1,
        'tool_resource': 'kiln_tool', 'duration_seconds': CHARCOAL_SECONDS,
        'wage_coin': 1,
    })
    if sum(e.data['current'] for e in result
           if e.event_type == 'ResourceChanged' and e.data['resource'] == CASH) != OPENING_COPPER:
        raise ValueError('charcoal trial must conserve opening copper')
    events[:] = result
