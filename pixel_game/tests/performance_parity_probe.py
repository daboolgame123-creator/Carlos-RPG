"""Genuine old/new commands, events and full replay; no timing-based gate."""
import io
import json
from pathlib import Path
import subprocess
import sys
from tempfile import TemporaryDirectory
import zipfile

ROOT=Path(__file__).resolve().parents[2]
BASE='9fcdc1f8a66ae45ce6fb634649bc67c2eef6aad8'


def main():
    qa=ROOT/'.pixel-qa';qa.mkdir(exist_ok=True)
    with TemporaryDirectory(prefix='performance-parity-',dir=qa) as temp:
        directory=Path(temp).resolve()
        assert directory.is_relative_to(qa.resolve())
        old=directory/'baseline';old.mkdir()
        archive=subprocess.check_output(['git','archive','--format=zip',BASE,'simulation/src','simulation/scenarios/test_village','pixel_game'],cwd=ROOT)
        with zipfile.ZipFile(io.BytesIO(archive)) as files:
            assert all((old/name).resolve().is_relative_to(old.resolve()) for name in files.namelist())
            files.extractall(old)
        out=ROOT/'pixel_game/artifacts';out.mkdir(exist_ok=True)
        values=[]
        for label,source in (('baseline',old),('candidate',ROOT)):
            path=out/('performance-engine-'+label+'.json')
            subprocess.run([sys.executable,str(ROOT/'pixel_game/tests/performance_engine_probe.py'),
                            '--source-root',str(source),'--output',str(path)],cwd=directory,check=True,stdout=subprocess.DEVNULL)
            values.append(json.loads(path.read_text(encoding='utf8')))
        for key in ('state_sha256','ledger_sha256','revision','world_time','combat_clock','money','full_replay_matches'):
            assert values[0][key]==values[1][key],key
        result={'baseline_sha':BASE,'python':sys.version,'identical':['commands','events','capability hashes','full replay','world time','combat clock','resources'],
                'state_sha256':values[1]['state_sha256'],'ledger_sha256':values[1]['ledger_sha256'],
                'baseline_snapshot_count':values[0]['snapshot_count'],'candidate_snapshot_count':values[1]['snapshot_count'],
                'snapshot_policy_only_derived':True}
        (out/'performance-parity.json').write_text(json.dumps(result,indent=2),encoding='utf8')
        print(json.dumps(result),flush=True)


if __name__=='__main__':main()
