"""Real eight-NPC recurring crops, physical water, paid work and food ownership."""
import json
import sys
from pathlib import Path

import pytest

sys.path.insert(0, str(Path(__file__).resolve().parents[1]/'scenarios'/'test_village'))
from play_recurring_crops import (WORLD, FIELD, WELL, BAKERY, FARMER, BAKER, PLAYER,
                                  COPPER, create_session, engine)
from carlos_sim import DomainEvent, SQLiteEventStore, TimeEngine
from carlos_sim.store import InvalidEvent


def advance(db, gateway, target, step=300):
    s = db.load(WORLD)
    while s.time < target:
        gateway.wait(min(step, target-s.time), command_id=f'wait-{s.time}-{target}', expected_revision=s.revision)
        s = db.load(WORLD)
        db.snapshot(WORLD)
    return s


def jobs(s, recipe):
    return [j for j in s.production_jobs.values() if j['recipe_id'] == recipe and j['status']=='completed']


def test_real_eight_npc_water_crop_bread_cycles(tmp_path):
    with SQLiteEventStore(tmp_path/'cycles.sqlite') as db:
        clock = TimeEngine(db);g = create_session(db, clock)
        try:
            opening = db.load(WORLD)
            s = advance(db, g, 2400)
            trace = {k: len(jobs(s,k)) for k in ('amina-plant','amina-harvest','suhail-bread')}
            print('RECURRING_CROPS',trace,'water',dict(s.farm_plots[FIELD]['water_access']),
                  'stocks',{who:dict(s.resources[who]) for who in (FIELD, BAKERY, BAKER)}, flush=True)
            assert len(s.npcs)==8
            assert len(jobs(s,'amina-harvest')) >= 2, trace
            assert len(jobs(s,'suhail-bread')) >= 2, trace
            assert sum(r.get('coin_copper',0) for r in s.resources.values())==COPPER
            a=s.farm_plots[FIELD]['water_access']
            assert a['drawn']==a['delivered']+s.resources[FARMER]['water']
            assert a['delivered']==s.resources[FIELD]['water']+s.farm_plots[FIELD]['started']
            assert s.resources[WELL]['water']==0
            assert s.resources[PLAYER]==opening.resources[PLAYER]
            assert s.entities[PLAYER]==opening.entities[PLAYER]
            bread=jobs(s,'suhail-bread')
            assert sum(s.resources[o].get('food',0) for o in s.resources)+sum(m['quantity'] for m in s.consumptions.values())==4+2*len(bread)
            assert all(j['finished_at']-j['started_at']==90 for j in bread)
            assert all(j['work_wage']['amount']==1 for j in bread)
            assert sum(t['quantity'] for t in s.market_trades.values() if t['resource']=='food') == 6
            assert sum(m['quantity'] for m in s.consumptions.values()) == 6
            for trip in s.travels.values():
                road=s.routes[trip['route_id']]
                assert {trip['origin'],trip['destination']}=={road['a'],road['b']}
                assert trip['due']-trip['start']==road['seconds']
            assert all(j['started_at'] >= (n+1)*600 for n,j in enumerate(sorted(jobs(s,'amina-harvest'),key=lambda j:j['started_at'])))
            assert db.verify(WORLD).to_dict()==s.to_dict()
        finally:clock.close_session(WORLD)


def ledger(db):
    return tuple(db.db.execute('SELECT seq,command_id,payload,hash FROM events WHERE world_id=? ORDER BY seq',(WORLD,)))


def test_chunking_and_snapshot_reopen_preserve_causal_cycles(tmp_path):
    states=[]
    for n, step in enumerate((100,300)):
        path=tmp_path/f'chunk-{n}.sqlite'
        with SQLiteEventStore(path) as db:
            c=TimeEngine(db);g=create_session(db,c)
            s=advance(db,g,1200,step)
            db.snapshot(WORLD);saved=ledger(db)
            c.close_session(WORLD)
        with SQLiteEventStore(path) as db:
            assert ledger(db)==saved
            c=TimeEngine(db);c.open_session(WORLD)
            from carlos_sim import PlayerGateway
            g=PlayerGateway(db,c,world_id=WORLD,player_id=PLAYER,engine=engine(db,c))
            s=advance(db,g,2400,step)
            assert db.verify(WORLD).to_dict()==s.to_dict()
            assert db.db.execute('PRAGMA integrity_check').fetchone()==('ok',)
            states.append(s.to_dict());c.close_session(WORLD)
    # Caller command ids/boundaries are not simulation state.
    # Extra player wait boundaries add TimeAdvanced events/revisions only.
    for state in states:
        state.pop('revision')
    assert states[0]==states[1]


