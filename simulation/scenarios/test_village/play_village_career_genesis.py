"""Opt-in, finite career demo genesis; never a runtime resource grant."""
from dataclasses import replace

CAREER_RECIPE = 'carlos-baker-contract'
CAREER_GRAIN = 4
CAREER_OVENS = 2
CAREER_PAYROLL = 4
CAREER_WAGE = 2


def prepare_career_bakery_genesis(events):
    """Modify the known opening allocation before its first bootstrap append.

    Four of the original ten opening copper coins are allocated to the bakery
    instead of Carlos. Grain and ovens are explicit finite initial stocks.
    Basim keeps his original recipe and autonomous decisions; both workers use
    the same real stock/tool constraints. No event is committed here.
    """
    if not events or any(e.time != 0 or e.actor_id is not None for e in events):
        raise ValueError('career setup requires a trusted time-zero event list')

    def locate(kind, predicate):
        matches = [i for i, e in enumerate(events)
                   if e.event_type == kind and predicate(e.data)]
        if len(matches) != 1:
            raise ValueError('unexpected career demo genesis shape')
        return matches[0]

    def stock(owner, resource, expected):
        i = locate('ResourceChanged', lambda d: d['owner_id'] == owner and d['resource'] == resource)
        d = events[i].data
        if d['previous'] is not None or d['current'] != expected or d['source'] != 'initialization':
            raise ValueError('unexpected career demo initial stock')
        return i

    if any((e.event_type == 'ResourceChanged' and e.data['owner_id'] == 'bakery'
            and e.data['resource'] == 'coin_copper') or
           (e.event_type == 'ProductionRecipeConfigured' and e.data['id'] == CAREER_RECIPE)
           for e in events):
        raise ValueError('career setup already allocated or incompatible')
    player = locate('EntityCreated', lambda d: d['id'] == 'carlos' and d['controller'] == 'player')
    locate('RouteCreated', lambda d: d['id'] == 'home-market')
    if events[player].data['location_id'] != 'home':
        raise ValueError('career demo requires the original home start')
    copper_i = stock('carlos', 'coin_copper', 10)
    grain_i = stock('bakery', 'grain', 0)
    oven_i = stock('bakery', 'oven', 1)
    stock('bakery', 'food', 0)
    recipe_i = locate('ProductionRecipeConfigured', lambda d: d['id'] == 'grain-to-bread')
    original_recipe = events[recipe_i]
    if (original_recipe.data['site_id'] != 'bakery' or original_recipe.data['role'] != 'baker'
            or original_recipe.data['input_resource'] != 'grain'
            or original_recipe.data['input_amount'] != 1
            or original_recipe.data['tool_resource'] != 'oven'
            or original_recipe.data['output_resource'] != 'food'
            or original_recipe.data['output_amount'] != 1
            or original_recipe.data['duration_seconds'] != 90
            or 'player_worker_id' in original_recipe.data
            or 'wage_coin' in original_recipe.data):
        raise ValueError('unexpected existing bakery recipe')
    cause = 'trusted opt-in career demo opening allocation'
    result = list(events)
    for i, amount in ((copper_i, 10-CAREER_PAYROLL), (grain_i, CAREER_GRAIN), (oven_i, CAREER_OVENS)):
        result[i] = replace(events[i], cause=cause, data={**events[i].data, 'current': amount})
    result.append(replace(events[copper_i], cause=cause, data={
        'owner_id': 'bakery', 'resource': 'coin_copper', 'previous': None,
        'current': CAREER_PAYROLL, 'source': 'initialization',
    }))
    result.append(replace(original_recipe, cause=cause, data={
        **original_recipe.data, 'id': CAREER_RECIPE,
        'player_worker_id': 'carlos', 'wage_coin': CAREER_WAGE,
    }))
    events[:] = result
