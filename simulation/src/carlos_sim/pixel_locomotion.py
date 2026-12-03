"""Authoritative village geometry/pose; abstract site journeys stay separate."""
from math import hypot,isfinite,ceil
from .pixel_sprint import move_with_sprint,regenerate_stamina
from .village_geometry import GEOMETRY

SITES={site['id']:site for site in GEOMETRY['sites']}
COLLISION=GEOMETRY['walk_collision']
TREE=COLLISION['tree']
OBSTACLES=([{'x':b['x'],'y':b['y'],'w':b['w'],'h':b['h'],'kind':'building'} for b in GEOMETRY['buildings']]
           +[{'x':x+TREE['dx'],'y':y+TREE['dy'],'w':TREE['w'],'h':TREE['h'],'kind':'tree'}
              for x,y in GEOMETRY['trees']]
           +GEOMETRY['extra_obstacles'])
IDLE={'mx':0,'my':0,'sprint':False}


def validate_input(value):
    if type(value) is not dict or set(value)!=set(IDLE):raise ValueError('Invalid village movement fields')
    if any(type(value[key]) not in (int,float) or not isfinite(value[key]) or abs(value[key])>1
           for key in ('mx','my')) or type(value['sprint']) is not bool:
        raise ValueError('Invalid village movement intent')
    return dict(value)


def stand(x,y,radius=COLLISION['radius']):
    return (all(type(v) in (int,float) and isfinite(v) for v in (x,y))
            and COLLISION['left']+radius<=x<=GEOMETRY['width']-COLLISION['right']-radius
            and COLLISION['top']+radius<=y<=GEOMETRY['height']-COLLISION['bottom']-radius
            and not any(x+radius>o['x'] and x-radius<o['x']+o['w']
                        and y+radius>o['y'] and y-radius<o['y']+o['h'] for o in OBSTACLES))


can_stand=stand


def move(p,dx,dy,distance):
    length=hypot(dx,dy)
    if not length or not distance:return
    count=max(1,ceil(distance/COLLISION['substep']))
    sx,sy=dx/length*distance/count,dy/length*distance/count
    for _ in range(count):
        if stand(p['x']+sx,p['y']):p['x']+=sx
        if stand(p['x'],p['y']+sy):p['y']+=sy
    p['x']=round(p['x'],3);p['y']=round(p['y'],3)


def initialize(profile,site):
    if 'locomotion' in profile:return
    if site not in SITES or 'combat' not in profile or profile['combat']['status']!='village':
        raise ValueError('Village character setup required')
    anchor=SITES[site]
    profile['locomotion']={'x':float(anchor['x']),'y':float(anchor['y']),
                           'clock':0,'spent_at':0,'regen_st':0,'sprinting':False}


def validate(profile):
    if 'locomotion' not in profile:return
    c=profile.get('combat');record=profile['locomotion']
    if (not c or set(record)!={'x','y','clock','spent_at','regen_st','sprinting'}
            or not stand(record['x'],record['y']) or type(record['sprinting']) is not bool
            or any(type(record[k]) is not int or record[k]<0 for k in ('clock','spent_at','regen_st'))
            or record['spent_at']>record['clock'] or record['regen_st']>=1000):
        raise ValueError('Invalid authoritative village locomotion')


def step(profile,milliseconds,buttons,*,busy=False):
    if type(milliseconds) is not int or not 1<=milliseconds<=100:
        raise ValueError('Village movement step must be 1..100ms')
    b=validate_input(buttons)
    c=profile.get('combat');p=profile.get('locomotion')
    if not p or not c or c['status']!='village' or c['paused']:
        raise ValueError('Village movement is not active')
    if profile['vitals']['hp']['current']<=0:raise ValueError('Living player required')
    p['clock']+=milliseconds
    if busy:b=IDLE
    speed=GEOMETRY['class_speeds'][c['class_id']]
    p['sprinting']=move_with_sprint(profile,p,p,b['mx'],b['my'],milliseconds,speed,move,
                                   requested=b['sprint'],permitted=not busy)
    if p['clock']-p['spent_at']>=500:
        from .pixel_progression import stats
        regenerate_stamina(profile,p,milliseconds,stats(profile,c['class_id'])['st_regen'],eligible=True)
    validate(profile)


def anchor(profile,site):
    if site not in SITES:raise ValueError('Unknown village anchor')
    initialize(profile,site)
    profile['locomotion'].update(x=float(SITES[site]['x']),y=float(SITES[site]['y']),sprinting=False)
