"""QA only: audit actual NPC presence, journeys and routines over a full day.

The player remains at the market. Remote audit details are written to test
artifacts, never added to the player-facing scene or to NPC knowledge.
"""
from pathlib import Path
import json
import platform
import sys
import time

sys.path.insert(0,str(Path(__file__).resolve().parents[1]))
from engine_bridge import EngineReadSession, WORLD, PLAYER, display_position
from carlos_sim.domain import canonical_hash
from carlos_sim.movement import _in_transit
from carlos_sim.routines import is_work_shift


def main(*, world_content=True):
    started=time.monotonic()
    session=EngineReadSession(economic_play=True,**({'world_content':True} if world_content else {}))
    try:
        initial=session.store.load(WORLD)
        expected_npcs=set(initial.npcs)
        copper=lambda state:sum(stock.get('coin_copper',0) for stock in state.resources.values())
        initial_copper=copper(initial)
        samples=[]
        seen={npc:set() for npc in expected_npcs}
        for tick in range(288):
            result=session.advance(300)
            state=result.state
            assert state.time==initial.time+(tick+1)*300
            assert set(state.npcs)==expected_npcs,'No NPC may disappear from the ledger'
            assert copper(state)==initial_copper,'Copper must remain conserved'
            raw=state.to_dict()
            for npc in expected_npcs:
                entity=state.entities[npc]
                assert entity['location_id'] in state.locations
                travel=[trip for trip in state.travels.values()
                        if trip['npc_id']==npc and trip['status']=='traveling']
                assert len(travel)<=1
                assert bool(travel)==_in_transit(raw,npc)
                if travel:
                    trip=travel[0]
                    assert entity['location_id']==trip['origin']
                    assert trip['start']<=state.time<=trip['due']
                else:
                    seen[npc].add(entity['location_id'])
            # Player-facing scene must agree with exact physical presence.
            # Hourly samples keep verification bounded; each pulse above audits
            # the complete authoritative travel set independently of the view.
            if (tick+1)%12==0:
                view=session.snapshot()
                place=state.entities[PLAYER]['location_id']
                expected={npc for npc in expected_npcs
                          if state.entities[npc]['location_id']==place and not _in_transit(raw,npc)}
                assert {person['id'] for person in view['people']}==expected
                allowed={'id','name','profession','activity','activity_code','location_id','x','y'}
                assert all(set(person)==allowed for person in view['people'])
                for motion in view['motions']:
                    trip=state.travels[motion['id']]
                    assert motion['actor_id']==trip['npc_id']
                    assert motion['start']==trip['start'] and motion['due']==trip['due']
                    assert motion['origin']==place,'Old observer-site motions must not leak after travel'
                samples.append({'time_seconds':state.time,'local_people':sorted(expected),
                                'active_journeys':len([t for t in state.travels.values() if t['status']=='traveling'])})
                if (tick+1)%72==0:
                    print(f'visibility day h{(state.time-initial.time)//3600}; wall {time.monotonic()-started:.1f}s',flush=True)
        state=session.store.load(WORLD)
        assert session.store.verify(WORLD).to_dict()==state.to_dict()
        assert session.store.db.execute('PRAGMA integrity_check').fetchone()[0]=='ok'
        npc_summary={}
        for npc in sorted(expected_npcs):
            trips=[dict(t) for t in state.travels.values() if t['npc_id']==npc]
            actions=[dict(a) for a in state.actions.values() if a['npc_id']==npc]
            jobs=[dict(j) for j in state.production_jobs.values() if j['npc_id']==npc]
            routine=state.npc_routines.get(npc)
            if routine:
                for action in actions:
                    if action['action']=='work':
                        assert is_work_shift(routine,action['start']),f'{npc} worked outside declared shift'
                for job in jobs:
                    assert is_work_shift(routine,job['started_at']),f'{npc} produced outside declared shift'
            npc_summary[npc]={'final_location':state.entities[npc]['location_id'],
                'sampled_stationary_sites':sorted(seen[npc]),
                'visited_sites':sorted({initial.entities[npc]['location_id']}|
                                      {trip['destination'] for trip in trips if trip['status']=='arrived'}),
                'journeys':len(trips),
                'completed_journeys':sum(t['status']=='arrived' for t in trips),
                'actions':len(actions),'rest_actions':sum(a['action']=='rest' for a in actions),
                'production_jobs':len(jobs),'completed_jobs':sum(j['status']=='completed' for j in jobs),
                'routine':dict(routine) if routine else None}
        assert any(row['completed_journeys'] for row in npc_summary.values()),'NPCs must travel independently'
        assert any(row['actions'] or row['production_jobs'] for row in npc_summary.values())
        summary={'python':platform.python_version(),'world_content':world_content,
            'elapsed_seconds':state.time-initial.time,'npc_count':len(expected_npcs),
            'copper_initial':initial_copper,'copper_final':copper(state),
            'hourly_player_visibility':samples,'npcs':npc_summary,
            'anchors':[{'id':npc,'site':site,'x':display_position(npc,site)[0],
                        'y':display_position(npc,site)[1]}
                       for npc in sorted(expected_npcs) for site in state.locations if site!='glade'],
            'replay_equal':True,'integrity_check':'ok','state_hash':canonical_hash(state.to_dict()),
            'wall_seconds':round(time.monotonic()-started,2)}
        output=Path(__file__).resolve().parents[1]/'artifacts'
        output.mkdir(exist_ok=True)
        stem='world-content-visibility-day' if world_content else 'legacy-visibility-day'
        (output/f'{stem}-{platform.python_version()}.json').write_text(
            json.dumps(summary,ensure_ascii=False,indent=2),encoding='utf-8')
        print(json.dumps({key:val for key,val in summary.items() if key not in ('anchors','hourly_player_visibility')},
                         ensure_ascii=False),flush=True)
    finally:
        session.close()


if __name__=='__main__':main(world_content='--legacy' not in sys.argv)
