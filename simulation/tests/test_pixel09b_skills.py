"""Each purchasable skill changes a real reducer result, with hostile cases."""
from copy import deepcopy
from hashlib import sha256
import pytest
from carlos_sim import DomainEvent
from carlos_sim import pixel_skills as sk, pixel_equipment as gear, pixel_durability as wear
from carlos_sim.pixel_combat import CLASSES, IDLE, enter, step, project, configure
from carlos_sim.pixel_progression import BAKER_RECIPE,baking_completed,stats
from carlos_sim.rpg_state import validate_rpg_profile
from carlos_sim.player_foraging import complete_player_forage,forage_seconds,validate_player_forage_schedules
from carlos_sim.player_needs import apply_player_meal
from test_pixel08c_durability import prepared
from test_pixel08b_equipment import profile


def fixture(kind='warrior',level=6):
    state,_=prepared();p=profile(kind);wear.enable(p)
    # Explicit isolated unit fixture, never a player command or game grant.
    p['level']=level;p['development']['points']=(level-1)*3;sk.enable(p)
    state['rpg_profiles']['carlos']=p
    state['production_recipes'][BAKER_RECIPE]={}
    state['player_needs']['carlos']=dict(hunger=70,fatigue=0,hunger_seconds=0,fatigue_seconds=0)
    return state,p


def acquire(state,ident):
    p=state['rpg_profiles']['carlos'];spent=sum(sk.CATALOG[i]['cost'] for i in p['skills']['acquired'])
    sk.acquire(state,'carlos',ident,spent)


def target(p):
    enter(p);p['combat']['player'].update(x=455.,y=270.,ax=1.,ay=0.)
    p['combat']['enemies'][0].update(x=490.,y=270.,mode='windup',due=999999)


@pytest.mark.parametrize('kind',CLASSES)
@pytest.mark.parametrize('item',gear.STARTERS[:6])
def test_arms_increases_actual_primary_damage_for_all_classes_and_six_families(kind,item):
    base,p=fixture(kind);gear.equip(p,item);learned=deepcopy(base);acquire(learned,'arms')
    a=base['rpg_profiles']['carlos'];b=learned['rpg_profiles']['carlos']
    for actor in (a,b):
        target(actor);step(actor,100,{**IDLE,'attack':True},progression=True);step(actor,100,IDLE,progression=True)
        validate_rpg_profile(actor)
    assert b['combat']['enemies'][0]['hp']<a['combat']['enemies'][0]['hp']
    assert a['development']['points']==b['development']['points']==15
    assert b['skills']['points']==9


def test_arms_does_not_invent_extra_unarmed_or_class_special_damage():
    base,p=fixture();other=deepcopy(base);acquire(other,'arms');q=other['rpg_profiles']['carlos']
    for actor in (p,q):
        gear.remove(actor,'weapon');target(actor)
        step(actor,100,{**IDLE,'special':True},progression=True)
    assert p['combat']['enemies'][0]['hp']==q['combat']['enemies'][0]['hp']
    assert gear.effective(p,'warrior')['damage']==gear.effective(q,'warrior')['damage']


@pytest.mark.parametrize('ident,kind,expected', [('dodge','ranger',3),('guard','warrior',4)])
def test_class_defense_skills_change_actual_stamina_debit_and_keep_ability(ident,kind,expected):
    state,p=fixture(kind);p['development']['combat']['warrior']['level']=3
    acquired=deepcopy(state);acquire(acquired,'arms');acquire(acquired,ident)
    q=acquired['rpg_profiles']['carlos']
    for actor in (p,q):
        enter(actor);c=actor['combat'];c['player'].update(x=490.,y=320.,ax=0.,ay=-1.)
        c['enemies'][0].update(x=490.,y=300.,due=100,tx=490.,ty=320.,heavy=False,mode='windup')
        step(actor,100,{**IDLE,'ax':0,'ay':-1,'utility':True},progression=True)
    assert q['vitals']['st']['current']-p['vitals']['st']['current']==expected
    assert p['vitals']['hp']==q['vitals']['hp']
    if kind=='ranger':assert p['combat']['dodge_until']==q['combat']['dodge_until']>100
    else:assert all(any(e['kind']=='block' for e in actor['combat']['effects']) for actor in (p,q))
    q['combat']['status']='village';configure(q,'mage');validate_rpg_profile(q)
    assert stats(q,'mage')['utility_cost']==CLASSES['mage']['utility_cost']


