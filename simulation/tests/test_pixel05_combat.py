"""Combat physics and timing exercise actual reducer functions, no JS damage."""
from copy import deepcopy
import pytest
from carlos_sim.rpg_state import unknown_profile,validate_rpg_profile
from carlos_sim.pixel_combat import configure,enter,step,IDLE,CLASSES,stand,clear

def fighter(kind='warrior'):
    p=unknown_profile();configure(p,kind);enter(p)
    p['combat']['player'].update(x=455.,y=270.,ax=1.,ay=0.)
    p['combat']['enemies']=p['combat']['enemies'][:1]
    return p

@pytest.mark.parametrize('kind',list(CLASSES))
def test_primary_damage_cost_and_cooldown_for_each_class(kind):
    p=fighter(kind);s=CLASSES[kind];v=p['vitals'];c=p['combat'];cash=v[s['resource']]['current']
    step(p,100,{**IDLE,'attack':True})
    assert c['enemies'][0]['hp']==75-s['damage']
    assert v[s['resource']]['current']==cash-s['cost']
    hp=c['enemies'][0]['hp'];step(p,100,{**IDLE,'attack':True})
    assert c['enemies'][0]['hp']==hp
    assert c['cooldowns']['attack']>c['clock']
    validate_rpg_profile(p)

@pytest.mark.parametrize('kind',list(CLASSES))
def test_special_has_cost_and_reuse_lock(kind):
    p=fighter(kind);s=CLASSES[kind];c=p['combat'];r=s['resource'];before=p['vitals'][r]['current']
    step(p,100,{**IDLE,'special':True});assert p['vitals'][r]['current']==before-s['special_cost']
    cd=c['cooldowns']['special'];step(p,100,{**IDLE,'special':True});assert c['cooldowns']['special']==cd
    assert p['vitals'][r]['current']==before-s['special_cost']

def attack_fixture(kind):
    p=fighter(kind);c=p['combat'];c['player'].update(x=490.,y=320.,ax=0.,ay=-1.)
    e=c['enemies'][0];e.update(x=490.,y=300.,mode='windup',due=100,tx=490.,ty=320.,heavy=False)
    return p

def test_facing_block_spends_activation_and_impact_stamina():
    p=attack_fixture('warrior');step(p,100,{**IDLE,'ax':0,'ay':-1,'utility':True})
    assert p['vitals']['hp']['current']==140;assert p['vitals']['st']['current']==78
    assert any(e['kind']=='block' for e in p['combat']['effects'])
    step(p,100,IDLE);assert p['combat']['cooldowns']['utility']==1000
    p=attack_fixture('warrior');p['vitals']['st']['current']=8
    step(p,100,{**IDLE,'ax':0,'ay':-1,'utility':True});assert p['vitals']['hp']['current']<140

def test_dodge_invulnerability_and_timing():
    p=attack_fixture('ranger');step(p,100,{**IDLE,'ax':0,'ay':-1,'utility':True})
    assert p['vitals']['hp']['current']==95 and p['combat']['dodge_until']==400
    assert p['vitals']['st']['current']==85
    q=attack_fixture('ranger');step(q,100,IDLE);assert q['vitals']['hp']['current']<95

def test_heal_cost_cap_and_stealth_ends_on_attack():
    p=fighter('mage');p['vitals']['hp']['current']=10;step(p,100,{**IDLE,'utility':True})
    assert p['vitals']['hp']['current']==45;assert p['vitals']['mp']['current']==95
    step(p,100,{**IDLE,'utility':True});assert p['vitals']['hp']['current']==45
    p=fighter('goblin');step(p,100,{**IDLE,'utility':True});assert p['combat']['stealth_until']==2600
    step(p,100,{**IDLE,'attack':True});assert p['combat']['stealth_until']==0

def test_walls_block_melee_projectile_dash_and_movement():
    for kind in CLASSES:
        p=fighter(kind);c=p['combat'];c['player'].update(x=352.,y=230.)
        c['enemies'][0].update(x=455.,y=230.,home_x=455.,home_y=230.)
        for _ in range(4):step(p,100,{**IDLE,'attack':True,'mx':1,'special':kind=='goblin'})
        assert c['player']['x']<=362.01 and stand(c['player']['x'],c['player']['y'])
        assert c['enemies'][0]['hp']==75
        assert not clear(c['player'],c['enemies'][0])

def test_piercing_arrow_hits_two_targets_once_and_has_finite_range():
    p=fighter('ranger');c=p['combat'];e=deepcopy(c['enemies'][0]);e.update(id='wolf',x=540.,home_x=540.,hp=100,max_hp=100,speed=68,damage=18);c['enemies'].append(e)
    step(p,100,{**IDLE,'special':True})
    for _ in range(4):step(p,100,IDLE)
    assert [e['hp'] for e in c['enemies']]==[39,64]
    for _ in range(12):step(p,100,IDLE)
    assert c['shots']==[] and [e['hp'] for e in c['enemies']]==[39,64]

def test_dash_sweeps_contact_and_monster_power_does_not_scale_with_level():
    p=fighter('goblin');p['level']=999;p['combat']['player'].update(x=490.,y=270.)
    step(p,100,{**IDLE,'special':True})
    assert p['combat']['enemies'][0]['hp']==45
    assert p['combat']['enemies'][0]['max_hp']==75

def test_telegraph_locked_target_can_be_avoided_and_monsters_return():
    p=attack_fixture('mage');e=p['combat']['enemies'][0];e.update(due=800,heavy=True)
    for _ in range(8):step(p,100,{**IDLE,'mx':1})
    assert p['vitals']['hp']['current']==75
    p['combat']['player'].update(x=100.,y=320.)
    step(p,100,IDLE);assert e['mode']=='return'

def test_regeneration_and_safe_zone_are_bounded_and_do_not_resurrect():
    p=fighter('mage');p['vitals']['st']['current']=p['vitals']['mp']['current']=0
    for _ in range(10):step(p,100,IDLE)
    assert 0<p['vitals']['st']['current']<=14 and 0<p['vitals']['mp']['current']<=8
    p['combat']['player'].update(x=100.,y=320.);p['vitals']['hp']['current']=65
    for _ in range(20):step(p,100,IDLE)
    assert p['vitals']['hp']['current']==75
    p=attack_fixture('mage');p['vitals']['hp']['current']=1;step(p,100,IDLE)
    assert p['combat']['status']=='dead'
    with pytest.raises(ValueError):step(p,100,{**IDLE,'utility':True})

@pytest.mark.parametrize('bad',[{'mx':float('nan')},{'my':2},{'attack':1},{'damage':999},{'ax':True}])
def test_invalid_input_is_rejected_before_any_mutation(bad):
    p=fighter();before=deepcopy(p)
    with pytest.raises(ValueError):step(p,100,{**IDLE,**bad})
    assert p==before

def test_class_switch_conserves_fraction_and_cooldown_debt():
    p=fighter();p['combat']['status']='village';p['vitals']['hp']['current']=70;p['combat']['cooldowns']['special']=4500
    configure(p,'mage');assert p['vitals']['hp']['current']==37 and p['vitals']['mp']['current']==0
    assert min(p['combat']['cooldowns'].values())==4500
    p['combat']['status']='active'
    with pytest.raises(ValueError):configure(p,'warrior')
