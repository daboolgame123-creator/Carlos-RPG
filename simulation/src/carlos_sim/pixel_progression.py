"""PIXEL-07 balance and deterministic, bounded character progression.

No client-supplied XP; production calls baking_completed inside its exact-once
completion reducer. Combat practice is capped by each spawned enemy's HP budget.
"""
from collections.abc import Mapping

ATTRIBUTES = ('strength', 'vitality', 'agility', 'intelligence', 'endurance')
BASE_ATTRIBUTES = {
    'warrior': (8, 8, 4, 2, 7), 'ranger': (4, 5, 9, 3, 7),
    'mage': (2, 4, 4, 10, 4), 'goblin': (5, 4, 10, 3, 6),
}
BALANCE = {
    'points_per_level': 3, 'attribute_cap': 30, 'level_goal': 60, 'level_goal_step': 30,
    'hp_per_vitality': 8, 'st_per_endurance': 6, 'mp_per_intelligence': 6,
    'strength_damage': 2, 'intelligence_damage': 2,
    'agility_speed_percent': 1, 'agility_rate_percent': 1,
    'max_haste_percent': 30, 'mastery_damage_percent': 2,
    'st_regen_per_endurance': 1, 'heal_per_intelligence': 2,
    'mastery_cap': 10, 'combat_goal': 100, 'combat_goal_step': 50,
    'baker_goal': 30, 'baker_goal_step': 15, 'baker_xp_per_job': 20,
}
BAKER_RECIPE = 'carlos-baker-contract'


def track():
    return {'level': 1, 'xp': 0}


def enable(profile):
    if 'development' not in profile:
        profile['development'] = {
            'points': max(0, (profile['level'] or 1)-1)*BALANCE['points_per_level'],
            'allocated': dict.fromkeys(ATTRIBUTES, 0),
            'combat': {k: track() for k in BASE_ATTRIBUTES}, 'baker': track(),
        }


def goal(value, kind):
    if value['level'] >= BALANCE['mastery_cap']:
        return 0
    return BALANCE[kind+'_goal'] + (value['level']-1)*BALANCE[kind+'_goal_step']


def practice(value, amount, kind):
    if value['level'] >= BALANCE['mastery_cap']:
        return
    value['xp'] += amount
    while goal(value, kind) and value['xp'] >= goal(value, kind):
        value['xp'] -= goal(value, kind)
        value['level'] += 1
    if not goal(value, kind):
        value['xp'] = 0


def stats(profile, class_id):
    from .pixel_combat import CLASSES
    result = dict(CLASSES[class_id])
    result.update(heal=35, st_regen=14)
    dev = profile.get('development')
    if not dev:
        return result
    a = dev['allocated']
    result['hp'] += a['vitality']*BALANCE['hp_per_vitality']
    result['st'] += a['endurance']*BALANCE['st_per_endurance']
    if result['mp']:
        result['mp'] += a['intelligence']*BALANCE['mp_per_intelligence']
    result['speed'] = round(result['speed']*(100+a['agility']*BALANCE['agility_speed_percent'])/100, 2)
    result['rate'] = max(100, round(result['rate']*(100-min(BALANCE['max_haste_percent'], a['agility']*BALANCE['agility_rate_percent']))/100))
    result['st_regen'] += a['endurance']*BALANCE['st_regen_per_endurance']
    result['heal'] += a['intelligence']*BALANCE['heal_per_intelligence']
    if 'armory' in profile:
        from .pixel_equipment import apply_stats
        apply_stats(profile,class_id,result)
    from .pixel_skills import apply_stats as skill_stats
    return skill_stats(profile,class_id,result)


def damage(profile, base, *, special=False):
    dev = profile.get('development')
    if not dev:
        return base
    kind = profile['combat']['class_id'];a = dev['allocated']
    bonus = (a['intelligence']*BALANCE['intelligence_damage'] if kind == 'mage'
             else a['strength']*BALANCE['strength_damage'])
    # Intelligence also affects physical class abilities; strength gives mages
    # a small secondary contribution, without replacing their primary attribute.
    bonus += a['strength']//2 if kind == 'mage' else (a['intelligence'] if special else 0)
    percent = (dev['combat'][kind]['level']-1)*BALANCE['mastery_damage_percent']
    return ((base+bonus)*(100+percent)+99)//100


