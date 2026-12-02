"""Equipment is an RPG reducer rule, never a browser-owned inventory."""
from copy import deepcopy
import pytest
from carlos_sim.rpg_state import unknown_profile,validate_rpg_profile
from carlos_sim.pixel_combat import configure,enter,step,IDLE,CLASSES,project,initialize_progress
from carlos_sim import DomainEvent
from carlos_sim import pixel_equipment as gear
from carlos_sim import pixel_progression as growth


def profile(kind='warrior'):
    p=unknown_profile();configure(p,kind);initialize_progress(p);growth.enable(p);gear.enable(p)
    return p


def encounter(kind='warrior',item='training-sword',armor='scout-vest'):
    p=profile(kind)
    for enemy in gear.LOOT:gear.loot(p,enemy)  # Explicit isolated unit fixture.
    gear.equip(p,item);gear.equip(p,armor);enter(p)
    c=p['combat'];c['player'].update(x=455.,y=270.,ax=1.,ay=0.)
    c['enemies'][0].update(x=490.,y=270.,mode='windup',due=999999)
    c['enemies'][1].update(x=490.,y=290.,mode='windup',due=999999)
    return p


@pytest.mark.parametrize('kind',CLASSES)
@pytest.mark.parametrize('item',gear.STARTERS[:6])
def test_every_class_can_wield_every_family_with_real_cost_damage_and_cooldown(kind,item):
    p=encounter(kind,item);s=growth.stats(p,kind);c=p['combat'];resource=s['basic_resource']
    before=p['vitals'][resource]['current'];step(p,100,{**IDLE,'attack':True},progression=True)
    assert before-p['vitals'][resource]['current']==s['basic_cost']
    step(p,100,IDLE,progression=True)
    assert sum(e['max_hp']-e['hp'] for e in c['enemies'])>0
    assert c['cooldowns']['attack']==100+s['rate']
    validate_rpg_profile(p)


def test_six_actual_attack_shapes_and_projectile_behaviors_are_distinct():
    hits={};poses={}
    for item in gear.STARTERS[:6]:
        p=encounter(item=item);c=p['combat'];step(p,100,{**IDLE,'attack':True},progression=True)
        step(p,100,IDLE,progression=True)
        hits[item]=[e['hp']<e['max_hp'] for e in c['enemies']]
        poses[item]=c['enemies'][0]['x']
    assert hits['training-sword']==hits['woodland-axe']==hits['ash-staff']==[True,True]
    assert hits['trail-dagger']==hits['reed-spear']==hits['practice-bow']==[True,False]
    assert poses['woodland-axe']>poses['training-sword']
    p=encounter(item='reed-spear');p['combat']['enemies'][0]['x']=535.
    step(p,100,{**IDLE,'attack':True},progression=True)
    assert p['combat']['enemies'][0]['hp']<75
    p=encounter(item='trail-dagger');p['combat']['enemies'][0]['x']=535.
    step(p,100,{**IDLE,'attack':True},progression=True)
    assert p['combat']['enemies'][0]['hp']==75


def test_stats_mastery_and_mapping_order_are_authoritative_not_rarity_multipliers():
    warrior=profile();mage=profile('mage')
    gear.equip(warrior,'ash-staff');gear.equip(mage,'ash-staff')
    assert gear.effective(mage,'mage')['damage']>gear.effective(warrior,'warrior')['damage']
    before=gear.effective(warrior,'warrior')['damage']
    warrior['development']['combat']['warrior'].update(level=2,xp=0)
    assert gear.effective(warrior,'warrior')['damage']>before
    reordered=deepcopy(warrior)
    reordered['development']['allocated']=dict(sorted(reordered['development']['allocated'].items()))
    assert gear.effective(reordered,'warrior')==gear.effective(warrior,'warrior')
    gear.loot(warrior,'slime');gear.loot(warrior,'warden')
    gear.equip(warrior,'iron-sword');ordinary=gear.effective(warrior,'warrior')
    gear.equip(warrior,'dawn-blade');legendary=gear.effective(warrior,'warrior')
    assert legendary['damage']<ordinary['damage'] and legendary['reach']>ordinary['reach'] and legendary['interval']>ordinary['interval']
    assert {item['rarity'] for item in gear.ITEMS.values()}==set(gear.RARITIES)


