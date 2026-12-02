"""PIXEL-08C: event-derived condition and finite, atomic repair.

No starter materials, implicit smiths, new wallets or client-authored rolls.
"""
from collections.abc import Mapping
from hashlib import sha256

MAX = 1000


def repairable(item):
    from .pixel_equipment import ITEMS
    return item in ITEMS and ITEMS[item]['slot'] in ('weapon', 'armor')


def enable(profile):
    if 'durability' in profile:
        return
    from .pixel_equipment import can_change
    if not can_change(profile) or profile['combat']['status'] != 'village':
        raise ValueError('Durability setup requires configured village equipment')
    profile['durability'] = {'version': 1, 'items': {
        item: MAX for item in profile['inventory'] if repairable(item)},
        'nonce': 0, 'receipt': None}


def condition(profile, item):
    return profile.get('durability', {}).get('items', {}).get(item, MAX)


def factor(profile, item):
    value = condition(profile, item)
    return 0 if value == 0 else 250 + value * 750 // MAX


def wear(profile, slot, amount):
    item = profile['equipment'].get(slot)
    values = profile.get('durability', {}).get('items', {})
    if item in values:
        from .pixel_skills import has
        if has(profile,'repair'):amount=max(1,amount-1)
        values[item] = max(0, values[item] - amount)


def material(item):
    from .pixel_equipment import ITEMS
    return 'wood' if ITEMS[item]['family'] in ('bow', 'staff') else 'iron_fitting'


def available(state, owner, resource):
    from .market import MAX_AMOUNT, reserved_trade_units
    amount = state['resources'].get(owner, {}).get(resource)
    if type(amount) is not int or not 0 <= amount <= MAX_AMOUNT:
        return 0
    reserved = reserved_trade_units(state['supply_circuits'], owner, resource)
    reserved += sum(o['remaining'] for o in state['market_offers'].values()
                    if o['status'] == 'open' and o['stock_owner_id'] == owner
                    and o['resource'] == resource)
    # Production reservations include tools/materials already committed to jobs.
    from .production import is_producing
    if is_producing(state, owner):
        return 0
    return max(0, amount - reserved)


def validate_services(state):
    from .market import _id
    for ident, service in state['equipment_repair_services'].items():
        if (not _id(ident) or not isinstance(service, Mapping)
                or set(service) != {'smith_id', 'site_id', 'unit_price'}
                or type(service['smith_id']) is not str or type(service['site_id']) is not str
                or service['smith_id'] not in state['npcs']
                or state['npcs'][service['smith_id']]['role'] != 'blacksmith'
                or service['site_id'] not in state['locations']
                or type(service['unit_price']) is not int
                or not 1 <= service['unit_price'] <= 1000):
            raise ValueError('Invalid registered repair service')


def configure_service(state, event, *, bootstrap):
    p = event.data
    if (not bootstrap or state['time'] != 0 or event.actor_id is not None
            or set(p) != {'id', 'smith_id', 'site_id', 'unit_price'}
            or not isinstance(p['id'], str)
            or p['id'] in state['equipment_repair_services']):
        raise ValueError('Repair service requires explicit time-zero bootstrap')
    from .market import _present
    if not _present(state, p['smith_id'], p['site_id']) or available(state, p['smith_id'], 'anvil') < 1:
        raise ValueError('Repair service requires a present smith and owned anvil')
    state['equipment_repair_services'][p['id']] = {k: p[k] for k in ('smith_id', 'site_id', 'unit_price')}
    validate_services(state)


def player_ready(state, who):
    from .market import _seller_present
    p = state['rpg_profiles'][who]
    return ('durability' in p and p['vitals']['hp']['current'] > 0
            and p['combat']['status'] == 'village'
            and _seller_present(state, who, state['entities'][who]['location_id']))


