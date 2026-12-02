"""Actual-hit wear, bounded finite repair, hostile inputs and save integrity."""
from copy import deepcopy
from hashlib import sha256
import pytest
from carlos_sim import WorldState, DomainEvent
from carlos_sim.rpg_state import validate_rpg_profile
from carlos_sim.pixel_combat import step, IDLE, project
from carlos_sim import pixel_equipment as gear, pixel_durability as d
from test_pixel08b_equipment import profile, encounter


def prepared(item='training-sword', condition=500):
    p=profile();d.enable(p);p['durability']['items'][item]=condition
    state=WorldState('repair-fixture').to_dict()
    state['entities']={'carlos':{'controller':'player','location_id':'market'},
                       'smith':{'controller':'npc','location_id':'market'}}
    state['locations']={'market':{},'home':{}}
    state['npcs']={'smith':{'role':'blacksmith'}}
    state['npc_routines']={'smith':dict(home_id='home',workplace_id='market',work_start=0,work_end=80000)}
    state['rpg_profiles']={'carlos':p}
    state['resources']={'carlos':dict(wood=5,iron_fitting=5,coin_copper=10),
                        'smith':dict(anvil=1,wood=5,iron_fitting=5,coin_copper=0)}
    state['equipment_repair_services']={'local':dict(smith_id='smith',site_id='market',unit_price=1)}
    return state,p


def payload(state,item='training-sword',method='self',service=None):
    q=d.quote(state,'carlos',item,method,service)
    return dict(player_id='carlos',action='repair',**{k:q[k] for k in
        ('item','method','service_id','expected_condition','expected_nonce')})


@pytest.mark.parametrize('item',gear.STARTERS[:6])
def test_six_families_wear_only_on_actual_hits_and_keep_progression(item):
    p=encounter(item=item);p['combat']['status']='village';d.enable(p);p['combat']['status']='active'
    before=dict(p['inventory'])
    step(p,100,{**IDLE,'attack':True},progression=True);step(p,100,IDLE,progression=True)
    assert p['durability']['items'][item]<1000
    assert p['development']['combat']['warrior']['xp']>0
    assert p['inventory']==before
    validate_rpg_profile(p)


def test_idle_miss_wall_and_class_spell_do_not_wear_held_weapon():
    for buttons in (IDLE,{**IDLE,'attack':True,'ax':-1},{**IDLE,'special':True}):
        p=encounter();p['combat']['status']='village';d.enable(p);p['combat']['status']='active'
        before=deepcopy(p['durability']);step(p,100,buttons,progression=True)
        assert p['durability']==before


@pytest.mark.parametrize('kind,utility,wear', [('warrior',False,3),('warrior',True,0),('ranger',True,0)])
def test_armor_wears_on_hp_impact_not_successful_block_or_dodge(kind,utility,wear):
    p=encounter(kind);p['combat']['status']='village';d.enable(p);p['combat']['status']='active'
    c=p['combat'];c['player'].update(x=490.,y=320.,ax=0.,ay=-1.)
    c['enemies'][0].update(x=490.,y=300.,due=100,tx=490.,ty=320.,heavy=False)
    step(p,100,{**IDLE,'ax':0,'ay':-1,'utility':utility},progression=True)
    assert p['durability']['items']['scout-vest']==1000-wear


def test_progressive_effects_zero_keeps_ownership_and_loot_does_not_reset_wear():
    p=profile();gear.loot(p,'warden');gear.loot(p,'slime');d.enable(p)
    gear.equip(p,'gate-plate');bag=deepcopy(p['inventory']);values=[];defense=[]
    for value in (1000,750,500,250,0):
        p['durability']['items']['training-sword']=value;p['durability']['items']['gate-plate']=value
        values.append(gear.effective(p,'warrior')['damage']);defense.append(gear.effective(p,'warrior')['defense'])
        validate_rpg_profile(p)
    assert all(a>b for a,b in zip(values,values[1:]))
    assert all(a>b for a,b in zip(defense,defense[1:]))
    assert gear.effective(p,'warrior')['family']=='unarmed'
    assert p['inventory']==bag and p['equipment']['weapon']=='training-sword'
    p['durability']['items']['iron-sword']=0;gear.loot(p,'slime')
    assert p['durability']['items']['iron-sword']==0
    gear.loot(p,'stalker');assert p['durability']['items']['watch-spear']==1000
    assert 'warden_seal' not in p['durability']['items']


@pytest.mark.parametrize('success',[True,False])
def test_self_roll_is_deterministic_consumes_once_on_either_outcome_and_mastery_matters(success):
    state,p=prepared();nonce=next(n for n in range(100) if
        (int.from_bytes(sha256(f"repair-fixture:carlos:{n}".encode()).digest()[:8],'big')%100<55)==success)
    # Isolated roll fixture; no user may set this counter through a command.
    p['durability']['nonce']=nonce
    before=deepcopy(state);request=payload(state);d.repair(state,'carlos',request)
    copy=deepcopy(before);d.repair(copy,'carlos',request);assert copy==state
    assert p['durability']['receipt']['success']==success
    assert p['durability']['items']['training-sword']==(750 if success else 500)
    assert state['resources']['carlos']['iron_fitting']==4
    assert state['resources']['carlos']['coin_copper']==10
    after=deepcopy(state)
    with pytest.raises(ValueError):d.repair(state,'carlos',request)
    assert state==after
    p['development']['combat']['warrior']['level']=10
    assert d.quote(state,'carlos','training-sword','self')['chance']==82


