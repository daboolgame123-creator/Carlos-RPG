"""Signed farm water access and one physically carried unit per real trip.

An inexhaustible well is an explicit owner-approved world rule, never a refill
of a finite aquifer. Draws enter the ledger at the source; field delivery is a
separate transfer. Existing finite sources can instead be debited normally.
"""
from .domain import WorldState
from .economic_autonomy import _free, _known
from .market import _present
from .navigation import shortest_known_route
from .professional_trade import _healthy
from .routines import is_work_shift

EVENTS = ('FarmWaterTripStarted', 'FarmWaterCollected', 'FarmWaterDelivered',
          'FarmWaterTripAbandoned')


def configure_access(state, event, *, bootstrap):
    p = event.data
    if (not bootstrap or state['time'] != 0 or event.actor_id is not None
            or set(p) != {'site_id', 'worker_id', 'source_id', 'unlimited'}):
        raise ValueError('farm water access requires signed time-zero configuration')
    field, who, source = p['site_id'], p['worker_id'], p['source_id']
    if any(type(v) is not str for v in (field, who, source)):
        raise ValueError('invalid farm water identities')
    plot = state['farm_plots'].get(field)
    routine = state['npc_routines'].get(who)
    if (plot is None or 'water_access' in plot or routine is None
            or routine['workplace_id'] != field or source == field
            or source not in state['locations'] or who in state['supply_circuits']
            or state['npcs'][who]['role'] != 'farmer'
            or type(p['unlimited']) is not bool
            or state['resources'].get(who, {}).get('water') != 0
            or any(x.get('water_access', {}).get('worker_id') == who
                   for x in state['farm_plots'].values())):
        raise ValueError('water grant requires one assigned farmer and actual separate source')
    if p['unlimited']:
        if (not (_known(state['resources'].get(source, {}).get('well'))
                        and state['resources'][source]['well'] == 1)
                or source in state['hydrology_sources']):
            raise ValueError('unlimited source needs an explicit well, not a finite rain source')
    elif source not in state['hydrology_sources']:
        raise ValueError('finite water grant requires a configured finite source')
    plot['water_access'] = {'worker_id': who, 'source_id': source,
        'unlimited': p['unlimited'], 'phase': 'idle', 'retry_after': 0,
        'drawn': 0, 'delivered': 0}


def project_water(state, event, *, authorized, bootstrap):
    p = event.data
    if (not authorized or bootstrap or set(p) != {'site_id'}
            or type(p['site_id']) is not str):
        raise ValueError('water transfer needs active trusted agriculture authority')
    field = p['site_id']
    plot = state['farm_plots'].get(field)
    access = plot.get('water_access') if plot else None
    if (access is None or event.actor_id != access['worker_id']
            or not _present(state, event.actor_id, state['entities'][event.actor_id]['location_id'])):
        raise ValueError('water transfer requires the actual free assigned farmer')
    who, source = access['worker_id'], access['source_id']
    here = state['entities'][who]['location_id']
    bag = state['resources'][who]['water']
    water = state['resources'][field]['water']
    kind = event.event_type
    if kind == 'FarmWaterTripStarted':
        if (access['phase'] != 'idle' or here != field or bag != 0 or water != 0
                or plot['status'] != 'idle' or state['resources'][field]['crop_ready'] != 0
                or state['resources'][field]['seed'] < 1
                or state['time'] < access['retry_after']):
            raise ValueError('water request requires an actual local planting shortage')
        access['phase'] = 'collect'
    elif kind == 'FarmWaterCollected':
        if access['phase'] != 'collect' or here != source or bag != 0:
            raise ValueError('water must be collected once at the actual granted source')
        if not access['unlimited']:
            available = state['resources'][source]['water']
            if available < 1:
                raise ValueError('finite source is dry')
            state['resources'][source]['water'] -= 1
        state['resources'][who]['water'] = 1
        access['drawn'] += 1
        access['phase'] = 'deliver'
    elif kind == 'FarmWaterDelivered':
        if (access['phase'] != 'deliver' or here != field or bag != 1
                or not _known(water) or water >= 2**31-1):
            raise ValueError('water delivery requires actual carried custody at the own field')
        state['resources'][who]['water'] = 0
        state['resources'][field]['water'] += 1
        access['delivered'] += 1
        access['phase'] = 'idle'
    elif kind == 'FarmWaterTripAbandoned':
        if (access['phase'] != 'collect' or here != source or access['unlimited']
                or state['resources'][source]['water'] != 0 or bag != 0):
            raise ValueError('only firsthand dry-source failure can end this request')
        access['phase'] = 'idle'
        access['retry_after'] = min(state['time'] + 3600, 2**63 - 1)
    else:
        raise ValueError('unknown farm water event')


