"""Road-faces adapter retains the existing authorized local memory boundary."""
import json
from pathlib import Path
from types import SimpleNamespace
import sys
sys.path.insert(0,str(Path(__file__).resolve().parents[2]/'pixel_game'))
from reputation_view import RoadFaces
from carlos_sim import DomainEvent,PlayerGateway
from test_player_local_social_witness_batch_18 import scene,tick
from test_player_perception import world


def faces(db,gw):
    return RoadFaces(SimpleNamespace(store=db,gateway=gw,walk_pending=lambda _:False,
                     atlas=SimpleNamespace(known_places=set())),gw.world_id,gw.player_id)


def test_actual_witness_receipt_without_private_npc_speech_and_isolated_other_player(tmp_path):
    db,clock,gw=scene(tmp_path)
    with db:
        db.append('village','other',db.load('village').revision,[DomainEvent('EntityCreated',None,'test observer',0,
                  {'id':'other','name':'Other','controller':'player','location_id':'square'})],bootstrap=True)
        tick(db,gw)
        observed=faces(db,gw).view()
        assert observed['witnesses']==[dict(w) for w in reversed(gw.recall().details['witnessed_events'])]
        assert observed['witnesses'][0]['activity']=='talking'
        assert observed['history'][0]['type']=='sighting'
        for private in ('trust_before','trust_after','first_contact','social_messages','relations'):
            assert private not in json.dumps(observed)
        other=PlayerGateway(db,clock,world_id='village',player_id='other')
        view=faces(db,other).view()
        assert view['history']==[] and view['witnesses']==[]
        assert all(p['last_seen'] is None and p['response'] is None for p in view['people'])
        assert db.verify('village').to_dict()==db.load('village').to_dict()


def test_known_faces_union_does_not_erase_earlier_sightings_or_expose_remote_private_state(world):
    db,clock,gw=world
    gw.observe(command_id='look-market',expected_revision=db.load('world').revision)
    gw.move('road',command_id='to-forest',expected_revision=db.load('world').revision)
    gw.wait(90,command_id='arrive',expected_revision=db.load('world').revision)
    before=db.load('world').to_dict();view=faces(db,gw).view()
    people={p['id']:p for p in view['people']}
    assert set(people)=={'basim','nora','sara'}
    assert people['sara']['local'] and not people['basim']['local']
    assert people['basim']['last_seen']=={'site_id':'market','at':0}
    assert people['basim']['profession'] is None and people['basim']['activity'] is None
    assert db.verify('world').to_dict()==before
