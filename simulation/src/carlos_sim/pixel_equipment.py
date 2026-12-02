"""PIXEL-08B: authoritative gear, bounded ownership and derived comparisons.

Durability is an opt-in engine rule; no commerce or client-authored statistics.
Class mastery remains the existing capped, real-damage progression track.
"""
from collections.abc import Mapping

RARITIES={'common':'عادي','uncommon':'غير شائع','rare':'نادر','epic':'ملحمي','legendary':'أسطوري'}
FAMILIES={'sword':'سيف','axe':'فأس','dagger':'خنجر','spear':'رمح','bow':'قوس','staff':'عصا سحرية'}
STYLES={'sword':'قوس أمامي متوازن','axe':'قوس واسع ودفع','dagger':'طعنة قصيرة لخصم واحد',
        'spear':'طعن خطي طويل','bow':'سهم بعيد سريع','staff':'مقذوف سحري بأثر موضعي','unarmed':'لكمة قصيرة'}


def weapon(name,family,sprite,damage,reach,interval,rarity='common',bonus=0):
    return dict(name=name,slot='weapon',family=family,sprite=sprite,damage=damage,
                reach=reach,interval=interval,rarity=rarity,bonus=bonus)


def armor(name,family,sprite,defense,movement,dodge,rarity):
    return dict(name=name,slot='armor',family=family,sprite=sprite,defense=defense,
                movement=movement,dodge=dodge,rarity=rarity,bonus=0)


ITEMS={
 'training-sword':weapon('سيف البداية','sword','sword',18,58,500),
 'woodland-axe':weapon('فأس الحطّاب','axe','axe',28,54,860),
 'trail-dagger':weapon('خنجر الدرب','dagger','dagger',10,45,350),
 'reed-spear':weapon('رمح التدريب','spear','spear',18,100,700),
 'practice-bow':weapon('قوس التدريب','bow','bow',14,380,550),
 'ash-staff':weapon('عصا البداية','staff','staff',14,300,650),
 'scout-vest':armor('سترة الكشّاف','light','light-armor',2,0,40,'common'),
 'iron-sword':weapon('سيف الحارس','sword','sword',23,62,540,'uncommon'),
 'fang':weapon('ناب البرية','dagger','dagger',13,45,350,'uncommon',3),
 'ring-mail':armor('درع الحلقات','medium','medium-armor',5,-6,0,'uncommon'),
 'watch-spear':weapon('رمح الطليعة','spear','spear',25,106,740,'rare'),
 'amethyst-staff':weapon('عصا الجمشت','staff','staff',29,275,980,'epic'),
 'gate-plate':armor('صفيحة الحصن','heavy','heavy-armor',9,-15,-80,'epic'),
 'dawn-blade':weapon('نصل الفجر','sword','dawn-sword',19,84,780,'legendary'),
 'warden_seal':dict(name='خاتم الحارس النادر',slot='ward',family='ward',sprite=None,rarity='rare',bonus=4),
}
STARTERS=('training-sword','woodland-axe','trail-dagger','reed-spear','practice-bow','ash-staff','scout-vest')
DEFAULT={'warrior':'training-sword','ranger':'practice-bow','mage':'ash-staff','goblin':'trail-dagger'}
LOOT={'slime':('iron-sword',),'wolf':('ring-mail','fang'),
      'stalker':('watch-spear','amethyst-staff'),'warden':('gate-plate','dawn-blade','warden_seal')}
LEGACY={'fang':'wolf','warden_seal':'warden'}


def enable(profile):
    if 'armory' in profile:return
    c=profile.get('combat')
    if not c or 'development' not in profile or c['status']!='village' or profile['vitals']['hp']['current']<=0:
        raise ValueError('Equipment setup requires a living configured villager')
    sources={item:'loot:'+LEGACY[item] for item in profile['inventory']}
    for item in STARTERS:
        profile['inventory'][item]=1;sources[item]='beginning'
    profile['armory']={'version':1,'sources':sources}
    profile['equipment'].setdefault('weapon',DEFAULT[c['class_id']])
    profile['equipment'].setdefault('armor','scout-vest')