def validate_access(state):
    workers = set()
    for field, plot in state['farm_plots'].items():
        if 'water_access' not in plot:
            continue
        a = plot['water_access']
        if (type(a) is not dict or set(a) != {'worker_id', 'source_id', 'unlimited',
                'phase', 'retry_after', 'drawn', 'delivered'}
                or type(a['worker_id']) is not str or a['worker_id'] not in state['npcs']
                or a['worker_id'] in workers or a['worker_id'] in state['supply_circuits']
                or state['npcs'][a['worker_id']]['role'] != 'farmer'
                or state['npc_routines'].get(a['worker_id'], {}).get('workplace_id') != field
                or type(a['source_id']) is not str or a['source_id'] not in state['locations']
                or a['source_id'] == field or type(a['unlimited']) is not bool
                or a['phase'] not in ('idle', 'collect', 'deliver')
                or any(type(a[k]) is not int or a[k] < 0
                       for k in ('retry_after', 'drawn', 'delivered'))
                or a['retry_after'] > 2**63 - 1
                or a['drawn'] != a['delivered'] + int(a['phase'] == 'deliver')
                or state['resources'].get(a['worker_id'], {}).get('water') != int(a['phase'] == 'deliver')):
            raise ValueError('invalid persisted farm water account/custody')
        source = a['source_id']
        if a['unlimited']:
            if (not (_known(state['resources'].get(source, {}).get('well'))
                        and state['resources'][source]['well'] == 1)
                    or source in state['hydrology_sources']):
                raise ValueError('invalid inexhaustible well grant')
        elif source not in state['hydrology_sources']:
            raise ValueError('unknown finite source')
        workers.add(a['worker_id'])


def water_intent(state: WorldState, field):
    """Read field stock only at the field; an active request remembers its goal."""
    plot = state.farm_plots[field]
    a = plot.get('water_access')
    if a is None:
        return None
    who = a['worker_id']
    if (not _free(state, who) or not _healthy(state, who)
            or state.npcs[who]['needs']['hunger'] >= 70
            or not is_work_shift(state.npc_routines[who], state.time)
            or state.navigation.get(who, {}).get('target') is not None):
        return None
    here = state.entities[who]['location_id']
    if a['phase'] == 'idle':
        local = state.resources[field] if here == field else {}
        if (local.get('water') == 0 and local.get('seed', 0) > 0
                and local.get('crop_ready') == 0 and plot['status'] == 'idle'
                and state.time >= a['retry_after']):
            return ('FarmWaterTripStarted', None)
        return None
    destination = a['source_id'] if a['phase'] == 'collect' else field
    if here == destination:
        if a['phase'] == 'deliver':
            return ('FarmWaterDelivered', None)
        if a['unlimited'] or state.resources[destination]['water'] > 0:
            return ('FarmWaterCollected', None)
        return ('FarmWaterTripAbandoned', None)
    path = shortest_known_route(state, who, destination)
    if path:
        return ('travel', path[0])
    # Reaching a dead end must not forget unvisited frontiers behind us.
    # Search the actor's OWN surveyed graph, never the world's hidden roads.
    nav = state.navigation.get(who)
    if nav is None:
        return None
    places = {place for rid in nav['known_routes']
              for place in (state.routes[rid]['a'], state.routes[rid]['b'])}
    choices = []
    for place in sorted(places - set(nav['visited'])):
        path = shortest_known_route(state, who, place)
        if path:
            choices.append((sum(state.routes[r]['seconds'] for r in path), place, path[0]))
    return ('travel', min(choices)[2]) if choices else None


def bufferable_crop_output(state, recipe):
    """Only existing planted harvest and grain baking gain buffered output."""
    return ((recipe['role'] == 'farmer' and recipe['site_id'] in state.farm_plots
             and recipe.get('input_resource') == 'crop_ready'
             and recipe['output_resource'] == 'grain')
            or (recipe['role'] == 'baker' and recipe.get('input_resource') == 'grain'
                and recipe['output_resource'] == 'food'))