def test_armor_reduces_real_damage_and_movement_and_changes_actual_dodge_window():
    damages=[];distances=[];dodges=[]
    for armor in ('scout-vest','ring-mail','gate-plate'):
        p=encounter('ranger',armor=armor);c=p['combat'];c['player'].update(x=490.,y=320.,ax=0.,ay=-1.)
        e=c['enemies'][0];e.update(x=490.,y=300.,due=100,tx=490.,ty=320.,heavy=False)
        step(p,100,{**IDLE,'mx':1},progression=True)
        damages.append(95-p['vitals']['hp']['current']);distances.append(c['player']['x']-490)
        q=encounter('ranger',armor=armor);step(q,100,{**IDLE,'utility':True},progression=True)
        dodges.append(q['combat']['dodge_until']-q['combat']['clock'])
    assert damages[0]>damages[1]>damages[2]>0
    assert distances[0]>distances[1]>distances[2]>0
    assert dodges==[340,300,220]


@pytest.mark.parametrize('kind',CLASSES)
def test_class_specials_remain_class_specific_with_foreign_weapons(kind):
    p=encounter(kind,'woodland-axe');c=p['combat'];step(p,100,{**IDLE,'special':True},progression=True)
    if kind=='warrior':assert any(e['kind']=='spin' for e in c['effects'])
    elif kind=='ranger':assert any(s['pierce'] for s in c['shots'])
    elif kind=='mage':assert any(e['kind']=='fire' for e in c['effects'])
    else:assert c['dash_until']>c['clock']


def test_removal_comparison_setup_and_class_switch_do_not_mint_or_heal():
    p=profile();before=deepcopy(p);view=gear.view(p)
    assert p==before and len(view['items'])==7
    assert all(row['source']=='beginning' for row in view['items'])
    p['vitals']['hp']['current']=70;cooldowns=deepcopy(p['combat']['cooldowns'])
    gear.remove(p,'weapon');assert gear.effective(p,'warrior')['family']=='unarmed'
    assert gear.effective(p,'warrior')['damage']<view['effective']['damage']
    gear.enable(p);assert 'weapon' not in p['equipment']
    assert p['vitals']['hp']['current']==70 and p['combat']['cooldowns']==cooldowns
    configure(p,'ranger');assert len(p['inventory'])==7 and 'weapon' not in p['equipment']
    assert p['vitals']['hp']['current']<=47
    validate_rpg_profile(p)


def test_ownership_safe_entry_travel_and_forged_fields_fail_without_mutation():
    p=profile()
    for item in ('gate-plate','__proto__',False,None):
        before=deepcopy(p)
        with pytest.raises(ValueError):gear.equip(p,item)
        assert p==before
    before=deepcopy(p)
    with pytest.raises(ValueError):gear.equip(p,'woodland-axe',traveling=True)
    assert p==before
    enter(p);p['combat']['player']['x']=250.;before=deepcopy(p)
    with pytest.raises(ValueError):gear.remove(p,'armor')
    assert p==before
    state={'rpg_profiles':{'carlos':p},'entities':{'carlos':{'location_id':'glade'}}}
    for payload in ({'item':'woodland-axe','damage':999},{'item':'woodland-axe','source':'beginning'}):
        event=DomainEvent('PlayerCombatAction','carlos','fixture',0,{'player_id':'carlos','action':'gear_equip',**payload})
        with pytest.raises(ValueError):project(state,event,authorized=True)
        assert p==before


def test_provenance_and_non_owned_slots_cannot_be_forged_in_snapshot():
    for mutate in (lambda p:p['armory']['sources'].update({'gate-plate':'beginning'}),
                   lambda p:p['inventory'].update({'gate-plate':1}),
                   lambda p:p['equipment'].update({'armor':'gate-plate'}),
                   lambda p:p['equipment'].update({'weapon':'scout-vest'}),
                   lambda p:p.update(armory=None),
                   lambda p:p['armory'].update(version=True)):
        p=profile();mutate(p)
        with pytest.raises(ValueError):validate_rpg_profile(p)


def test_real_kill_loot_is_exact_once_preserves_legacy_rewards_and_hp_practice_budget():
    p=encounter();p['inventory']={k:1 for k in gear.STARTERS};p['armory']['sources']={k:'beginning' for k in gear.STARTERS}
    c=p['combat'];wolf=c['enemies'][1];wolf.update(x=490.,y=270.,hp=1)
    step(p,100,{**IDLE,'attack':True},progression=True)
    assert p['inventory']['fang']==p['inventory']['ring-mail']==1
    assert p['armory']['sources']['fang']==p['armory']['sources']['ring-mail']=='loot:wolf'
    xp=p['xp_current'];bag=deepcopy(p['inventory']);practice=deepcopy(c['practice'])
    step(p,100,IDLE,progression=True)
    assert p['xp_current']==xp and p['inventory']==bag and c['practice']==practice
    validate_rpg_profile(p)
