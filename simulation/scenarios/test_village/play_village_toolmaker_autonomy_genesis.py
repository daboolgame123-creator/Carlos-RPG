"""01AC: an independent toolmaker buys real components with a finite budget."""
from dataclasses import replace

from play_village_carpentry_autonomy_genesis import prepare_career_carpentry_autonomy_genesis
from play_village_farm_carpentry_genesis import FIELD as EAST_FIELD, CARPENTRY
from play_village_industry_genesis import FORGE
from play_village_ridge_farm_genesis import FIELD as RIDGE_FIELD
from play_village_tools_genesis import TOOLS, KEEPER, TOOL_RECIPE
from play_village_economic_genesis import CASH
from play_village_flax_genesis import FLAX_COPPER

NPC_TOOL = 'nader-assemble-hoe-kit'
PLANK_ROAD = 'tools-carpentry'
IRON_ROAD = 'tools-forge'
PLANK_ROAD_SECONDS = 1200
IRON_ROAD_SECONDS = 1800


def prepare_career_toolmaker_autonomy_genesis(events):
    """Isolated opening-budget design; no runtime grant or remote stock access.

    Reallocate two copper from each of two player-only field payrolls.
    The remaining opening balances still cover each individual old signed
    contract, NOT the whole sequence of work. Agriculture financing remains
    an explicit next dependency. All preceding profiles are unchanged.
    """
    result = list(events)
    prepare_career_carpentry_autonomy_genesis(result)
    cause = 'trusted opt-in 01AC toolmaker working capital and physical trade roads'

    def opening_cash(owner, expected, new):
        i, = [i for i, e in enumerate(result) if e.event_type == 'ResourceChanged'
              and e.data['owner_id'] == owner and e.data['resource'] == CASH]
        old = result[i]
        if old.data['current'] != expected or old.data['previous'] is not None or old.data['source'] != 'initialization':
            raise ValueError('unexpected opening payroll or wallet')
        result[i] = replace(old, cause=cause, data={**old.data, 'current': new})
        return old

    opening_cash(EAST_FIELD, 4, 2)
    opening_cash(RIDGE_FIELD, 3, 1)
    template = opening_cash(KEEPER, 0, 4)
    for resource in ('plank', 'iron_fitting'):
        if any(e.event_type == 'ResourceChanged' and e.data['owner_id'] == KEEPER
               and e.data['resource'] == resource for e in result):
            raise ValueError('unexpected toolmaker input inventory')
        result.append(replace(template, cause=cause, data={
            'owner_id': KEEPER, 'resource': resource, 'previous': None,
            'current': 0, 'source': 'initialization'}))
    for road, destination, seconds in (
        (PLANK_ROAD, CARPENTRY, PLANK_ROAD_SECONDS),
        (IRON_ROAD, FORGE, IRON_ROAD_SECONDS),
    ):
        result.append(replace(template, event_type='RouteCreated', cause=cause,
            data={'id': road, 'a': TOOLS, 'b': destination, 'seconds': seconds}))
    original, = [e for e in result if e.event_type == 'ProductionRecipeConfigured'
                 and e.data['id'] == TOOL_RECIPE]
    terms = dict(original.data)
    if (terms.pop('player_worker_id') != 'carlos' or terms.get('wage_coin') != 2
            or terms.get('output_resource') != 'hoe_kit'):
        raise ValueError('unexpected original tool contract')
    terms['id'] = NPC_TOOL
    result.append(replace(original, cause=cause, data=terms))
    if sum(e.data['current'] for e in result if e.event_type == 'ResourceChanged'
           and e.data['resource'] == CASH) != FLAX_COPPER:
        raise ValueError('toolmaker autonomy must preserve opening copper')
    events[:] = result