def loot(profile,enemy):
    if 'armory' not in profile:return
    for item in LOOT[enemy]:
        if 'durability' in profile and item not in profile['inventory'] and ITEMS[item]['slot'] in ('weapon','armor'):
            profile['durability']['items'][item]=1000
        profile['inventory'].setdefault(item,1)
        profile['armory']['sources'].setdefault(item,'loot:'+enemy)


def can_change(profile,traveling=False):
    c=profile.get('combat')
    return bool('armory' in profile and not traveling and c and profile['vitals']['hp']['current']>0
                and (c['status']=='village' or (c['status']=='active' and c['player']['x']<150 and not c['shots'])))


def equip(profile,item,*,traveling=False):
    if not can_change(profile,traveling):raise ValueError('Change equipment in the village or safe entry')
    if type(item) is not str or item not in profile['inventory'] or item not in ITEMS:
        raise ValueError('Equipment is not owned')
    profile['equipment'][ITEMS[item]['slot']]=item


def remove(profile,slot,*,traveling=False):
    if not can_change(profile,traveling):raise ValueError('Change equipment in the village or safe entry')
    if type(slot) is not str or slot not in ('weapon','armor','ward') or slot not in profile['equipment']:
        raise ValueError('No equipped item in this slot')
    del profile['equipment'][slot]


