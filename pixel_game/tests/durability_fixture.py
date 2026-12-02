"""Explicit finite QA world extension; never imported by the game runtime.

No pose/condition/XP injections: damage still comes from recorded actual combat.
"""
from carlos_sim import DomainEvent
from engine_bridge import WORLD, PLAYER


def seed_repair_fixture(session):
    state=session.store.load(WORLD)
    assert state.time==0 and 'durability' not in state.rpg_profiles[PLAYER]
    site=state.entities[PLAYER]['location_id']
    assert site!='home'
    def event(kind,**data):
        return DomainEvent(kind,None,'Explicit isolated finite PIXEL-08C QA genesis',0,data)
    events=[event('EntityCreated',id='qa-smith',name='QA blacksmith',location_id=site,controller='npc'),
            event('NPCConfigured',npc_id='qa-smith',role='blacksmith',
                  needs={'hunger':10,'fatigue':0,'safety':0},goals={'earn':10,'explore':10,'survive':30}),
            event('NPCRoutineConfigured',npc_id='qa-smith',home_id='home',workplace_id=site,work_start=0,work_end=86399)]
    for owner,stock in ((PLAYER,{'wood':3,'iron_fitting':3}),
                        ('qa-smith',{'wood':3,'iron_fitting':3,'anvil':1,'coin_copper':0,
                                     'labor_units':0,'investigation_attempts':0,'food':2})):
        for resource,amount in stock.items():
            events.append(event('ResourceChanged',owner_id=owner,resource=resource,previous=None,current=amount,source='initialization'))
    events.append(event('EquipmentRepairServiceConfigured',id='qa-forge',smith_id='qa-smith',site_id=site,unit_price=1))
    session.store.append(WORLD,'qa-finite-repair-genesis',state.revision,events,bootstrap=True)
    session.store.snapshot(WORLD)


def battle_and_return(session):
    """Real travel, movement, bow hit and return through existing engine APIs."""
    from carlos_sim.pixel_combat import IDLE
    serial=0
    def command(action,**data):
        nonlocal serial
        serial+=1;return session.control(dict(action=action,command_id=f'08c-battle-{serial}',**data))
    command('combat_class',class_id='warrior');command('equipment_setup')
    command('equipment_equip',item='practice-bow')
    command('walk',site_id='farm');session.advance(100);command('combat_enter');session.advance(20)
    session.combat.pump(session.combat.last+1)
    for _ in range(18):session.combat.record('explore_step',milliseconds=100,input={**IDLE,'mx':1})
    for _ in range(90):
        view=session.combat.view()
        if next(row['condition'] for row in view['gear']['items'] if row['id']=='practice-bow')<1000:break
        enemy=view['combat']['enemies'][0]
        session.combat.record('explore_step',milliseconds=100,input={**IDLE,'attack':True,'target_x':enemy['x'],'target_y':enemy['y']})
    else:raise AssertionError('No actual bow hit')
    for _ in range(100):
        view=session.combat.view()
        if next(r['condition'] for r in view['gear']['items'] if r['id']=='scout-vest')<1000:break
        session.combat.record('explore_step',milliseconds=100,input={**IDLE,'mx':1 if view['combat']['player']['x']<455 else 0})
    else:raise AssertionError('No actual armor impact')
    for _ in range(40):
        c=session.combat.view()['combat']
        if c['player']['x']<110:break
        session.combat.record('explore_step',milliseconds=100,input={**IDLE,'mx':-1})
    command('combat_leave');session.advance(20);session.combat.pump(session.combat.last+1)
    command('walk',site_id='market');session.advance(100)
    assert session.store.load(WORLD).entities[PLAYER]['location_id']=='market'
    return session.combat.view()
