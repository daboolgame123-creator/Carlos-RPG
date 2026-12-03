"""Actual movement/ST budgets, independent of renderer speed or world speed."""
from copy import deepcopy
import pytest
from carlos_sim.rpg_state import unknown_profile,validate_rpg_profile
from carlos_sim.pixel_combat import configure,enter,step as arena_step,IDLE as COMBAT_IDLE
from carlos_sim.pixel_locomotion import initialize,step as village_step,IDLE,GEOMETRY


def walker(kind='warrior',arena=False):
    profile=unknown_profile();configure(profile,kind)
    if arena:
        enter(profile);profile['combat']['enemies']=[]
    else:initialize(profile,'market')
    return profile


@pytest.mark.parametrize('kind',list(GEOMETRY['class_speeds']))
@pytest.mark.parametrize('arena',[False,True])
def test_one_second_sprint_is_45_percent_faster_for_every_class_and_costs_eight_actual_st(kind,arena):
    walk=walker(kind,arena);run=deepcopy(walk)
    tick=arena_step if arena else village_step
    idle=COMBAT_IDLE if arena else IDLE
    pose=lambda p:p['combat']['player'] if arena else p['locomotion']
    start=pose(walk)['y'];st=run['vitals']['st']['current']
    for _ in range(10):
        tick(walk,100,{**idle,'my':1})
        tick(run,100,{**idle,'my':1,'sprint':True})
    assert pose(run)['y']-start==pytest.approx((pose(walk)['y']-start)*1.45,abs=.011)
    assert run['vitals']['st']['current']==st-8
    assert run['combat']['sprint_debt']==0
    validate_rpg_profile(run)


@pytest.mark.parametrize('arena',[False,True])
def test_idle_and_solid_wall_never_spend_sprint_stamina(arena):
    p=walker(arena=arena)
    pose=p['combat']['player'] if arena else p['locomotion']
    if arena:pose.update(x=362.,y=230.)
    else:pose.update(x=480.,y=342.)
    tick=arena_step if arena else village_step;idle=COMBAT_IDLE if arena else IDLE
    start=deepcopy(pose);st=p['vitals']['st']['current']
    for _ in range(10):tick(p,100,{**idle,'sprint':True})
    for _ in range(10):tick(p,100,{**idle,'sprint':True,**({'mx':1} if arena else {'my':-1})})
    assert (pose['x'],pose['y'])==(start['x'],start['y'])
    assert p['vitals']['st']['current']==st
    assert p['combat']['sprint_debt']==0


def test_exhaustion_splits_last_affordable_sprint_then_walks_without_negative_st_or_free_fraction():
    p=walker();p['vitals']['st']['current']=1
    speed=GEOMETRY['class_speeds']['warrior'];start=p['locomotion']['y']
    village_step(p,100,{**IDLE,'my':1,'sprint':True})
    assert p['vitals']['st']['current']==1 and p['combat']['sprint_debt']==800
    village_step(p,100,{**IDLE,'my':1,'sprint':True})
    assert p['vitals']['st']['current']==0 and p['combat']['sprint_debt']==0
    assert p['locomotion']['y']-start==pytest.approx(speed*(.125*1.45+.075),abs=.002)
    previous=p['locomotion']['y']
    village_step(p,100,{**IDLE,'my':1,'sprint':True})
    assert p['locomotion']['y']-previous==pytest.approx(speed*.1,abs=.001)
    assert not p['locomotion']['sprinting']


def test_fractional_cost_survives_release_and_class_change_and_regenerates_after_existing_500ms_delay():
    p=walker();p['vitals']['st']['current']=90
    village_step(p,100,{**IDLE,'my':1,'sprint':True})
    assert p['combat']['sprint_debt']==800
    configure(p,'ranger')
    assert p['combat']['sprint_debt']==800
    before=p['vitals']['st']['current']
    for _ in range(4):village_step(p,100,IDLE)
    assert p['vitals']['st']['current']==before and p['combat']['sprint_debt']==800
    village_step(p,100,IDLE)
    assert p['combat']['sprint_debt']==0
    village_step(p,100,IDLE)
    assert p['vitals']['st']['current']>before
    validate_rpg_profile(p)


@pytest.mark.parametrize('kind',list(GEOMETRY['class_speeds']))
@pytest.mark.parametrize('button',['attack','special','utility'])
def test_sprint_never_stacks_with_attacks_block_dodge_or_abilities(kind,button):
    ordinary=walker(kind,True);ordinary['combat']['player'].update(x=220.,y=320.)
    shifted=deepcopy(ordinary)
    buttons={**COMBAT_IDLE,'mx':1,button:True}
    arena_step(ordinary,100,buttons)
    arena_step(shifted,100,{**buttons,'sprint':True})
    assert shifted['combat']['player']==ordinary['combat']['player']
    assert shifted['vitals']==ordinary['vitals']
    assert not shifted['combat'].get('sprinting',False)


@pytest.mark.parametrize('bad',[{'mx':True},{'my':float('nan')},{'mx':1.01},{'sprint':1},
                                {'milliseconds':10000},{'st':10000},{'x':1000},{'attack':True}])
def test_forged_village_input_rejected_before_any_profile_mutation(bad):
    p=walker();before=deepcopy(p)
    with pytest.raises(ValueError):village_step(p,100,{**IDLE,**bad})
    assert p==before


def test_invalid_step_pause_and_busy_activity_do_not_consume_or_move():
    p=walker();before=deepcopy(p)
    for milliseconds in (0,101,True,10000):
        with pytest.raises(ValueError):village_step(p,milliseconds,{**IDLE,'my':1,'sprint':True})
        assert p==before
    village_step(p,100,{**IDLE,'my':1,'sprint':True},busy=True)
    assert (p['locomotion']['x'],p['locomotion']['y'])==(480.,410.)
    assert p['vitals']==before['vitals']
    p['combat']['paused']=True;before=deepcopy(p)
    with pytest.raises(ValueError):village_step(p,100,{**IDLE,'my':1,'sprint':True})
    assert p==before
