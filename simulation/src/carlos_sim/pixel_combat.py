"""PIXEL-05 deterministic real-time encounter, projected by the RPG event ledger.

Combat progression uses the existing RPG profile and event ledger.
Monster power stays fixed. Class baselines and progression balance are tunable;
PIXEL-07 adds opt-in attributes and bounded practice through pixel_progression.
"""
from copy import deepcopy
from math import hypot,isfinite
from . import pixel_progression as growth
from . import pixel_equipment as gear

ARENA='glade'
ROAD='farm-glade'
LAYOUT={'width':960,'height':640,'safe_x':190,'spawn':{'x':100,'y':320},
        'obstacles':[{'x':370,'y':200,'w':72,'h':64},{'x':548,'y':376,'w':90,'h':42},
                     {'x':730,'y':180,'w':32,'h':32},{'x':310,'y':470,'w':26,'h':30}]}
CLASSES={
 'warrior':{'name':'المحارب','hp':140,'st':100,'mp':0,'speed':110,'basic':'ضربة سيف','damage':22,'rate':500,'cost':5,'resource':'st','special':'ضربة دوارة','special_cost':35,'special_cd':4500,'utility':'صدّ','utility_cost':8,'utility_cd':800},
 'ranger':{'name':'الرامي','hp':95,'st':110,'mp':0,'speed':125,'basic':'سهم','damage':19,'rate':550,'cost':4,'resource':'st','special':'سهم نافذ','special_cost':24,'special_cd':4000,'utility':'مراوغة','utility_cost':25,'utility_cd':2000},
 'mage':{'name':'الساحر','hp':75,'st':80,'mp':120,'speed':110,'basic':'مقذوف سحري','damage':24,'rate':650,'cost':4,'resource':'mp','special':'انفجار النار','special_cost':32,'special_cd':5000,'utility':'شفاء','utility_cost':25,'utility_cd':6500},
 'goblin':{'name':'الكوبلن','hp':85,'st':105,'mp':0,'speed':135,'basic':'طعنة خنجر','damage':16,'rate':350,'cost':3,'resource':'st','special':'اندفاع هجومي','special_cost':25,'special_cd':3500,'utility':'تخفٍ','utility_cost':20,'utility_cd':8000},
}
ITEMS = gear.ITEMS
REWARDS = {'slime': 25, 'wolf': 40, 'stalker': 65, 'warden': 120}
POWER = {'slime': (75,48,13), 'wolf': (100,68,18),
         'stalker': (145,82,24), 'warden': (240,59,29)}

AGGRO={'detect':260,'boss_detect':295,'chase':245,'boss_chase':310,
       'retaliate':405,'home_leash':260,'target_x':200}

IDLE={'mx':0,'my':0,'ax':1,'ay':0,'attack':False,'special':False,'utility':False}

def validate_input(value):
    if (type(value) is not dict or set(value)-{'sprint'} not in (set(IDLE),set(IDLE)|{"target_x","target_y"})
            or 'sprint' in value and type(value['sprint']) is not bool):raise ValueError('Invalid combat input fields')
    for k in ('mx','my','ax','ay'):
        if type(value[k]) not in (int,float) or not isfinite(value[k]) or abs(value[k])>1:raise ValueError('Invalid combat direction')
    if "target_x" in value and any(type(value[k]) not in (int,float) or not isfinite(value[k])
                                    or not 0<=value[k]<=LAYOUT[limit]
                                    for k,limit in (("target_x","width"),("target_y","height"))):
        raise ValueError('Invalid combat target')
    for k in ('attack','special','utility'):
        if type(value[k]) is not bool:raise ValueError('Combat buttons must be boolean')
    return {**value}

def stand(x,y,r=8):
    return (16+r<=x<=944-r and 32+r<=y<=624-r and
            not any(x+r>o['x'] and x-r<o['x']+o['w'] and y+r>o['y'] and y-r<o['y']+o['h'] for o in LAYOUT['obstacles']))

