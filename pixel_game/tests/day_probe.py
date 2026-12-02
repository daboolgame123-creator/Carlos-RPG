"""One bounded real engine day, idle player; standalone acceptance evidence."""
from pathlib import Path
import json
import platform
import sys
import time
sys.path.insert(0,str(Path(__file__).resolve().parents[1]))
from engine_bridge import EngineReadSession, WORLD, PLAYER
from carlos_sim.domain import canonical_hash
from carlos_sim.routines import is_work_shift

def workshop_hours(state):
    """Compare actual work and rest records with the playable schedule."""
    hours = {'nora': (4, 12), 'basim': (6, 14)}
    summary = {}
    for npc, (start, end) in hours.items():
        profile = state.npc_routines[npc]
        assert (profile['work_start'],profile['work_end']) == (start*3600,end*3600)
        assert not is_work_shift(profile,22*3600) and not is_work_shift(profile,4*3600-1)
        products = sorted((j['started_at'], j['recipe_id']) for j in state.production_jobs.values()
                          if j['npc_id']==npc and j['status']=='completed')
        actions = [a for a in state.actions.values() if a['npc_id']==npc]
        work_times = sorted(a['start'] for a in actions if a['action']=='work')
        rest_times = sorted(a['start'] for a in actions if a['action']=='rest' and a['status']=='completed')
        assert products, f'{npc} must complete real production in the playable village'
        assert all(is_work_shift(profile, t) for t in work_times+[t for t, _ in products])
        summary[npc] = {'shift_hours':[start,end], 'completed_production':products,
                        'ordinary_work_starts':work_times, 'completed_rest_starts':rest_times}
    return summary


def main(*, workshop=False):
    started=time.monotonic()
    session=EngineReadSession(economic_play=workshop)
    try:
        initial=session.store.load(WORLD)
        coins=lambda s:sum(stock.get('coin_copper',0) for stock in s.resources.values())
        copper=coins(initial)
        for tick in range(288):
            result=session.advance(300)
            assert result.state.time==(tick+1)*300
            assert coins(result.state)==copper
            assert result.state.entities[PLAYER]['location_id']=='market'
            if (tick+1)%72==0:
                print(f"day progress h{result.state.time//3600}; wall {time.monotonic()-started:.1f}s",flush=True)
        state=session.store.load(WORLD)
        assert session.store.verify(WORLD).to_dict()==state.to_dict()
        travelled=sorted({trip['npc_id'] for trip in state.travels.values()})
        assert travelled, 'NPCs must travel without player input'
        assert state.actions or state.production_jobs
        summary={'python':platform.python_version(),'time_seconds':state.time,
                 'player_site':state.entities[PLAYER]['location_id'],
                 'copper_initial':copper,'copper_final':coins(state),
                 'npc_trips':len(state.travels),'travelled_npcs':travelled,
                 'actions':len(state.actions),'jobs':len(state.production_jobs),
                 'meals':len(state.consumptions),'revision':state.revision,
                 'state_hash':canonical_hash(state.to_dict()),
                 'replay_equal':True,'wall_seconds':round(time.monotonic()-started,2)}
        out=Path(__file__).resolve().parents[1]/'artifacts'
        out.mkdir(exist_ok=True)
        if workshop:
            summary['workshop_hours']=workshop_hours(state)
        stem='crafting-day' if workshop else 'day'
        (out/f'{stem}-{platform.python_version()}.json').write_text(json.dumps(summary,ensure_ascii=False,indent=2),encoding='utf-8')
        print(json.dumps(summary,ensure_ascii=False),flush=True)
    finally:
        session.close()

if __name__=='__main__': main(workshop='--workshop' in sys.argv)
