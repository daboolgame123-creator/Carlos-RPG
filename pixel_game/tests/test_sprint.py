"""Real SQLite ST, bounded wall-time input and replay/reopen proof."""
from pathlib import Path
import sys
from tempfile import TemporaryDirectory
import unittest
from unittest.mock import patch

sys.path.insert(0,str(Path(__file__).resolve().parents[1]))
from engine_bridge import EngineReadSession,WORLD,PLAYER
from locomotion_service import VillageLocomotion
from carlos_sim import SQLiteEventStore


class SprintTests(unittest.TestCase):
    def setUp(self):
        self.s=EngineReadSession(economic_play=True)
        self.s.control({'action':'combat_class','class_id':'warrior','command_id':'sprint-class'})
        self.controller=VillageLocomotion(self.s,WORLD,PLAYER)

    def tearDown(self):self.s.close()

    def test_lazy_setup_no_idle_events_real_debit_and_immutable_sqlite_reopen(self):
        initial=self.s.store.load(WORLD)
        self.controller.pump(self.controller.last+10000)
        self.controller.input({'mx':0,'my':0,'sprint':False})
        self.assertEqual(self.s.store.load(WORLD).revision,initial.revision)
        with patch('time.monotonic',return_value=100.):
            self.controller.input({'mx':0,'my':1,'sprint':True})
            revision=self.s.store.load(WORLD).revision
            for _ in range(20):self.controller.input({'mx':0,'my':1,'sprint':True})
            self.assertEqual(self.s.store.load(WORLD).revision,revision,'requests cannot supply extra elapsed time')
            for i in range(10):
                at=100.+(i+1)*.1
                self.controller.input_at=at
                self.controller.pump(at)
        state=self.s.store.load(WORLD)
        profile=state.rpg_profiles[PLAYER]
        self.assertEqual(profile['vitals']['st']['current'],92)
        self.assertAlmostEqual(profile['locomotion']['y'],528.9,places=2)
        self.assertEqual(state.time,initial.time,'sprint cannot accelerate world routes')
        self.assertEqual(dict(state.resources[PLAYER]),dict(initial.resources[PLAYER]))
        self.assertEqual(self.s.store.verify(WORLD).to_dict(),state.to_dict())
        with TemporaryDirectory() as temporary:
            import sqlite3
            from contextlib import closing
            path=Path(temporary)/'sprint.sqlite'
            with closing(sqlite3.connect(path)) as target:self.s.store.db.backup(target)
            with SQLiteEventStore(path) as reopened:
                self.assertEqual(reopened.load(WORLD).to_dict(),state.to_dict())
                self.assertEqual(reopened.verify(WORLD).to_dict(),state.to_dict())
                self.assertEqual(reopened.db.execute('PRAGMA integrity_check').fetchone(),('ok',))

    def test_stale_input_debt_pause_and_world_speed_are_bounded(self):
        with patch('time.monotonic',return_value=100.):
            self.controller.input({'mx':0,'my':1,'sprint':True})
            for speed in (10,60,600,3600):
                self.s.speed=speed
                before=self.controller.view()['locomotion']
                self.controller.input_at=self.controller.last+.1
                self.controller.pump(self.controller.last+.1)
                after=self.controller.view()['locomotion']
                self.assertEqual(after['clock']-before['clock'],100)
                self.assertAlmostEqual(after['y']-before['y'],11.89,places=2)
            self.controller.input_at=self.controller.last+.1
            before=self.controller.view()['locomotion']['clock']
            self.controller.pump(self.controller.last+10000)
            self.assertLessEqual(self.controller.view()['locomotion']['clock']-before,200)
            # The same long gap expires the held input; only idle recovery runs.
            self.assertFalse(self.controller.view()['locomotion']['sprinting'])
            self.s.combat.record('pause',paused=True)
            before=self.controller.view()
            self.controller.pump(self.controller.last+10000)
            self.assertEqual(self.controller.view(),before)

    def test_real_motion_takes_visual_ownership_without_moving_engine_travel(self):
        with patch('time.monotonic',return_value=100.):
            self.controller.input({'mx':1,'my':0,'sprint':False})
            self.controller.input_at=100.1
            self.controller.pump(100.1)
        self.assertEqual(self.s.navigation_mode,'manual')
        before=self.s.store.load(WORLD)
        pose=before.rpg_profiles[PLAYER]['locomotion']
        self.assertGreater(pose['x'],480.)
        self.s.advance(10)
        after=self.s.store.load(WORLD)
        self.assertEqual(after.entities[PLAYER]['location_id'],'market')
        self.assertEqual((after.rpg_profiles[PLAYER]['locomotion']['x'],
                          after.rpg_profiles[PLAYER]['locomotion']['y']),
                         (pose['x'],pose['y']))

    def test_no_client_clocks_coordinates_or_resource_writes_and_no_remote_anchor(self):
        before=self.s.store.load(WORLD).to_dict()
        for extra in ({'milliseconds':10000},{'st':999},{'x':700},{'speed':3600},{'player_id':'adel'}):
            with self.assertRaises(ValueError):self.controller.input({'mx':0,'my':1,'sprint':True,**extra})
            self.assertEqual(self.s.store.load(WORLD).to_dict(),before)
        self.controller.input({'mx':0,'my':1,'sprint':True})
        before=self.s.store.load(WORLD).to_dict()
        with self.assertRaises(ValueError):self.controller.sync_site('farm')
        self.assertEqual(self.s.store.load(WORLD).to_dict(),before)


if __name__=='__main__':unittest.main()