def clear(a,b):
    n=max(1,int(hypot(b['x']-a['x'],b['y']-a['y'])/3)+1)
    return all(stand(a['x']+(b['x']-a['x'])*i/n,a['y']+(b['y']-a['y'])*i/n,2) for i in range(n+1))

def move(p,dx,dy,distance,r=8):
    length=hypot(dx,dy)
    if not length:return
    n=max(1,int(distance/3)+1);sx=dx/length*distance/n;sy=dy/length*distance/n
    for _ in range(n):
        if stand(p['x']+sx,p['y'],r):p['x']+=sx
        if stand(p['x'],p['y']+sy,r):p['y']+=sy
    p['x']=round(p['x'],3);p['y']=round(p['y'],3)

def monsters():
    return [dict(id='slime',name='وحل بري',x=490.,y=270.,home_x=490.,home_y=270.,hp=75,max_hp=75,speed=48,damage=13,mode='patrol',due=0,tx=490.,ty=270.,heavy=False,turn=0),
            dict(id='wolf',name='ذئب',x=710.,y=440.,home_x=710.,home_y=440.,hp=100,max_hp=100,speed=68,damage=18,mode='patrol',due=0,tx=710.,ty=440.,heavy=False,turn=0)]

def ruins_monsters(profile):
    enemies = monsters()
    for e, ident, name in zip(enemies, ('stalker', 'warden'), ('مطارد الأطلال', 'حارس الأطلال')):
        hp, speed, damage = POWER[ident]
        e.update(id=ident, name=name, hp=hp, max_hp=hp, speed=speed, damage=damage)
    if 'warden_seal' in profile['inventory']:
        enemies.pop()
    return enemies

def initialize_progress(profile):
    for key, default in (('level', 1), ('xp_current', 0), ('xp_goal', growth.BALANCE['level_goal'])):
        if profile[key] is None or (key == 'xp_goal' and profile[key] == 0):
            profile[key] = default

def reward_kills(profile, living):
    c = profile['combat']
    for e in c['enemies']:
        ident = e['id']
        if ident not in living or e['hp'] or ident in c.setdefault('rewarded', []):
            continue
        c['rewarded'].append(ident)
        initialize_progress(profile)
        profile['xp_current'] += REWARDS[ident]
        while profile['xp_current'] >= profile['xp_goal']:
            profile['xp_current'] -= profile['xp_goal']
            profile['level'] += 1
            profile['xp_goal'] += growth.BALANCE['level_goal_step']
            if 'development' in profile:
                profile['development']['points'] += growth.BALANCE['points_per_level']
            from .pixel_skills import level_gained
            level_gained(profile)
        item = {'wolf': 'fang', 'warden': 'warden_seal'}.get(ident)
        if 'armory' in profile:gear.loot(profile,ident)
        elif item:profile['inventory'].setdefault(item, 1)
        effect(c, 'xp', e['x'], e['y'], REWARDS[ident], 1100)

def configure(profile,class_id):
    if class_id not in CLASSES:raise ValueError('Unknown combat class')
    old=profile.get('combat');stats=growth.stats(profile,class_id)
    if old and old['status']!='village':raise ValueError('Cannot change class during an encounter')
    vitals={}
    for v in ('hp','st','mp'):
        upper=stats[v];pair=profile['vitals'][v]
        current=upper if old is None else (min(upper,int(pair['current']*upper/pair['max'])) if pair['max'] else 0)
        if v=='hp' and old and pair['current']>0:current=max(1,current)
        vitals[v]={'current':current,'max':upper}
    clock=old['clock'] if old else 0
    debt=max(old['cooldowns'].values()) if old else clock
    record={'class_id':class_id,'status':'village','clock':clock,'paused':False,
            'player':{'x':100.,'y':320.,'ax':1.,'ay':0.},'enemies':[], 'shots':[], 'effects':[],
            'cooldowns':{k:max(clock,debt) for k in ('attack','special','utility')},
            'stealth_until':0,'dodge_until':0,'dash_until':0,'dash_hits':[],
            'guard':False,'spent_at':clock,'serial':0,'regen_st':0,'regen_mp':0,'regen_hp':0}
    if old and 'sprint_debt' in old:
        record.update(sprint_debt=old['sprint_debt'],sprinting=False)
    profile['vitals']=vitals;profile['combat']=record