@pytest.mark.parametrize('enabled', [False,True])
def test_finite_dry_source_is_not_refilled_and_default_mode_is_unchanged(tmp_path,enabled):
    with SQLiteEventStore(tmp_path/'dry.sqlite') as db:
        c=TimeEngine(db);g=create_session(db,c,recurring=enabled,unlimited=False,water=0)
        s=advance(db,g,300)
        a=s.farm_plots[FIELD]['water_access']
        assert a['drawn']==a['delivered']==0
        assert s.resources[WELL]['water']==s.resources[FIELD]['water']==s.resources[FARMER]['water']==0
        assert len(jobs(s,'amina-plant'))==0
        assert a['retry_after']>s.time if enabled else a['phase']=='idle'
        assert db.verify(WORLD).to_dict()==s.to_dict();c.close_session(WORLD)


def test_finite_source_collection_debits_real_source(tmp_path):
    with SQLiteEventStore(tmp_path/'finite.sqlite') as db:
        c=TimeEngine(db);g=create_session(db,c,unlimited=False,water=1)
        s=advance(db,g,1200)
        a=s.farm_plots[FIELD]['water_access']
        assert a['drawn']==a['delivered']==len(jobs(s,'amina-harvest'))==1
        assert s.resources[WELL]['water']==0
        assert len(jobs(s,'amina-plant'))==1
        assert db.verify(WORLD).to_dict()==s.to_dict();c.close_session(WORLD)


@pytest.mark.parametrize('kind,actor,authorized',[
    ('FarmWaterTripStarted',BAKER,True),('FarmWaterCollected',FARMER,True),
    ('FarmWaterDelivered',FARMER,True),('FarmWaterTripStarted',FARMER,False)])
def test_forged_or_unauthorized_water_events_leave_everything_unchanged(tmp_path,kind,actor,authorized):
    with SQLiteEventStore(tmp_path/'forged.sqlite') as db:
        c=TimeEngine(db);create_session(db,c)
        before=db.load(WORLD)
        with pytest.raises(InvalidEvent):
            db.append(WORLD,'forged',before.revision,[DomainEvent(kind,actor,'forgery',0,{'site_id':FIELD})],
                      agriculture_authorized=authorized)
        assert db.verify(WORLD).to_dict()==before.to_dict();c.close_session(WORLD)


def test_water_trip_stays_recorded_while_in_transit_and_cannot_collect_twice(tmp_path):
    with SQLiteEventStore(tmp_path/'transit.sqlite') as db:
        c=TimeEngine(db);g=create_session(db,c)
        s=advance(db,g,5)
        assert s.farm_plots[FIELD]['water_access']['phase']=='collect'
        db.snapshot(WORLD)
        with pytest.raises(InvalidEvent):
            db.append(WORLD,'remote',s.revision,[DomainEvent('FarmWaterCollected',FARMER,'not arrived',s.time,{'site_id':FIELD})],agriculture_authorized=True)
        s=advance(db,g,15)
        assert s.farm_plots[FIELD]['water_access']['phase']=='deliver'
        assert s.resources[FARMER]['water']==1
        with pytest.raises(InvalidEvent):
            db.append(WORLD,'duplicate',s.revision,[DomainEvent('FarmWaterCollected',FARMER,'duplicate',s.time,{'site_id':FIELD})],agriculture_authorized=True)
        assert db.verify(WORLD).to_dict()==s.to_dict();c.close_session(WORLD)


def test_empty_employer_cash_does_not_create_wages(tmp_path):
    with SQLiteEventStore(tmp_path/'unfunded.sqlite') as db:
        c=TimeEngine(db);g=create_session(db,c,field_cash=0,bakery_cash=0,baker_cash=0)
        s=advance(db,g,1200)
        assert all('work_wage' not in j for j in s.production_jobs.values())
        assert s.resources[FARMER]['coin_copper']==s.resources[BAKER]['coin_copper']==0
        assert sum(r.get('coin_copper',0) for r in s.resources.values())==14
        assert db.verify(WORLD).to_dict()==s.to_dict();c.close_session(WORLD)


def test_ae_opt_in_preserves_cash_and_legacy_profiles(tmp_path):
    from play_village_local import create_session as create_ae
    from play_physical_supply import WORLD as AE
    snapshots=[]
    for enabled in (False,True):
        with SQLiteEventStore(tmp_path/f'ae-{enabled}.sqlite') as db:
            c=TimeEngine(db);g=create_ae(db,c,career_bread_autonomy=True,recurring_crop_cycle=enabled)
            s=db.verify(AE);snapshots.append(s)
            assert sum(r.get('coin_copper',0) for r in s.resources.values())==60
            assert g.engine.recurring_crops_enabled is enabled
            assert ('water_access' in s.farm_plots['ridge_field']) is enabled
            c.close_session(AE)
    assert snapshots[0].production_recipes==snapshots[1].production_recipes
    for owner in snapshots[0].resources:
        assert snapshots[0].resources[owner].get('coin_copper')==snapshots[1].resources[owner].get('coin_copper')
    with SQLiteEventStore(tmp_path/'bad-options.sqlite') as db:
        c=TimeEngine(db)
        for kwargs in ({'recurring_crop_cycle':1},{'recurring_crop_cycle':True}):
            with pytest.raises(ValueError):create_ae(db,c,**kwargs)
        assert db.db.execute('SELECT count(*) FROM worlds').fetchone()==(0,)


