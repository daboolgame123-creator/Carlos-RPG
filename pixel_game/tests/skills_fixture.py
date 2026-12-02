"""Real, finite combat progression; no XP, mastery, points or pose grants."""
from math import hypot
from carlos_sim import DomainEvent
from carlos_sim.pixel_combat import IDLE
from engine_bridge import WORLD,PLAYER


def earn_points(s,*,all_monsters=False):
    serial=0
    def command(action,**data):
        nonlocal serial
        serial+=1;return s.control(dict(command_id=f'skills-real-{serial}',action=action,**data))
    def profile():return s.store.load(WORLD).rpg_profiles[PLAYER]
    def pulse(**data):s.combat.record('explore_step',milliseconds=100,input={**IDLE,**data})
    def walk_x(target):
        for _ in range(220):
            delta=target-profile()['combat']['player']['x']
            if abs(delta)<7:return
            pulse(mx=1 if delta>0 else -1)
        raise AssertionError('Real walk failed')
    def recover():
        for _ in range(150):
            delta=320-profile()['combat']['player']['y']
            if abs(delta)<7:break
            pulse(my=1 if delta>0 else -1)
        walk_x(100)
        for _ in range(80):pulse()
    def fight(ident,floor):
        for _ in range(300):
            c=profile()['combat'];enemy=next(e for e in c['enemies'] if e['id']==ident)
            if not enemy['hp']:return
            assert c['status']=='active'
            p=c['player'];close=hypot(enemy['x']-p['x'],enemy['y']-p['y'])<150
            evade=-1 if enemy['mode']=='windup' and p['y']>190 else 1 if p['y']<310 and enemy['mode']!='windup' else 0
            pulse(mx=-1 if close and p['x']>floor else 0,my=evade,attack=True,special=True,target_x=enemy['x'],target_y=enemy['y'])
        raise AssertionError('Real fight failed: '+ident)
    command('combat_class',class_id='ranger');command('equipment_setup')
    assert profile()['skills']['points']==0
    command('walk',site_id='farm');s.advance(100);command('combat_enter');s.advance(20);s.combat.pump(s.combat.last+1)
    walk_x(260);fight('slime',250);walk_x(520);fight('wolf',480);recover()
    if all_monsters:
        command('equipment_equip',item='ring-mail');walk_x(880);s.combat.record('ruins')
        walk_x(260);fight('stalker',250);recover();walk_x(520);fight('warden',500);recover()
    command('combat_leave');s.advance(20);s.combat.pump(s.combat.last+1)
    command('walk',site_id='market');s.advance(100)
    p=profile();assert p['level']==(3 if all_monsters else 2)
    assert p['skills']['points']==(4 if all_monsters else 2)
    assert p['development']['points']==(6 if all_monsters else 3)
    assert s.store.verify(WORLD).to_dict()==s.store.load(WORLD).to_dict()
    return s.combat.view()


def seed_survival_source(s):
    """Declared QA-only finite source, never imported by the runtime."""
    state=s.store.load(WORLD);assert state.time==0
    assert 'wild_food' not in state.resources['market']
    s.store.append(WORLD,'qa-finite-survival-source',state.revision,[
        DomainEvent('ResourceChanged',None,'Explicit finite PIXEL-09B QA source',0,
                    dict(owner_id='market',resource='wild_food',previous=None,current=20,source='initialization'))],bootstrap=True)
    s.store.snapshot(WORLD)
