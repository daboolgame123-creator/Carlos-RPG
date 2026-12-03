"""Verified visual proximity must survive abstract arrival gates."""
import json
from math import hypot
from pathlib import Path
import sys
import unittest
from unittest.mock import patch

sys.path.insert(0,str(Path(__file__).resolve().parents[1]))
from engine_bridge import EngineReadSession,WORLD,PLAYER
from carlos_sim.movement import player_travel_signal
from village_view import SIGHT_RADIUS,collision_path,clear_segment


class VillageSightTests(unittest.TestCase):
    def setUp(self):
        self.s=EngineReadSession(economic_play=True,world_content=True)
        self.addCleanup(self.s.close)
        self.s.control({'action':'combat_class','class_id':'warrior','command_id':'sight-class'})

    def test_crossing_market_well_keeps_actual_visible_people_but_revokes_transactions(self):
        first=self.s.snapshot()
        ids={p['id'] for p in first['sight']['actors']}
        self.assertTrue({'salma','adel'}<=ids)
        self.assertNotIn('miner_yusuf',json.dumps(first['sight']))
        controller=self.s.locomotion
        # Establish the player's first verified pose before asking the engine
        # to start a real road journey. Setup must remain impossible mid-trip.
        with patch('time.monotonic',return_value=100.):
            controller.input({'mx':0,'my':-1,'sprint':False})
        self.s.control({'action':'walk','site_id':'well','command_id':'sight-well'})
        self.assertIsNotNone(player_travel_signal(self.s.store.load(WORLD),PLAYER))
        with patch('time.monotonic',return_value=100.):
            for i in range(7):
                at=100.+(i+1)*.1;controller.input_at=at;controller.pump(at)
        view=self.s.snapshot()
        self.assertEqual(view['people'],[])
        self.assertEqual(view['economy']['offers'],[])
        self.assertEqual(view['economy']['contracts'],[])
        self.assertTrue({'salma','adel'}<={p['id'] for p in view['sight']['actors']})
        self.assertLess(view['sight']['observer']['y'],360)
        observer=view['sight']['observer']
        for actor in view['sight']['actors']:
            self.assertLessEqual(hypot(actor['x']-observer['x'],actor['y']-observer['y']),SIGHT_RADIUS)
            self.assertEqual(set(actor),{'id','name','x','y','direction','walkDistance','activity_code','motion'})
        before=self.s.store.load(WORLD).to_dict()
        with self.assertRaises(ValueError):
            self.s.control({'action':'work','recipe_id':'carlos-baker-contract','command_id':'sight-remote-work'})
        self.assertEqual(self.s.store.verify(WORLD).to_dict(),before)

    def test_public_sight_read_is_pure_and_real_npc_paths_respect_collisions(self):
        self.s.advance(300)
        before=self.s.store.load(WORLD).to_dict()
        for _ in range(3):
            view=self.s.snapshot();self.assertTrue(view['sight']['actors'])
            for actor in view['sight']['actors']:
                motion=actor['motion']
                if motion:
                    points=motion['path']['points']
                    self.assertTrue(all(clear_segment((a['x'],a['y']),(b['x'],b['y'])) for a,b in zip(points,points[1:])))
        self.assertEqual(self.s.store.verify(WORLD).to_dict(),before)


if __name__=='__main__':unittest.main()
