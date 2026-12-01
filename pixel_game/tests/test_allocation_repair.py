"""Allocation uses bounded player reads; full integrity verification stays intact."""
import time
import unittest
from unittest.mock import patch
from pathlib import Path
import sys
sys.path.insert(0,str(Path(__file__).resolve().parents[1]))
from engine_bridge import EngineReadSession,WORLD,PLAYER
from carlos_sim.pixel_combat import IDLE
from carlos_sim.store import InvalidEvent

class AllocationRepairTests(unittest.TestCase):
    def test_earned_points_are_fast_exactly_once_and_replayable_after_long_history(self):
        s=EngineReadSession(economic_play=True)
        try:
            def act(action,**data):
                return s.control({'action':action,'command_id':str(time.monotonic_ns()),**data})
            act('combat_class',class_id='ranger');act('walk',site_id='farm');s.advance(100)
            act('combat_enter');s.advance(20);s.combat.pump(s.combat.last+1)
            def move_to(x):
                for _ in range(70):
                    p=s.combat.view()['combat']['player']
                    if abs(p['x']-x)<13:return
                    s.combat.record('explore_step',milliseconds=100,input={**IDLE,'mx':1 if p['x']<x else -1})
                self.fail('Movement did not arrive')
            for ident,x in [('slime',300),('wolf',650)]:
                move_to(x)
                for _ in range(90):
                    e=next(e for e in s.combat.view()['combat']['enemies'] if e['id']==ident)
                    if not e['hp']:break
                    s.combat.record('explore_step',milliseconds=100,input={**IDLE,'attack':True,'target_x':e['x'],'target_y':e['y']})
                self.assertEqual(e['hp'],0)
            self.assertEqual(s.combat.view()['development']['points'],3)
            move_to(125);act('combat_leave');s.advance(20);s.combat.pump(s.combat.last+1)
            for i in range(180):s.combat.record('pause',paused=bool(i%2))
            start=time.perf_counter();s.snapshot();full_scene_ms=(time.perf_counter()-start)*1000
            samples=[]
            first=None
            with patch.object(s,'snapshot',side_effect=AssertionError('Full scene on allocation')),patch.object(s.store,'verify',side_effect=AssertionError('Full replay on allocation')):
                for i,key in enumerate(('strength','vitality','endurance')):
                    command={'action':'character_allocate','attribute':key,'expected_spent':i,'command_id':'allocation-'+str(i)}
                    start=time.perf_counter();result=s.control(command);samples.append(time.perf_counter()-start)
                    self.assertTrue(result['player_only']);self.assertEqual(result['development']['points'],2-i)
                    revision=result['revision']
                    self.assertEqual(s.control(command)['revision'],revision)
                    self.assertNotIn('economy',result);self.assertNotIn('people',result)
                    if first is None:first=command
                s.commands.clear()
                with self.assertRaises((ValueError,InvalidEvent)):s.control(first)
            profile=s.store.load(WORLD).rpg_profiles[PLAYER]
            self.assertEqual(profile['development']['points'],0)
            self.assertEqual([profile['development']['allocated'][k] for k in ('strength','vitality','endurance')],[1,1,1])
            self.assertEqual(s.store.verify(WORLD).to_dict(),s.store.load(WORLD).to_dict())
            print('full_scene_ms:',round(full_scene_ms,2),'allocation_seconds_after_history:',[round(t,4) for t in samples],flush=True)
            import json
            output=Path(__file__).resolve().parents[1]/'artifacts';output.mkdir(exist_ok=True)
            (output/'07-repair-allocation-profile.json').write_text(json.dumps({'full_scene_ms':round(full_scene_ms,2),'allocation_ms':[round(t*1000,2) for t in samples],'event_count':s.store.load(WORLD).revision,'full_replay_matches':True},indent=2),encoding='utf-8')
        finally:s.close()

if __name__=='__main__':unittest.main()