def test_tools_bonuses_only_the_real_baking_completion_hook_and_not_goods_or_money():
    a,p=fixture();b=deepcopy(a);acquire(b,'tools');stock=deepcopy(a['resources'])
    for state in (a,b):baking_completed(state,{'npc_id':'carlos','recipe_id':BAKER_RECIPE})
    assert p['development']['baker']['xp']==20
    assert b['rpg_profiles']['carlos']['development']['baker']['xp']==25
    assert a['resources']==b['resources']==stock
    before=deepcopy(b)
    baking_completed(b,{'npc_id':'smith','recipe_id':BAKER_RECIPE})
    baking_completed(b,{'npc_id':'carlos','recipe_id':'unimplemented-sword'})
    assert b==before


def test_maintenance_changes_real_hit_wear_and_actual_repair_roll_without_free_material():
    a,p=fixture();p['development']['baker'].update(level=3,xp=0)
    b=deepcopy(a);acquire(b,'tools');acquire(b,'repair');q=b['rpg_profiles']['carlos']
    for actor in (p,q):
        target(actor);step(actor,100,{**IDLE,'attack':True},progression=True)
    assert p['durability']['items']['training-sword']==998
    assert q['durability']['items']['training-sword']==999
    for actor in (p,q):
        actor['combat']['player'].update(x=490.,y=320.,ax=0.,ay=-1.)
        actor['combat']['enemies'][0].update(x=490.,y=300.,due=200,tx=490.,ty=320.,mode='windup',heavy=False)
        step(actor,100,IDLE,progression=True)
        actor['combat']['status']='village'
        actor['durability']['items']['training-sword']=500
    assert p['durability']['items']['scout-vest']==997
    assert q['durability']['items']['scout-vest']==998
    world=next('roll-'+str(n) for n in range(1000) if 55<=int.from_bytes(sha256(f'roll-{n}:carlos:0'.encode()).digest()[:8],'big')%100<65)
    for state in (a,b):
        state['world_id']=world
        wear.repair(state,'carlos',dict(player_id='carlos',action='repair',item='training-sword',method='self',service_id=None,expected_condition=500,expected_nonce=0))
    assert not p['durability']['receipt']['success'] and q['durability']['receipt']['success']
    assert p['durability']['items']['training-sword']==500 and q['durability']['items']['training-sword']==750
    assert a['resources']['carlos']['iron_fitting']==b['resources']['carlos']['iron_fitting']==4
    assert a['resources']['carlos']['coin_copper']==b['resources']['carlos']['coin_copper']==10
    validate_rpg_profile(q)


def forage(state,due,now,stock=1):
    state['resources'].setdefault('market',{})['wild_food']=stock
    state['resources']['carlos']['food']=0
    data=dict(player_id='carlos',site_id='market',started_at=0)
    state['scheduled']={'player-forage:carlos:unit':dict(due=due,order=1,kind='signal',interrupt=False,payload={'__player_forage':data})}
    state['time']=now;state['next_schedule_order']=2
    return data


def test_gather_changes_actual_due_time_and_only_successful_finite_transfer_trains_survival():
    state,p=fixture();acquire(state,'gather')
    assert forage_seconds(state,'carlos')==48
    data=forage(state,48,47)
    validate_player_forage_schedules(state)
    before=deepcopy(state)
    with pytest.raises(ValueError):complete_player_forage(state,'player-forage:carlos:unit',data,47)
    assert state==before
    state['time']=48;complete_player_forage(state,'player-forage:carlos:unit',data,48)
    assert state['resources']['market']['wild_food']==0 and state['resources']['carlos']['food']==1
    assert p['skills']['survival']=={'level':1,'xp':1}
    empty=deepcopy(state);before=deepcopy(empty['rpg_profiles'])
    complete_player_forage(empty,'player-forage:carlos:unit',data,48)
    assert empty['rpg_profiles']==before and empty['resources']['carlos']['food']==1