def quote(state, who, item, method, service_id=None):
    p = state['rpg_profiles'][who]
    value = condition(p, item)
    if not repairable(item) or item not in p['inventory']:
        raise ValueError('Repair requires owned equipment')
    if method not in ('self', 'smith'):
        raise ValueError('Unknown repair method')
    from .pixel_skills import has
    repair_bonus=10 if has(p,'repair') else 0
    units = (MAX - value + 199) // 200
    result = dict(method=method, item=item, expected_condition=value,
                  expected_nonce=p.get('durability', {}).get('nonce', 0),
                  material=material(item), material_cost=units if method == 'smith' else 1, fee=0,
                  chance=100 if method == 'smith' else min(92, 55 + 3 * (p['development']['combat'][p['combat']['class_id']]['level'] - 1) + repair_bonus),
                  restore=MAX-value if method == 'smith' else min(250, MAX - value), service_id=service_id, allowed=False, reason='')
    if not player_ready(state, who):
        result['reason'] = 'الإصلاح يتطلب وجودك متاحًا في القرية.'
    elif value == MAX:
        result['reason'] = 'القطعة سليمة ولا تحتاج إصلاحًا.'
    elif method == 'self':
        if available(state, who, result['material']) < 1:
            result['reason'] = 'لا تملك مادة الإصلاح المطلوبة المتاحة.'
    elif method == 'smith':
        result.update(chance=100, restore=MAX-value, material_cost=units)
        service = state['equipment_repair_services'].get(service_id)
        from .market import _present, MAX_AMOUNT, trade_receipt_allowed
        from .routines import is_work_shift
        if service is None:
            result['reason'] = 'لا تتوفر خدمة حدادة مسجلة في موقعك.'
        else:
            smith, site = service['smith_id'], service['site_id']
            result['fee'] = units * service['unit_price']
            balance = state['resources'].get(smith, {}).get('coin_copper')
            if (state['entities'][who]['location_id'] != site or not _present(state, smith, site)
                    or smith not in state['npc_routines']
                    or state['npc_routines'][smith]['workplace_id'] != site
                    or not is_work_shift(state['npc_routines'][smith], state['time'])
                    or available(state, smith, 'anvil') < 1):
                result['reason'] = 'الحداد غير متاح في موقعك الآن.'
            elif available(state, smith, result['material']) < units:
                result['reason'] = 'مخزون مواد الحداد لا يكفي للإصلاح.'
            elif (available(state, who, 'coin_copper') < result['fee']
                    or type(balance) is not int or not 0 <= balance <= MAX_AMOUNT or balance + result['fee'] > MAX_AMOUNT
                    or not trade_receipt_allowed(state['supply_circuits'], smith, 'coin_copper')):
                result['reason'] = 'الرصيد الحقيقي لا يسمح بدفع أجرة الحدادة.'
    else:
        raise ValueError('Unknown repair method')
    result['allowed'] = not result['reason']
    return result


def repair(state, who, payload):
    if set(payload) != {'player_id', 'action', 'item', 'method', 'service_id', 'expected_condition', 'expected_nonce'}:
        raise ValueError('Invalid repair fields')
    if any(type(payload[k]) is not int for k in ('expected_condition', 'expected_nonce')):
        raise ValueError('Invalid repair counters')
    if type(payload['item']) is not str or type(payload['method']) is not str or (payload['service_id'] is not None and type(payload['service_id']) is not str):
        raise ValueError('Invalid repair identifiers')
    q = quote(state, who, payload['item'], payload['method'], payload['service_id'])
    if (not q['allowed'] or any(payload[k] != q[k] for k in ('expected_condition', 'expected_nonce'))
            or payload['method'] == 'self' and payload['service_id'] is not None):
        raise ValueError('Repair unavailable or stale quote')
    p = state['rpg_profiles'][who]; record = p['durability']
    # Neither user-selected command ID nor world clock can grind the next roll.
    roll = int.from_bytes(sha256(f"{state['world_id']}:{who}:{record['nonce']}".encode()).digest()[:8], 'big') % 100
    success = q['method'] == 'smith' or roll < q['chance']
    owner = who if q['method'] == 'self' else state['equipment_repair_services'][q['service_id']]['smith_id']
    state['resources'][owner][q['material']] -= q['material_cost']
    if q['fee']:
        state['resources'][who]['coin_copper'] -= q['fee']
        state['resources'][owner]['coin_copper'] += q['fee']
    before = record['items'][q['item']]
    record['items'][q['item']] += q['restore'] if success else 0
    record['nonce'] += 1
    record['receipt'] = dict(item=q['item'], method=q['method'], success=success,
                             before=before, after=record['items'][q['item']],
                             material=q['material'], material_cost=q['material_cost'],
                             fee=q['fee'], chance=q['chance'], nonce=record['nonce'])


