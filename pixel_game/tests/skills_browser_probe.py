"""Run the genuine baking/combat/attribute flow with extra skill assertions."""
from pathlib import Path
import runpy
import sys
sys.argv=[str(Path(__file__).with_name('progression_browser_probe.py')),'--class','ranger','--skills']
runpy.run_path(sys.argv[0],run_name='__main__')