@pytest.mark.parametrize('value',[None,0,True,-1,2**31])
def test_unknown_missing_invalid_or_insufficient_materials_never_mint(value):
    state,p=prepared();state['resources']['carlos']['iron_fitting']=value
    before=deepcopy(state)
    with pytest.raises(ValueError):d.repair(state,'carlos',payload(state))
    assert state==before


def test_smith_guarantees_full_restore_real_transfer_material_consumption_and_proportional_price():
    fees=[]
    for condition in (999,800,799,0):
        state,p=prepared(condition=condition);request=payload(state,method='smith',service='local')
        fee=d.quote(state,'carlos','training-sword','smith','local')['fee'];fees.append(fee)
        d.repair(state,'carlos',request)
        assert p['durability']['items']['training-sword']==1000
        assert p['durability']['receipt']['success']
        assert sum(r['coin_copper'] for r in state['resources'].values())==10
        assert state['resources']['smith']['coin_copper']==fee
        assert state['resources']['smith']['iron_fitting']==5-fee
        assert state['resources']['carlos']['iron_fitting']==5
        validate_rpg_profile(p)
    assert fees==[1,1,2,5]


@pytest.mark.parametrize('fault',['no_service','away','busy','off_shift','no_anvil','no_stock','no_money','unknown_payee','no_routine','travel','dead','combat','reserved'])
def test_smith_unavailability_fails_atomically(fault):
    state,p=prepared()
    if fault=='no_service':state['equipment_repair_services'].clear()
    elif fault=='away':state['entities']['smith']['location_id']='home'
    elif fault=='busy':state['production_jobs']['job']={'npc_id':'smith','status':'running'}
    elif fault=='off_shift':state['time']=85000
    elif fault=='no_anvil':state['resources']['smith']['anvil']=0
    elif fault=='no_stock':state['resources']['smith']['iron_fitting']=0
    elif fault=='no_money':state['resources']['carlos']['coin_copper']=0
    elif fault=='unknown_payee':state['resources']['smith']['coin_copper']=None
    elif fault=='no_routine':state['npc_routines'].clear()
    elif fault=='travel':state['scheduled']['trip']={'payload':{'__player_travel':{'player_id':'carlos'}}}
    elif fault=='dead':p['vitals']['hp']['current']=0
    elif fault=='combat':p['combat']['status']='active'
    elif fault=='reserved':state['market_offers']['off']={'status':'open','stock_owner_id':'carlos','resource':'coin_copper','remaining':10}
    before=deepcopy(state)
    with pytest.raises(ValueError):d.repair(state,'carlos',payload(state,method='smith',service='local'))
    assert state==before


def test_unauthorized_event_forged_roll_stale_condition_and_bool_nonce_fail():
    state,p=prepared();request=payload(state)
    for data,authorized in ((request,False),({**request,'roll':0},True),
                            ({**request,'expected_condition':999},True),({**request,'expected_nonce':False},True)):
        before=deepcopy(state)
        with pytest.raises(ValueError):project(state,DomainEvent('PlayerCombatAction','carlos','test',0,data),authorized=authorized)
        assert state==before


@pytest.mark.parametrize('field,value',[('version',True),('nonce',-1),('items',{}),('receipt',{'fee':-1})])
def test_corrupt_condition_save_rejected(field,value):
    state,p=prepared();p['durability'][field]=value
    with pytest.raises(ValueError):validate_rpg_profile(p)


def test_setup_switch_remove_and_reads_never_restore_condition_or_heal():
    from carlos_sim.pixel_combat import configure
    state,p=prepared(condition=0);p['vitals']['hp']['current']=70
    bag=deepcopy(p['inventory'])
    project(state,DomainEvent('PlayerCombatAction','carlos','retry setup',0,
            {'player_id':'carlos','action':'gear_setup'}),authorized=True)
    assert p['durability']['items']['training-sword']==0 and p['vitals']['hp']['current']==70
    gear.remove(p,'weapon');gear.equip(p,'training-sword');configure(p,'mage')
    assert gear.effective(p,'mage')['family']=='unarmed' and p['inventory']==bag
    before=deepcopy(state);view=d.decorate(state,'carlos',gear.view(p))
    assert state==before
    view['items'][0]['condition']=999
    assert p['durability']['items']['training-sword']==0
    validate_rpg_profile(p)


def test_remote_service_is_not_exposed_and_payee_overflow_cannot_consume_material():
    state,p=prepared();state['equipment_repair_services']['local']['site_id']='home'
    view=d.decorate(state,'carlos',gear.view(p))
    assert all(q['service_id'] is None for row in view['items'] for q in row.get('repairs',[]) if q['method']=='smith')
    state['equipment_repair_services']['local']['site_id']='market'
    state['resources']['smith']['coin_copper']=2**31-1
    before=deepcopy(state)
    with pytest.raises(ValueError):d.repair(state,'carlos',payload(state,method='smith',service='local'))
    assert state==before


def test_actual_wolf_kill_registers_legacy_fang_condition_in_same_reward():
    from carlos_sim.pixel_combat import enter
    p=profile();d.enable(p);enter(p)
    c=p['combat'];c['player'].update(x=675.,y=440.,ax=1.,ay=0.)
    wolf=next(e for e in c['enemies'] if e['id']=='wolf')
    wolf.update(mode='windup',due=999999)
    for _ in range(40):
        step(p,100,{**IDLE,'attack':True},progression=True)
        validate_rpg_profile(p)
        if wolf['hp']==0:break
    assert wolf['hp']==0
    assert p['inventory']['fang']==1 and p['durability']['items']['fang']==1000
    assert p['armory']['sources']['fang']=='loot:wolf'
    assert p['inventory']['ring-mail']==1 and p['durability']['items']['ring-mail']==1000
    assert p['xp_current']==40 and p['development']['combat']['warrior']['level']==2