def validate(profile):
    if 'durability' not in profile:
        return
    d = profile['durability']
    if ('armory' not in profile or not isinstance(d, Mapping)
            or set(d) != {'version', 'items', 'nonce', 'receipt'}
            or type(d['version']) is not int or d['version'] != 1
            or not isinstance(d['items'], Mapping)
            or set(d['items']) != {i for i in profile['inventory'] if repairable(i)}
            or any(type(v) is not int or not 0 <= v <= MAX for v in d['items'].values())
            or type(d['nonce']) is not int or not 0 <= d['nonce'] < 2**63):
        raise ValueError('Invalid durability record')
    r = d['receipt']
    if r is None:
        if d['nonce'] != 0:
            raise ValueError('Missing repair receipt')
        return
    if (not isinstance(r, Mapping) or set(r) != {'item', 'method', 'success', 'before', 'after', 'material', 'material_cost', 'fee', 'chance', 'nonce'}
            or r['item'] not in d['items'] or r['method'] not in ('self', 'smith')
            or type(r['success']) is not bool or r['material'] != material(r['item'])
            or any(type(r[k]) is not int for k in ('before', 'after', 'material_cost', 'fee', 'chance', 'nonce'))
            or not 0 <= r['before'] < MAX or not r['before'] <= r['after'] <= MAX
            or not 1 <= r['material_cost'] <= 5 or not 0 <= r['fee'] <= 5000
            or not 55 <= r['chance'] <= 100 or r['nonce'] != d['nonce']):
        raise ValueError('Invalid repair receipt')
    from .pixel_skills import has
    maximum_chance=92 if has(profile,'repair') else 82
    if (r['nonce'] < 1 or (r['method'] == 'self' and (
            r['material_cost'] != 1 or r['fee'] != 0 or not 55 <= r['chance'] <= maximum_chance
            or r['after'] != (min(MAX, r['before']+250) if r['success'] else r['before'])))
            or (r['method'] == 'smith' and (not r['success'] or r['chance'] != 100
                or r['after'] != MAX or r['fee'] < 1
                or r['material_cost'] != (MAX-r['before']+199)//200))):
        raise ValueError('Inconsistent repair receipt')


def decorate(state, who, gear):
    if not gear:
        return gear
    p = state['rpg_profiles'][who]
    if 'durability' not in p:
        return gear
    gear['durability_enabled'] = True
    gear['repair_receipt'] = dict(p['durability']['receipt']) if p['durability']['receipt'] else None
    services = state['equipment_repair_services']
    local_services = [ident for ident, service in services.items()
                      if service['site_id'] == state['entities'][who]['location_id']]
    for row in gear['items']:
        if not repairable(row['id']):
            continue
        row['condition'] = condition(p, row['id'])
        row['effectiveness'] = factor(p, row['id'])
        row['repairs'] = [quote(state, who, row['id'], 'self')]
        row['repairs'] += [quote(state, who, row['id'], 'smith', ident) for ident in local_services] or [quote(state, who, row['id'], 'smith')]
    return gear