def test_rations_applies_only_to_meal_relief_preserves_world_balances_and_is_not_a_food_grant():
    a,p=fixture();p['skills']['survival'].update(level=3,xp=0)
    b=deepcopy(a);acquire(b,'gather');acquire(b,'rations')
    stock=deepcopy(a['resources'])
    apply_player_meal(a,'carlos');apply_player_meal(b,'carlos')
    assert a['player_needs']['carlos']['hunger']==35
    assert b['player_needs']['carlos']['hunger']==28
    assert a['resources']==b['resources']==stock


def test_gather_has_a_real_meal_effect_without_creating_wild_food_sources():
    a,p=fixture();b=deepcopy(a);acquire(b,'gather')
    apply_player_meal(a,'carlos');apply_player_meal(b,'carlos')
    assert a['player_needs']['carlos']['hunger']==35
    assert b['player_needs']['carlos']['hunger']==32
    assert 'wild_food' not in b['resources'].get('market',{})
    assert p['skills']['survival']==b['rpg_profiles']['carlos']['skills']['survival']=={'level':1,'xp':1}


@pytest.mark.parametrize('ident',[i for i,s in sk.CATALOG.items() if s['system']])
def test_unimplemented_nodes_never_consume_even_ample_real_budget(ident):
    state,p=fixture();before=deepcopy(state)
    with pytest.raises(ValueError):acquire(state,ident)
    assert state==before and sk.view(state,'carlos')['items'][list(sk.CATALOG).index(ident)]['status']=='locked'


@pytest.mark.parametrize('fault',['zero_points','prerequisite','mastery','class','travel','foraging','production','dead','duplicate','stale','bool','float','unknown','actor'])
def test_bad_acquisition_is_rejected_without_mutation(fault):
    state,p=fixture(level=1 if fault=='zero_points' else 6);ident='arms';spent=0;authorized=True;actor='carlos'
    if fault=='prerequisite':ident='repair'
    elif fault=='mastery':acquire(state,'arms');ident='guard';spent=1
    elif fault=='class':acquire(state,'arms');ident='dodge';spent=1
    elif fault=='travel':state['scheduled']['trip']={'payload':{'__player_travel':{'player_id':'carlos'}}}
    elif fault=='foraging':state['scheduled']['forage']={'payload':{'__player_forage':{'player_id':'carlos'}}}
    elif fault=='production':state['production_jobs']['job']={'npc_id':'carlos','status':'running'}
    elif fault=='dead':p['vitals']['hp']['current']=0
    elif fault=='duplicate':acquire(state,'arms');spent=1
    elif fault=='stale':spent=99
    elif fault=='bool':spent=False
    elif fault=='float':spent=0.0
    elif fault=='unknown':ident='grant-masteries'
    elif fault=='actor':actor='smith'
    before=deepcopy(state)
    event=DomainEvent('PlayerCombatAction',actor,'hostile',0,dict(player_id='carlos',action='skill_acquire',skill_id=ident,expected_spent=spent))
    with pytest.raises(ValueError):project(state,event,authorized=authorized)
    assert state==before


@pytest.mark.parametrize('field,value',[('version',True),('points',7),('points',-1),('points',False),('acquired',['arms','arms']),('acquired',['forge']),('survival',{'level':5,'xp':99})])
def test_corrupt_or_prototype_budgets_and_mastery_are_not_accepted_as_saves(field,value):
    state,p=fixture();p['skills'][field]=value
    with pytest.raises(ValueError):validate_rpg_profile(p)


def test_setup_zero_points_budget_independence_multi_level_credit_and_readonly_tree():
    state,p=fixture(level=1);assert p['skills']['points']==0 and p['skills']['acquired']==[]
    before=deepcopy(state);view=sk.view(state,'carlos');view['items'][0]['requires'].append('forge');view['survival']['level']=10
    assert state==before
    p['level']=3;p['development']['points']=6;sk.level_gained(p);sk.level_gained(p)
    assert p['skills']['points']==4
    acquire(state,'arms');assert p['skills']['points']==3 and p['development']['points']==6
    sk.enable(p);assert p['skills']['points']==3
    configure(p,'mage');assert p['skills']['points']==3 and sk.has(p,'arms')
    validate_rpg_profile(p)
