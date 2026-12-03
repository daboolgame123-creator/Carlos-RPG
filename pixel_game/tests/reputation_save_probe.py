"""Genuine social behavior parity and fail-closed movement release boundary."""
import io
import json
import os
from pathlib import Path
import subprocess
import sys
from tempfile import TemporaryDirectory
import zipfile

ROOT=Path(__file__).resolve().parents[2]
BASE='306a03870c99f0d3f6a7b3d5828610182d1ce047'
RUNNER=r'''
import hashlib,json,sqlite3,sys
from pathlib import Path
sys.path.insert(0,str(Path(sys.argv[1])/'pixel_game'))
from engine_bridge import EngineReadSession,WORLD,PLAYER
from carlos_sim import SQLiteEventStore
def digest(state):
    data=state.to_dict()
    # Only the declared release stamp differs; all social/world facts must match.
    data.pop('rules_version')
    data.pop('schema_version')
    return hashlib.sha256(json.dumps(data,sort_keys=True,separators=(',',':'),ensure_ascii=True).encode()).hexdigest()
path=Path(sys.argv[2])
if sys.argv[3]=='refuse':
    from carlos_sim.store import UnsupportedVersion
    before=hashlib.sha256(path.read_bytes()).hexdigest()
    with SQLiteEventStore(path) as db:
        for read in (db.load,db.verify):
            try:read(WORLD)
            except UnsupportedVersion:pass
            else:raise AssertionError('Incompatible save accepted')
    assert hashlib.sha256(path.read_bytes()).hexdigest()==before,'Reader changed the source file'
    result={'rejected_unchanged':True}
else:
    s=EngineReadSession(economic_play=True)
    try:
        commands=[dict(action='social_observe',command_id='parity-look'),
                  dict(action='social_speak',command_id='parity-talk',recipient_id='adel',kind='offer_help',text='Player offered help'),
                  dict(action='social_gift',command_id='parity-gift',recipient_id='adel',resource='coin_copper',quantity=1)]
        for c in commands:
            if sys.argv[3]=='current':s.control(c)
            else:
                kw={'command_id':c['command_id'],'expected_revision':s.store.load(WORLD).revision}
                data={k:v for k,v in c.items() if k not in ('action','command_id')}
                if c['action']=='social_observe':s.gateway.observe(**kw)
                elif c['action']=='social_speak':s.gateway.interact(**data,**kw)
                else:s.gateway.give(**data,**kw)
        state=s.store.verify(WORLD)
        with sqlite3.connect(path) as target:s.store.db.backup(target)
        result={'state_sha256':digest(state),'revision':state.revision}
    finally:s.close()
print(json.dumps(result))
'''


def main():
    archive=subprocess.check_output(['git','archive','--format=zip',BASE,
                                    'simulation/src','simulation/scenarios/test_village','pixel_game'],cwd=ROOT)
    with TemporaryDirectory(prefix='carlos-reputation-parity-') as temporary:
        directory=Path(temporary);old=directory/'base';old.mkdir()
        with zipfile.ZipFile(io.BytesIO(archive)) as files:
            for entry in files.namelist():
                if not (old/entry).resolve().is_relative_to(old.resolve()):raise ValueError('Archive escaped destination')
            files.extractall(old)
        script=directory/'runner.py';script.write_text(RUNNER,encoding='utf8')
        def run(source,path,mode):
            env={**os.environ,'PYTHONPATH':str(source/'simulation/src'),'PYTHONIOENCODING':'utf-8'}
            return json.loads(subprocess.check_output([sys.executable,str(script),str(source),str(path),mode],cwd=directory,env=env,text=True))
        previous=run(old,directory/'old.sqlite','base')
        candidate=run(ROOT,directory/'new.sqlite','current')
        assert previous==candidate,'Adapter changed the existing engine contract'
        assert run(old,directory/'new.sqlite','refuse')=={'rejected_unchanged':True}
        assert run(ROOT,directory/'old.sqlite','refuse')=={'rejected_unchanged':True}
        result={'base_sha':BASE,'schema':54,'rules':85,**candidate,
                'social_facts_equal_except_declared_rules_stamp':True,'base_refuses_candidate_unchanged':True,
                'candidate_refuses_base_unchanged':True,'events':'explicit sight, offer_help speech, owned copper gift'}
        out=ROOT/'pixel_game/artifacts';out.mkdir(exist_ok=True)
        (out/'reputation-save-parity.json').write_text(json.dumps(result,indent=2),encoding='utf8')
        print(json.dumps(result),flush=True)


if __name__=='__main__':main()
