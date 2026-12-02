"""One bounded real engine day, idle player; standalone acceptance evidence."""
from pathlib import Path
import json
import platform
import sys
import time
sys.path.insert(0,str(Path(__file__).resolve().parents[1]))
from engine_bridge import EngineReadSession, WORLD, PLAYER
from carlos_sim.domain import canonical_hash

def main():
    started=time.monotonic()
    session=EngineReadSession()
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
        (out/f'day-{platform.python_version()}.json').write_text(json.dumps(summary,ensure_ascii=False,indent=2),encoding='utf-8')
        print(json.dumps(summary,ensure_ascii=False),flush=True)
    finally:
        session.close()

if __name__=='__main__': main()