def effective(profile,class_id):
    from .pixel_progression import BASE_ATTRIBUTES,ATTRIBUTES
    dev=profile['development'];a={k:BASE_ATTRIBUTES[class_id][i]+dev['allocated'][k]
                                  for i,k in enumerate(ATTRIBUTES)}
    item=ITEMS.get(profile['equipment'].get('weapon'))
    from .pixel_durability import factor
    weapon_factor=factor(profile,profile['equipment'].get('weapon'))
    if weapon_factor==0:item=None
    family=item['family'] if item else 'unarmed'
    base=item['damage'] if item else 6
    bonus={'sword':a['strength']//2,'axe':a['strength'],'dagger':a['agility']//2+a['strength']//4,
           'spear':a['strength']//3+a['agility']//4,'bow':a['agility']//2+a['strength']//4,
           'staff':a['intelligence'],'unarmed':a['strength']//4}[family]
    percent=(dev['combat'][class_id]['level']-1)*2
    interval=item['interval'] if item else 600
    haste=min(30,dev['allocated']['agility'])
    coat=ITEMS.get(profile['equipment'].get('armor'),{})
    ward=ITEMS.get(profile['equipment'].get('ward'),{}).get('bonus',0)
    from .pixel_skills import weapon_damage
    damage=max(1,((base+bonus)*(100+percent)*(weapon_factor if item else 1000)+99999)//100000)
    return {'family':family,'style':STYLES[family],'damage':weapon_damage(profile,damage,family),
            'reach':item['reach'] if item else 28,'interval':max(100,round(interval*(100-haste)/100)),
            'cost':{'axe':10,'spear':6,'staff':6,'unarmed':2}.get(family,3 if family=='dagger' else 5),
            'resource':'mp' if family=='staff' and class_id=='mage' else 'st',
            'defense':(coat.get('defense',0)*factor(profile,profile['equipment'].get('armor'))+999)//1000+ward,'movement':coat.get('movement',0),
            'dodge_ms':max(100,300+(coat.get('dodge',0)*factor(profile,profile['equipment'].get('armor'))//1000 if coat.get('dodge',0)>0 else coat.get('dodge',0))) if class_id=='ranger' else 0,
            'mastery_level':dev['combat'][class_id]['level']}


def apply_stats(profile,class_id,result):
    gear=effective(profile,class_id)
    result.update(damage=gear['damage'],rate=gear['interval'],basic=gear['style'],
                  defense=gear['defense'],reach=gear['reach'],dodge_ms=gear['dodge_ms'],
                  weapon_family=gear['family'],basic_cost=gear['cost'],basic_resource=gear['resource'])
    result['speed']=round(result['speed']*(100+gear['movement'])/100,2)
    return result


def view(profile,*,traveling=False):
    if 'armory' not in profile:return None
    from .pixel_progression import stats
    kind=profile['combat']['class_id'];current=effective(profile,kind)
    current['speed']=stats(profile,kind)['speed']
    rows=[]
    for ident in profile['inventory']:
        item=ITEMS[ident];candidate={**profile,'equipment':{**profile['equipment'],item['slot']:ident}}
        calculated=effective(candidate,kind);calculated['speed']=stats(candidate,kind)['speed']
        empty={**profile,'equipment':dict(profile['equipment'])};empty['equipment'].pop(item['slot'],None)
        without=effective(empty,kind);without['speed']=stats(empty,kind)['speed']
        rows.append({'id':ident,**item,'source':profile['armory']['sources'][ident],
                     'equipped':profile['equipment'].get(item['slot'])==ident,
                     'effective':calculated,'without':without,
                     'delta':{k:calculated[k]-current[k] for k in
                              ('damage','reach','interval','defense','speed','dodge_ms')},
                     'remove_delta':{k:without[k]-current[k] for k in
                                     ('damage','reach','interval','defense','speed','dodge_ms')}})
        if 'durability' in profile and item['slot'] in ('weapon','armor'):
            from .pixel_durability import condition,factor
            rows[-1].update(condition=condition(profile,ident),effectiveness=factor(profile,ident))
    return {'format':'carlos-equipment-v1','items':rows,'equipped':dict(profile['equipment']),
            'effective':current,'can_change':can_change(profile,traveling),'rarities':dict(RARITIES),
            'families':dict(FAMILIES),'mastery_source':'class_combat','durability_enabled':'durability' in profile}


def validate(profile):
    bag=profile['inventory']
    if 'armory' not in profile:
        if any(item not in LEGACY for item in bag):raise ValueError('Equipment requires setup provenance')
        return
    armory=profile['armory']
    if (not isinstance(armory,Mapping) or set(armory)!={'version','sources'}
            or type(armory['version']) is not int or armory['version']!=1
            or 'combat' not in profile or 'development' not in profile
            or not isinstance(armory['sources'],Mapping) or set(armory['sources'])!=set(bag)):
        raise ValueError('Invalid equipment provenance')
    for item,source in armory['sources'].items():
        expected={'loot:'+enemy for enemy,items in LOOT.items() if item in items}
        if item in STARTERS:expected.add('beginning')
        if type(source) is not str or source not in expected:raise ValueError('Invalid equipment source')


def basic_attack(profile,stats):
    from .pixel_combat import fire,effect,clear,hurt_enemy,move
    from math import hypot
    c=profile['combat'];p=c['player'];family=stats['weapon_family'];damage=stats['damage']
    if family in ('bow','staff'):
        fire(c,damage,440 if family=='bow' else 300,family=family,reach=stats['reach'])
        return
    targets=[]
    for e in c['enemies']:
        dx=e['x']-p['x'];dy=e['y']-p['y'];distance=hypot(dx,dy)
        forward=dx*p['ax']+dy*p['ay'];lateral=abs(dx*p['ay']-dy*p['ax'])
        aimed=(forward>0 and lateral<=12 and distance<=stats['reach']+10) if family=='spear' else (
            distance<=stats['reach']+10 and forward/max(1,distance)>{'axe':-.35,'dagger':.55}.get(family,.2))
        if e['hp']>0 and aimed and clear(p,e):targets.append((distance,e))
    targets.sort(key=lambda pair:pair[0])
    if family in ('dagger','unarmed'):targets=targets[:1]
    for _,e in targets:
        hurt_enemy(c,e,damage)
        from .pixel_durability import wear
        wear(profile,'weapon',2)
        if family=='axe' and e['hp']>0:move(e,e['x']-p['x'],e['y']-p['y'],20,10)
    kind={'spear':'thrust','axe':'heavy','dagger':'jab'}.get(family,'slash')
    effect(c,kind,p['x']+p['ax']*22,p['y']+p['ay']*22,duration=250)
