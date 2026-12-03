"""Same-machine, deterministic profile; no gameplay shortcuts in production."""
import argparse
import cProfile
import hashlib
import json
from pathlib import Path
import platform
import pstats
import statistics
import sys
import time
from unittest.mock import patch


def main():
    parser=argparse.ArgumentParser()
    parser.add_argument('--source-root',type=Path,default=Path(__file__).resolve().parents[2])
    parser.add_argument('--output',type=Path,required=True)
    parser.add_argument('--steps',type=int,default=40)
    args=parser.parse_args()
    sys.path.insert(0,str(args.source_root/'pixel_game'))
    from engine_bridge import EngineReadSession,WORLD,PLAYER
    from carlos_sim.pixel_combat import IDLE
    timings={}
    def measured(name,fn):
        begin=time.perf_counter();value=fn()
        timings.setdefault(name,[]).append((time.perf_counter()-begin)*1000)
        return value
    profiler=cProfile.Profile()
    with patch('time.monotonic',return_value=10000.):
        s=measured('initialization',lambda:EngineReadSession(economic_play=True))
        try:
            def command(action,cid,**data):return s.control(dict(action=action,command_id=cid,**data))
            command('combat_class','perf-class',class_id='ranger')
            command('equipment_setup','perf-gear')
            command('equipment_equip','perf-bow',item='practice-bow')
            command('walk','perf-farm',site_id='farm');s.advance(100)
            measured('enter_command',lambda:command('combat_enter','perf-enter'))
            measured('arrival_advance',lambda:s.advance(20))
            measured('arrival_combat_activation',lambda:s.combat.pump(s.combat.last+.1))
            sizes=[]
            profiler.enable()
            for i in range(args.steps):
                # Keep the real player in the safe strip; benchmark identical
                # ledger operations, not an injected combat profile.
                measured('world_advance',lambda:s.advance(1))
                measured('input',lambda:s.combat.input(dict(IDLE)))
                measured('combat_step',lambda:s.combat.pump(s.combat.last+.1))
                view=measured('character_view',s.combat.view)
                sizes.append(len(json.dumps(view,ensure_ascii=False).encode('utf8')))
            profiler.disable()
            state=measured('full_verify',lambda:s.store.verify(WORLD))
            assert state.to_dict()==s.store.load(WORLD).to_dict()
            normalized=state.to_dict()
            # The opt-in movement additions leave this unsprinted combat flow
            # unchanged. Both declared release stamps differ, never the facts.
            normalized.pop('rules_version')
            normalized.pop('schema_version')
            raw=json.dumps(normalized,ensure_ascii=True,sort_keys=True,separators=(',',':')).encode()
            ledger={table:s.store.db.execute('SELECT * FROM '+table+' ORDER BY world_id,'+('seq' if table=='events' else 'command_id')).fetchall() for table in ('events','commands')}
            snapshot_count=s.store.db.execute('SELECT count(*) FROM snapshots WHERE world_id=?',(WORLD,)).fetchone()[0]
            stats=pstats.Stats(profiler)
            top=sorted(stats.stats.items(),key=lambda x:x[1][3],reverse=True)[:24]
            summarize=lambda xs:{'count':len(xs),'median_ms':statistics.median(xs),'max_ms':max(xs),'total_ms':sum(xs)}
            result={'python':sys.version,'platform':platform.platform(),'steps':args.steps,
                    'source_root':str(args.source_root.resolve()),'timings':{k:summarize(v) for k,v in timings.items()},
                    'view_bytes':{'median':statistics.median(sizes),'max':max(sizes)},
                    'revision':state.revision,'world_time':state.time,'combat_clock':view['combat']['clock'],
                    'state_sha256':hashlib.sha256(raw).hexdigest(),'full_replay_matches':True,
                    'ledger_sha256':hashlib.sha256(json.dumps(ledger,sort_keys=True,separators=(',',':')).encode()).hexdigest(),
                    'snapshot_count':snapshot_count,'money':dict(state.resources[PLAYER]),
                    'profile':[{'file':Path(k[0]).name,'line':k[1],'function':k[2],
                                'calls':v[1],'self_seconds':v[2],'cumulative_seconds':v[3]} for k,v in top]}
            args.output.parent.mkdir(parents=True,exist_ok=True)
            args.output.write_text(json.dumps(result,ensure_ascii=False,indent=2),encoding='utf8')
            print(json.dumps(result,ensure_ascii=True),flush=True)
        finally:s.close()


if __name__=='__main__':main()
