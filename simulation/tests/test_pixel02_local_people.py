"""PIXEL-02: a narrow local read projection, no new simulation rules."""
from carlos_sim import DomainEvent, SQLiteEventStore, TimeEngine, PlayerGateway, NPCService, NPCActionService
from test_player_gateway import world


def test_local_people_reuses_visible_presence_and_never_mutates(world):
    db, clock, gw = world
    before = db.load('world').to_dict()
    view = gw.local_people()
    assert {p['id'] for p in view.details['people']} == {'basim','nora'}
    assert all(set(p)=={'id','name','profession','activity'} for p in view.details['people'])
    assert all(p['profession']=='resident' for p in view.details['people'])
    assert view.time == before['time'] and view.revision == before['revision']
    assert db.load('world').to_dict() == before == db.verify('world').to_dict()


def test_transit_and_arrival_do_not_reveal_remote_people(world):
    db, clock, gw = world
    gw.move('road', command_id='pixel-road', expected_revision=gw.inspect().revision)
    assert gw.local_people().details['people'] == ()
    clock.advance('world', seconds=90, command_id='pixel-arrival', expected_revision=gw.inspect().revision)
    assert {p['id'] for p in gw.local_people().details['people']} == {'sara'}


def test_unrecognized_internal_role_is_unknown_and_no_private_fields_escape(tmp_path):
    with SQLiteEventStore(tmp_path/'private-role.sqlite') as db:
        db.create_world('private')
        def e(kind,data):
            return DomainEvent(kind,None,'trusted test',0,data)
        db.append('private','setup',0,[
            e('LocationCreated',{'id':'square','name':'Square'}),
            e('EntityCreated',{'id':'player','name':'Player','controller':'player','location_id':'square'}),
            e('EntityCreated',{'id':'stranger','name':'Stranger','controller':'npc','location_id':'square'}),
            e('NPCConfigured',{'npc_id':'stranger','role':'private_policy_role',
                               'needs':{'hunger':20,'fatigue':5,'safety':0},
                               'goals':{'earn':10,'survive':20,'explore':0}}),
        ],bootstrap=True)
        clock=TimeEngine(db);clock.open_session('private')
        gw=PlayerGateway(db,clock,world_id='private',player_id='player')
        row,=gw.local_people().details['people']
        assert row=={'id':'stranger','name':'Stranger','profession':None,'activity':None}


def test_engine_clock_projection_matches_real_advancement_in_test_only(world):
    db,clock,gw=world
    assert gw.local_people().time==0
    clock.advance('world', seconds=67, command_id='pixel-test-clock', expected_revision=gw.inspect().revision)
    before=db.load('world').to_dict()
    assert gw.local_people().time==67
    assert db.load('world').to_dict()==before


def test_actual_local_activity_is_reused_without_private_action_details(world):
    db,clock,gw=world
    NPCService(db,clock).decide('world','nora',command_id='pixel-nora-decision',
                              expected_revision=gw.inspect().revision)
    NPCActionService(db,clock).start('world','nora','pixel-nora-work',
                                   expected_revision=gw.inspect().revision)
    visible={r['actor_id']:r['activity'] for r in gw.inspect().details['activities']}
    people={p['id']:p for p in gw.local_people().details['people']}
    assert people['nora']['activity']==visible['nora']
    assert set(people['nora'])=={'id','name','profession','activity'}