def enter(profile):
    c=profile.get('combat')
    if not c or c['status']!='village' or profile['vitals']['hp']['current']<=0:raise ValueError('Combat setup/living player required')
    c.update(status='active',paused=False,player={'x':100.,'y':320.,'ax':1.,'ay':0.},enemies=monsters(),shots=[],effects=[],guard=False)
    c.pop('zone',None)
    c['stealth_until']=c['dodge_until']=c['dash_until']=0
    if 'sprinting' in c:c['sprinting']=False
    if 'development' in profile:
        c['practice']={e['id']:e['max_hp'] for e in c['enemies']};c['rewarded']=[]

def effect(c,kind,x,y,amount=0,duration=350):
    c['effects'].append({'kind':kind,'x':round(x,2),'y':round(y,2),'amount':amount,'until':c['clock']+duration})
    c['effects']=c['effects'][-32:]

def spend(profile,vital,amount):
    pair=profile['vitals'][vital];c=profile['combat']
    if pair['current']<amount:return False
    pair['current']-=amount;c['spent_at']=c['clock'];return True

def hurt_enemy(c,e,damage):
    if e['hp']<=0:return
    dealt=min(e['hp'],damage);e['hp']-=dealt;effect(c,'hit',e['x'],e['y'],dealt)
    if 'practice' in c:
        c['practice'][e['id']]=max(0,c['practice'][e['id']]-dealt)
    if e['hp']==0:e['mode']='dead';effect(c,'defeat',e['x'],e['y'],duration=600)
    elif e['mode'] not in ('windup','recover'):e['mode']='alert'

def melee(c,damage,radius,cone=True):
    p=c['player']
    for e in c['enemies']:
        dx=e['x']-p['x'];dy=e['y']-p['y'];d=hypot(dx,dy)
        if e['hp']>0 and d<=radius+10 and (not cone or (dx*p['ax']+dy*p['ay'])/max(1,d)>.2) and clear(p,e):hurt_enemy(c,e,damage)

def fire(c,damage,speed,pierce=False,*,family=None,reach=None):
    p=c['player'];c['serial']+=1
    c['shots'].append({'id':c['serial'],'x':p['x'],'y':p['y'],'ax':p['ax'],'ay':p['ay'],'speed':speed,'damage':damage,'left':390 if pierce else 340,'hits':[],'pierce':pierce})
    if family is not None:c['shots'][-1].update(family=family,left=reach)
    c['shots']=c['shots'][-24:]

