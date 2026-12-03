"""Adjacent genuine baseline/candidate Chrome measurements on one computer."""
import io
import json
import os
from pathlib import Path
import platform
import shutil
import subprocess
import sys
from tempfile import TemporaryDirectory
import zipfile

ROOT=Path(__file__).resolve().parents[2]
BASE='9fcdc1f8a66ae45ce6fb634649bc67c2eef6aad8'


def main():
    qa=ROOT/'.pixel-qa';qa.mkdir(exist_ok=True)
    out=ROOT/'pixel_game/artifacts';out.mkdir(exist_ok=True)
    with TemporaryDirectory(prefix='performance-browser-',dir=qa) as temp:
        old=Path(temp).resolve();assert old.is_relative_to(qa.resolve())
        archive=subprocess.check_output(['git','archive','--format=zip',BASE,'simulation/src','simulation/scenarios/test_village','pixel_game'],cwd=ROOT)
        with zipfile.ZipFile(io.BytesIO(archive)) as files:
            assert all((old/name).resolve().is_relative_to(old) for name in files.namelist())
            files.extractall(old)
        # Identical QA instrumentation; only the checked-out product differs.
        shutil.copyfile(ROOT/'pixel_game/tests/performance_browser_probe.py',old/'pixel_game/tests/performance_browser_probe.py')
        values=[]
        for label,source in (('baseline',old),('candidate',ROOT)):
            path=out/('performance-browser-'+label+'-final.json')
            subprocess.run([sys.executable,str(source/'pixel_game/tests/performance_browser_probe.py'),'--output',str(path)],cwd=source,check=True,stdout=subprocess.DEVNULL)
            values.append(json.loads(path.read_text(encoding='utf8')))
        result={'baseline_sha':BASE,'same_computer':True,'identical_probe_and_interpreter':True,
                'python':sys.version,'platform':platform.platform(),'processor':platform.processor(),'logical_cpus':os.cpu_count(),
                'order':['baseline','candidate'],'before':{k:v for k,v in values[0].items() if k not in ('network','server_slow_operations')},
                'after':{k:v for k,v in values[1].items() if k not in ('network','server_slow_operations')},
                'timing_threshold_is_not_a_test_gate':True}
        (out/'performance-comparison.json').write_text(json.dumps(result,indent=2),encoding='utf8')
        print(json.dumps(result),flush=True)


if __name__=='__main__':main()