@pytest.mark.parametrize('mutation',[
    {'source_id':FIELD}, {'source_id':'hidden-well'}, {'worker_id':BAKER}, {'unlimited':1},
])
def test_water_permission_cannot_be_forged_at_genesis(tmp_path,monkeypatch,mutation):
    from dataclasses import replace
    with SQLiteEventStore(tmp_path/'grant.sqlite') as db:
        original=db.append
        def changed(world,command,revision,events,**kwargs):
            events=[replace(e,data={**e.data,**mutation}) if e.event_type=='FarmWaterAccessConfigured' else e for e in events]
            return original(world,command,revision,events,**kwargs)
        monkeypatch.setattr(db,'append',changed)
        with pytest.raises(InvalidEvent):create_session(db,TimeEngine(db))
        assert db.load(WORLD).revision==0


@pytest.mark.parametrize('needs',[{'fatigue':80},{'safety':80}])
def test_unsafe_or_tired_farmer_chooses_no_water_trip(tmp_path,monkeypatch,needs):
    from dataclasses import replace
    with SQLiteEventStore(tmp_path/'pause.sqlite') as db:
        original=db.append
        def changed(world,command,revision,events,**kwargs):
            events=[replace(e,data={**e.data,'needs':{**e.data['needs'],**needs}})
                    if e.event_type=='NPCConfigured' and e.data['npc_id']==FARMER else e for e in events]
            return original(world,command,revision,events,**kwargs)
        monkeypatch.setattr(db,'append',changed)
        c=TimeEngine(db);g=create_session(db,c)
        s=advance(db,g,1)
        assert s.farm_plots[FIELD]['water_access']['phase']=='idle'
        assert not any(t['npc_id']==FARMER for t in s.travels.values())
        assert s.resources[FARMER]['water']==0
        assert db.verify(WORLD).to_dict()==s.to_dict();c.close_session(WORLD)


def test_actual_carried_water_survives_close_and_reopen(tmp_path):
    from carlos_sim import PlayerGateway
    path=tmp_path/'carried.sqlite'
    with SQLiteEventStore(path) as db:
        c=TimeEngine(db);g=create_session(db,c)
        s=advance(db,g,15);saved=s.to_dict();db.snapshot(WORLD)
        assert s.resources[FARMER]['water']==1
        c.close_session(WORLD)
    with SQLiteEventStore(path) as db:
        assert db.verify(WORLD).to_dict()==saved
        c=TimeEngine(db);c.open_session(WORLD)
        g=PlayerGateway(db,c,world_id=WORLD,player_id=PLAYER,engine=engine(db,c))
        s=advance(db,g,25)
        assert s.farm_plots[FIELD]['water_access']['delivered']==1
        assert s.resources[FARMER]['water']==0
        assert db.verify(WORLD).to_dict()==s.to_dict();c.close_session(WORLD)


@pytest.mark.parametrize('access',[None,{}, {'phase':'deliver'}])
def test_malformed_water_account_cannot_load(tmp_path,access):
    from carlos_sim.domain import WorldState
    with SQLiteEventStore(tmp_path/'malformed.sqlite') as db:
        c=TimeEngine(db);create_session(db,c)
        d=db.load(WORLD).to_dict();d['farm_plots'][FIELD]['water_access']=access
        with pytest.raises(ValueError):WorldState.from_dict(d)
        c.close_session(WORLD)


def test_water_permission_does_not_reveal_roads_or_teleport(tmp_path,monkeypatch):
    with SQLiteEventStore(tmp_path/'unknown-road.sqlite') as db:
        original=db.append
        def disconnected(world,command,revision,events,**kwargs):
            events=[e for e in events if not (e.event_type=='RouteCreated' and e.data['id']=='well-field')]
            return original(world,command,revision,events,**kwargs)
        monkeypatch.setattr(db,'append',disconnected)
        c=TimeEngine(db);g=create_session(db,c)
        assert FARMER not in db.load(WORLD).navigation
        s=advance(db,g,60)
        assert s.farm_plots[FIELD]['water_access']['drawn']==0
        assert s.entities[FARMER]['location_id']!=WELL
        assert WELL not in s.navigation[FARMER]['visited']
        assert db.verify(WORLD).to_dict()==s.to_dict();c.close_session(WORLD)


def test_water_cannot_run_outside_active_session(tmp_path):
    with SQLiteEventStore(tmp_path/'closed.sqlite') as db:
        c=TimeEngine(db);create_session(db,c);c.close_session(WORLD)
        before=db.load(WORLD)
        with pytest.raises(InvalidEvent):
            db.append(WORLD,'closed-request',before.revision,[DomainEvent('FarmWaterTripStarted',FARMER,'closed',0,{'site_id':FIELD})],agriculture_authorized=True)
        assert db.verify(WORLD).to_dict()==before.to_dict()