def resize_vitals(profile, class_id):
    effective = stats(profile, class_id)
    for key in ('hp', 'st', 'mp'):
        pair = profile['vitals'][key];upper = effective[key]
        # Keep ratios (and zero HP) to prevent allocation/class changes healing.
        current = min(upper, pair['current']*upper//pair['max']) if pair['max'] else 0
        if key == 'hp' and pair['current'] > 0:
            current = max(1, current)
        pair.update(current=current, max=upper)


def allocate(profile, attribute, expected_spent):
    dev = profile.get('development');c = profile.get('combat')
    if not dev or not c or c['status'] != 'village':
        raise ValueError('Allocate attributes in the village')
    if (type(attribute) is not str or attribute not in ATTRIBUTES
            or type(expected_spent) is not int or expected_spent != sum(dev['allocated'].values())
            or dev['points'] < 1 or dev['allocated'][attribute] >= BALANCE['attribute_cap']):
        raise ValueError('Invalid or stale attribute allocation')
    dev['allocated'][attribute] += 1;dev['points'] -= 1
    resize_vitals(profile, c['class_id'])


def baker_xp(profile):
    from .pixel_skills import has
    return 25 if has(profile,'tools') else BALANCE['baker_xp_per_job']


def baking_completed(state, job):
    profile = state['rpg_profiles'].get(job['npc_id'])
    if profile and 'development' in profile and job['recipe_id'] == BAKER_RECIPE:
        practice(profile['development']['baker'], baker_xp(profile), 'baker')


def view(profile):
    dev = profile.get('development');c = profile.get('combat')
    if not dev or not c:
        return None
    kind = c['class_id']
    from .pixel_combat import ITEMS
    weapon=ITEMS.get(profile['equipment'].get('weapon'),{}).get('bonus',0)
    return {**dev, 'attributes': {key: BASE_ATTRIBUTES[kind][i]+dev['allocated'][key]
                                for i, key in enumerate(ATTRIBUTES)},
            'combat_goals': {k: goal(v, 'combat') for k, v in dev['combat'].items()},
            'baker_goal': goal(dev['baker'], 'baker'), 'effective': stats(profile, kind),
            'basic_damage': stats(profile,kind)['damage'] if 'armory' in profile else damage(profile, stats(profile, kind)['damage']+weapon),
            'attribute_cap': BALANCE['attribute_cap'], 'mastery_cap': BALANCE['mastery_cap'],
            'rules':{**{k:BALANCE[k] for k in ('points_per_level','mastery_damage_percent')},'baker_xp_per_job':baker_xp(profile)}}


def validate(profile):
    dev = profile['development']
    if not isinstance(dev, Mapping) or set(dev) != {'points', 'allocated', 'combat', 'baker'}:
        raise ValueError('Invalid character development')
    allocated = dev['allocated']
    if (not isinstance(allocated, Mapping) or set(allocated) != set(ATTRIBUTES)
            or any(type(v) is not int or not 0 <= v <= BALANCE['attribute_cap'] for v in allocated.values())
            or type(dev['points']) is not int or dev['points'] < 0
            or type(profile['level']) is not int
            or dev['points']+sum(allocated.values()) != (profile['level']-1)*BALANCE['points_per_level']):
        raise ValueError('Invalid development point budget')
    if not isinstance(dev['combat'], Mapping) or set(dev['combat']) != set(BASE_ATTRIBUTES):
        raise ValueError('Invalid class mastery tracks')
    for kind, values in [('combat', dev['combat'].values()), ('baker', [dev['baker']])]:
        for value in values:
            if (not isinstance(value, Mapping) or set(value) != {'level', 'xp'}
                    or type(value['level']) is not int or not 1 <= value['level'] <= BALANCE['mastery_cap']
                    or type(value['xp']) is not int or value['xp'] < 0
                    or (value['xp'] >= goal(value, kind) if goal(value, kind) else value['xp'] != 0)):
                raise ValueError('Invalid mastery progress')