def step(profile,milliseconds,buttons,*,progression=False):
    if type(milliseconds) is not int or not 1<=milliseconds<=100:raise ValueError('Combat step must be 1..100ms')
    b=validate_input(buttons);c=profile.get('combat')
    if not c or c['status']!='active' or c['paused']:raise ValueError('Combat is not active')
    if progression:
        initialize_progress(profile);growth.enable(profile)
        c.setdefault('practice',{e['id']:e['max_hp'] for e in c['enemies']})
    practice_before=sum(c.get('practice',{}).values())
    c['clock']+=milliseconds;t=c['clock'];dt=milliseconds/1000;p=c['player'];stats=growth.stats(profile,c['class_id'])
    hit=lambda amount,special=False:growth.damage(profile,amount,special=special) if progression else amount
    c['effects']=[e for e in c['effects'] if e['until']>t]
    ax, ay = b['ax'], b['ay']
    if progression and 'target_x' in b:
        ax, ay = b['target_x']-p['x'], b['target_y']-p['y']
    aim=hypot(ax,ay)
    if aim>.01:p['ax']=round(ax/aim,5);p['ay']=round(ay/aim,5)
    living = {e['id'] for e in c['enemies'] if e['hp']}
    weapon = ITEMS.get(profile.get('equipment', {}).get('weapon'), {}).get('bonus', 0) if progression else 0
    if 'durability' in profile:
        from .pixel_durability import factor
        weapon=weapon*factor(profile,profile['equipment'].get('weapon'))//1000
    ward = ITEMS.get(profile.get('equipment', {}).get('ward'), {}).get('bonus', 0) if progression else 0
    if 'armory' in profile:ward=stats['defense']
    safe=p['x']<LAYOUT['safe_x'];v=profile['vitals']
    # Held block has an activation cost, per-impact cost and release cooldown.
    was_guard=c['guard'];c['guard']=False
    if c['class_id']=='warrior' and b['utility'] and not safe:
        if was_guard or (t>=c['cooldowns']['utility'] and spend(profile,'st',stats['utility_cost'])):
            c['guard']=v['st']['current']>0
    if was_guard and not c['guard']:c['cooldowns']['utility']=t+stats['utility_cd']
    if b['utility'] and c['class_id']!='warrior' and t>=c['cooldowns']['utility']:
        resource='mp' if c['class_id']=='mage' else 'st'
        if spend(profile,resource,stats['utility_cost']):
            c['cooldowns']['utility']=t+stats['utility_cd']
            if c['class_id']=='ranger':
                c['dodge_until']=t+stats.get('dodge_ms',300);effect(c,'dodge',p['x'],p['y'])
            elif c['class_id']=='mage':
                healed=min(stats['heal'],v['hp']['max']-v['hp']['current']);v['hp']['current']+=healed;effect(c,'heal',p['x'],p['y'],healed)
            else:c['stealth_until']=t+2500;effect(c,'stealth',p['x'],p['y'])
    if not safe and p['x']>=AGGRO['target_x'] and not c['guard']:
        if b['special'] and t>=c['cooldowns']['special'] and spend(profile,stats['resource'],stats['special_cost']):
            c['cooldowns']['special']=t+stats['special_cd'];c['stealth_until']=0
            if c['class_id']=='warrior':melee(c,hit(38+weapon,True),85,False);effect(c,'spin',p['x'],p['y'],duration=400)
            elif c['class_id']=='ranger':fire(c,hit(36+weapon,True),420,True);effect(c,'pierce',p['x'],p['y'])
            elif c['class_id']=='mage':
                target={'x':p['x']+p['ax']*110,'y':p['y']+p['ay']*110}
                if clear(p,target):
                    for e in c['enemies']:
                        if hypot(e['x']-target['x'],e['y']-target['y'])<85 and clear(target,e):hurt_enemy(c,e,hit(48+weapon,True))
                    effect(c,'fire',target['x'],target['y'],duration=500)
            else:c['dash_until']=t+260;c['dash_hits']=[];effect(c,'dash',p['x'],p['y'])
        elif b['attack'] and t>=c['cooldowns']['attack'] and spend(profile,stats.get('basic_resource',stats['resource']),stats.get('basic_cost',stats['cost'])):
            c['cooldowns']['attack']=t+stats['rate'];c['stealth_until']=0
            if 'armory' in profile:gear.basic_attack(profile,stats)
            elif c['class_id'] in ('warrior','goblin'):
                melee(c,hit(stats['damage']+weapon),58 if c['class_id']=='warrior' else (45 if progression else 37));effect(c,'slash',p['x']+p['ax']*22,p['y']+p['ay']*22)
            else:fire(c,hit(stats['damage']+weapon),360 if c['class_id']=='ranger' else 300)
    speed=stats['speed']*(.35 if c['guard'] else 1)
    if c['dash_until']>t or c['dodge_until']>t:
        old={'x':p['x'],'y':p['y']}
        move(p,p['ax'],p['ay'],310*dt)
        if c['dash_until']>t:
            for e in c['enemies']:
                dx=p['x']-old['x'];dy=p['y']-old['y'];length=dx*dx+dy*dy
                u=max(0,min(1,((e['x']-old['x'])*dx+(e['y']-old['y'])*dy)/length)) if length else 0
                contact={'x':old['x']+dx*u,'y':old['y']+dy*u}
                if e['id'] not in c['dash_hits'] and hypot(e['x']-contact['x'],e['y']-contact['y'])<24 and clear(contact,e):
                    hurt_enemy(c,e,hit(30+weapon,True));c['dash_hits'].append(e['id'])
    else:
        from .pixel_sprint import move_with_sprint
        sprinting=move_with_sprint(profile,c,p,b['mx'],b['my'],milliseconds,speed,move,
            requested=b.get('sprint',False),
            permitted=not (c['guard'] or b['attack'] or b['special'] or b['utility']))
        if 'sprinting' in c:c['sprinting']=sprinting
    if (c['dash_until']>t or c['dodge_until']>t) and 'sprinting' in c:c['sprinting']=False
    # Swept projectiles cannot tunnel through rock or hit the same target twice.
    shots=[]
    for shot in c['shots']:
        distance=min(shot['left'],shot['speed']*dt);n=max(1,int(distance/4)+1);alive=True
        for _ in range(n):
            shot['x']+=shot['ax']*distance/n;shot['y']+=shot['ay']*distance/n;shot['left']-=distance/n
            if not stand(shot['x'],shot['y'],2):alive=False;break
            for e in c['enemies']:
                if e['hp']>0 and e['id'] not in shot['hits'] and hypot(e['x']-shot['x'],e['y']-shot['y'])<15:
                    hurt_enemy(c,e,shot['damage']);shot['hits'].append(e['id'])
                    if 'family' in shot:
                        from .pixel_durability import wear
                        wear(profile,'weapon',2)
                    if shot.get('family')=='staff':
                        for other in c['enemies']:
                            if other['hp']>0 and other['id'] not in shot['hits'] and hypot(other['x']-e['x'],other['y']-e['y'])<=38 and clear(e,other):
                                hurt_enemy(c,other,shot['damage']);shot['hits'].append(other['id'])
                                from .pixel_durability import wear
                                wear(profile,'weapon',2)
                        effect(c,'orb',e['x'],e['y'],duration=300)
                    if not shot['pierce']:alive=False;break
            if not alive:break
        if alive and shot['left']>0:shots.append(shot)
    c['shots']=shots
    for e in c['enemies']:
        if e['hp']<=0:continue
        boss = e['id']=='warden'
        d=hypot(p['x']-e['x'],p['y']-e['y']);home=hypot(e['x']-e['home_x'],e['y']-e['home_y'])
        alerted=e['mode']=='alert'
        targetable=p['x']>=AGGRO['target_x'] and c['stealth_until']<=t
        if not targetable or home>AGGRO['home_leash'] or (alerted and d>AGGRO['retaliate']) or (e['mode'] in ('chase','windup','recover') and d>AGGRO['boss_chase' if boss else 'chase']):
            e['mode']='return'
        if e['mode']=='windup':
            if t>=e['due']:
                radius=(100 if boss else 62) if e['heavy'] else (45 if boss else 38)
                if boss:
                    effect(c,'quake' if e['heavy'] else 'claw',e['tx'],e['ty'],duration=400)
                if hypot(p['x']-e['tx'],p['y']-e['ty'])<radius and p['x']>=200 and clear(e,p) and c['dodge_until']<=t:
                    damage=max(1,e['damage']*(2 if e['heavy'] else 1)-ward)
                    facing=((e['x']-p['x'])*p['ax']+(e['y']-p['y'])*p['ay'])/max(1,d)
                    if c['guard'] and facing>.3 and spend(profile,'st',stats.get('block_cost',14)):effect(c,'block',p['x'],p['y'])
                    else:
                        v['hp']['current']=max(0,v['hp']['current']-damage);effect(c,'damage',p['x'],p['y'],damage)
                        from .pixel_durability import wear
                        wear(profile,'armor',3)
                        if 'armory' in profile:ward=gear.effective(profile,c['class_id'])['defense']
                e['mode']='recover';e['due']=t+900
        elif e['mode']=='recover':
            if t>=e['due']:e['mode']='chase' if targetable and d<230 else 'return'
        elif e['mode']=='return':
            move(e,e['home_x']-e['x'],e['home_y']-e['y'],e['speed']*1.4*dt,10)
            if home<8:e['hp']=e['max_hp'];e['mode']='patrol'
        elif targetable and (alerted or d<(AGGRO['boss_detect'] if boss else (AGGRO['detect'] if progression else 225))):
            if d<(140 if boss and e['turn']%2==1 else 50) and clear(e,p):
                e['turn']+=1;e['heavy']=e['turn']%(2 if boss else 3)==0;e['mode']='windup';e['due']=t+(950 if e['heavy'] else 600);e['tx']=p['x'];e['ty']=p['y']
            else:e['mode']='alert' if alerted else 'chase';move(e,p['x']-e['x'],p['y']-e['y'],e['speed']*dt,10)
        else:
            e['mode']='patrol';direction=1 if (t//1800+int(e['id']=='wolf'))%2 else -1
            move(e,direction,0,e['speed']*.25*dt,10)
    safe=p['x']<LAYOUT['safe_x']
    for vital,rate in [('st',stats['st_regen']),('mp',8),('hp',8)]:
        eligible=(safe if vital=='hp' else t-c['spent_at']>=500 and not c['guard'])
        if vital=='st' and 'sprint_debt' in c:
            from .pixel_sprint import regenerate_stamina
            regenerate_stamina(profile,c,milliseconds,rate,eligible=eligible)
            continue
        key='regen_'+vital;c[key]+=milliseconds*rate if eligible else 0
        amount=c[key]//1000;c[key]%=1000
        v[vital]['current']=min(v[vital]['max'],v[vital]['current']+amount)
    if progression:
        growth.practice(profile['development']['combat'][c['class_id']],practice_before-sum(c['practice'].values()),'combat')
        reward_kills(profile,living)
    if v['hp']['current']==0:
        c['status']='dead';c['guard']=False;c['shots']=[];c['stealth_until']=0
        if 'sprinting' in c:c['sprinting']=False

def validate_record(c):
    # Full structural validation plus deterministic reducer replay protects saves.
    if not isinstance(c,dict) and not hasattr(c,'keys'):raise ValueError('Invalid combat record')
    expected={'class_id','status','clock','paused','player','enemies','shots','effects','cooldowns','stealth_until','dodge_until','dash_until','dash_hits','guard','spent_at','serial','regen_st','regen_mp','regen_hp'}
    if (set(c)-{'zone','practice','rewarded','sprint_debt','sprinting'}!=expected or c.get('zone','glade') not in ('glade','ruins')) or c['class_id'] not in CLASSES or c['status'] not in ('village','active','dead','returning') or type(c['paused']) is not bool:raise ValueError('Invalid combat fields')
    if (('sprint_debt' in c)!=('sprinting' in c) or 'sprint_debt' in c and
            (type(c['sprint_debt']) is not int or not 0<=c['sprint_debt']<1000 or type(c['sprinting']) is not bool)):
        raise ValueError('Invalid sprint accounting')
    if ('practice' in c and (not hasattr(c['practice'],'items') or len(c['practice'])>4 or any(k not in POWER or type(v) is not int or not 0<=v<=POWER[k][0] for k,v in c['practice'].items()))
            or 'rewarded' in c and (len(c['rewarded'])>4 or len(set(c['rewarded']))!=len(c['rewarded']) or any(k not in POWER for k in c['rewarded']))):
        raise ValueError('Invalid practice or reward budget')
    for k in ('clock','stealth_until','dodge_until','dash_until','spent_at','serial','regen_st','regen_mp','regen_hp'):
        if type(c[k]) is not int or c[k]<0:raise ValueError('Invalid combat counter')
    if set(c['cooldowns'])!={'attack','special','utility'} or any(type(v)is not int or v<0 for v in c['cooldowns'].values()):raise ValueError('Invalid cooldown')
    if len(c['enemies'])>2 or len(c['shots'])>24 or len(c['effects'])>32 or len(c['dash_hits'])>2:raise ValueError('Unbounded encounter')
    if set(c['player'])!={'x','y','ax','ay'} or any(type(v)not in(int,float) or not isfinite(v) for v in c['player'].values()) or not stand(c['player']['x'],c['player']['y']):raise ValueError('Invalid combat pose')
    if type(c['guard']) is not bool or any(x not in POWER for x in c['dash_hits']):raise ValueError('Invalid defense state')
    ids=set()
    for e in c['enemies']:
        if set(e)!={'id','name','x','y','home_x','home_y','hp','max_hp','speed','damage','mode','due','tx','ty','heavy','turn'} or e['id'] not in POWER or e['id'] in ids:raise ValueError('Invalid monster fields')
        ids.add(e['id'])
        expected=POWER[e['id']]
        if (e['max_hp'],e['speed'],e['damage'])!=expected or type(e['hp']) is not int or not 0<=e['hp']<=e['max_hp']:raise ValueError('Invalid fixed monster power')
        if e['mode'] not in ('patrol','chase','alert','windup','recover','return','dead') or type(e['heavy']) is not bool:raise ValueError('Invalid monster behavior')
        for k in ('x','y','home_x','home_y','tx','ty'):
            if type(e[k]) not in (int,float) or not isfinite(e[k]):raise ValueError('Invalid monster position')
        if not stand(e['x'],e['y'],10) or any(type(e[k]) is not int or e[k]<0 for k in ('turn','due')):raise ValueError('Invalid monster lifecycle')
    for shot in c['shots']:
        if set(shot)-{'family'}!={'id','x','y','ax','ay','speed','damage','left','hits','pierce'} or type(shot['pierce']) is not bool or ('family' in shot and shot['family'] not in ('bow','staff')):raise ValueError('Invalid projectile')
        if any(type(shot[k]) not in (int,float) or not isfinite(shot[k]) for k in ('x','y','ax','ay','speed','damage','left')) or not 0<shot['left']<=390 or not 0<shot['damage']<=1000 or len(shot['hits'])>2:raise ValueError('Invalid projectile values')
    for e in c['effects']:
        if set(e)!={'kind','x','y','amount','until'} or type(e['until']) is not int or type(e['amount']) is not int or any(type(e[k])not in(int,float) or not isfinite(e[k]) for k in ('x','y')):raise ValueError('Invalid combat effect')

def project(state,event,*,authorized):
    p=event.data;who=p.get('player_id')
    if not authorized or event.actor_id!=who or who not in state['rpg_profiles']:raise ValueError('Combat requires bound RPG capability')
    profile=state['rpg_profiles'][who];action=p.get('action')
    traveling=any(item['payload'].get('__player_travel',{}).get('player_id')==who for item in state.get('scheduled',{}).values())
    if action in ('class','explore_class') and set(p)=={'player_id','action','class_id'}:
        if state['entities'][who]['location_id']==ARENA:raise ValueError('Configure class outside arena')
        configure(profile,p['class_id'])
        if action=='explore_class':initialize_progress(profile);growth.enable(profile)
    elif action in ('enter','explore_enter') and set(p)=={'player_id','action'}:
        if state['entities'][who]['location_id']!=ARENA:raise ValueError('No arena arrival')
        enter(profile)
        if action=='explore_enter':initialize_progress(profile)
    elif action=='skill_acquire' and set(p)=={'player_id','action','skill_id','expected_spent'}:
        from .pixel_skills import acquire
        acquire(state,who,p['skill_id'],p['expected_spent'])
    elif action=='repair':
        from .pixel_durability import repair
        repair(state,who,p)
    elif action=='gear_setup' and set(p)=={'player_id','action'}:
        if state['entities'][who]['location_id']==ARENA or traveling:raise ValueError('Confirmed village presence required')
        gear.enable(profile)
        # Condition belongs to the equipment rule, never a client opt-out.
        from .pixel_durability import enable
        enable(profile)
        from .pixel_skills import enable as enable_skills
        enable_skills(profile)
    elif action in ('equip','gear_equip') and set(p)=={'player_id','action','item'}:
        item=p['item']
        if not isinstance(item,str) or item not in ITEMS or item not in profile['inventory']:
            raise ValueError('Item is not in the bag')
        if 'armory' in profile:
            gear.equip(profile,item,traveling=traveling)
        elif action=='gear_equip':raise ValueError('Equipment setup required')
        else:profile['equipment'][ITEMS[item]['slot']]=item
    elif action=='gear_remove' and set(p)=={'player_id','action','slot'}:
        gear.remove(profile,p['slot'],traveling=traveling)
    elif action=='allocate' and set(p)=={'player_id','action','attribute','expected_spent'}:
        growth.allocate(profile,p['attribute'],p['expected_spent'])
    elif action=='ruins' and set(p)=={'player_id','action'}:
        c=profile['combat']
        if (state['entities'][who]['location_id']!=ARENA or c['status']!='active' or c['paused']
                or c.get('zone')=='ruins' or c['player']['x']<865 or abs(c['player']['y']-320)>55):
            raise ValueError('Reach the eastern ruins gate')
        c.update(zone='ruins',player=dict(x=100.,y=320.,ax=1.,ay=0.),enemies=ruins_monsters(profile),
                 shots=[],effects=[],guard=False,stealth_until=0,dodge_until=0,dash_until=0,dash_hits=[])
        if 'sprinting' in c:c['sprinting']=False
        if 'development' in profile:
            c['practice']={e['id']:e['max_hp'] for e in c['enemies']};c['rewarded']=[]
    elif action in ('village_setup','village_anchor'):
        from .pixel_locomotion import initialize,anchor
        if (traveling or state['entities'][who]['location_id']==ARENA
                or profile.get('combat',{}).get('status')!='village'):
            raise ValueError('Confirmed village presence required')
        site=state['entities'][who]['location_id']
        if action=='village_setup' and set(p)=={'player_id','action'}:
            initialize(profile,site)
        elif action=='village_anchor' and set(p)=={'player_id','action','site_id'} and p['site_id']==site:
            anchor(profile,site)
        else:raise ValueError('Invalid village anchor action')
    elif action=='village_step' and set(p)=={'player_id','action','milliseconds','input'}:
        from .pixel_locomotion import step as village_step
        if state['entities'][who]['location_id']==ARENA:raise ValueError('No village presence')
        busy=(any(item['payload'].get('__player_rest',{}).get('player_id')==who
                  or item['payload'].get('__player_forage',{}).get('player_id')==who
                  for item in state.get('scheduled',{}).values())
              or any(job['npc_id']==who and job['status']=='running' for job in state.get('production_jobs',{}).values()))
        village_step(profile,p['milliseconds'],dict(p['input']),busy=busy)
    elif action in ('step','explore_step') and set(p)=={'player_id','action','milliseconds','input'}:
        if state['entities'][who]['location_id']!=ARENA:raise ValueError('No arena presence')
        step(profile,p['milliseconds'],dict(p['input']),progression=action=='explore_step')
    elif action=='pause' and set(p)=={'player_id','action','paused'} and type(p['paused']) is bool:
        if 'combat' not in profile:raise ValueError('Missing encounter')
        profile['combat']['paused']=p['paused']
        if p['paused']:
            if 'sprinting' in profile['combat']:profile['combat']['sprinting']=False
            if 'locomotion' in profile:profile['locomotion']['sprinting']=False
    elif action=='leave' and set(p)=={'player_id','action'}:
        c=profile['combat']
        if state['entities'][who]['location_id']!=ARENA or c['status'] not in ('active','dead') or (c['status']=='active' and c['player']['x']>=150):raise ValueError('Return requires safe gate or death')
        c['status']='returning';c['guard']=False;c['shots']=[]
        if 'sprinting' in c:c['sprinting']=False
    elif action=='returned' and set(p)=={'player_id','action'}:
        c=profile['combat']
        if state['entities'][who]['location_id']!='farm' or c['status']!='returning':raise ValueError('Return has not arrived')
        if profile['vitals']['hp']['current']==0:profile['vitals']['hp']['current']=max(1,profile['vitals']['hp']['max']//2)
        c['status']='village';c['enemies']=[];c['effects']=[];c['guard']=False
        if 'sprinting' in c:c['sprinting']=False
    else:raise ValueError('Invalid combat event action')
    validate_record(profile['combat'])
