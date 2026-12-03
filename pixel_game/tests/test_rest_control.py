"""Authoritative durations/cancellation, bounded clock and save replay."""
from pathlib import Path
import sys
import unittest

sys.path.insert(0,str(Path(__file__).resolve().parents[1]))
from engine_bridge import EngineReadSession, WORLD, PLAYER
from carlos_sim import DomainEvent, SQLiteEventStore
from carlos_sim.player_needs import player_rest_signal
from carlos_sim.store import InvalidEvent


class RestTests(unittest.TestCase):
    def setUp(self):
        self.s=EngineReadSession(economic_play=True)
        self.addCleanup(self.s.close)
        self.serial=0

    def act(self,action,**fields):
        self.serial+=1
        return self.s.control(dict(action=action,command_id=f'rest-test-{self.serial}',**fields))

    def test_duration_completion_restores_speed_and_bounded_pump_never_overshoots(self):
        self.act('time',paused=False,speed=60)
        before=dict(self.s.store.load(WORLD).player_needs[PLAYER])
        view=self.act('rest',seconds=3600)
        self.assertEqual(view['economy']['rest']['remaining_seconds'],3600)
        self.assertEqual((self.s.paused,self.s.speed),(False,3600))
        for _ in range(11):self.s.advance(300)
        self.s.advance(299)
        self.assertEqual(self.s.store.load(WORLD).player_needs[PLAYER]['fatigue'],before['fatigue'])
        self.s.pump(self.s.last_wall+100)
        state=self.s.store.load(WORLD)
        self.assertEqual(state.time,3600)
        self.assertIsNone(player_rest_signal(state,PLAYER))
        self.assertEqual(state.player_needs[PLAYER]['fatigue'],0)
        self.assertEqual((self.s.paused,self.s.speed),(False,60))
        self.assertEqual(self.s.store.verify(WORLD).to_dict(),state.to_dict())

    def test_cancel_is_immediate_no_recovery_duplicate_safe_and_reopens(self):
        self.act('time',paused=False,speed=600)
        self.act('rest',seconds=7200)
        self.s.advance(300)
        before=self.s.store.load(WORLD)
        payload=dict(action='rest_cancel',command_id='cancel-once')
        after=self.s.control(payload)
        self.assertEqual(after['time_seconds'],before.time)
        self.assertEqual(dict(self.s.store.load(WORLD).player_needs[PLAYER]),dict(before.player_needs[PLAYER]))
        self.assertEqual((self.s.paused,self.s.speed),(False,600))
        self.assertIsNone(after['economy']['rest'])
        self.assertEqual(self.s.control(payload)['revision'],after['revision'])
        self.s.store.snapshot(WORLD)
        with SQLiteEventStore(Path(self.s.temporary.name)/'preview.sqlite') as other:
            self.assertEqual(other.verify(WORLD).to_dict(),self.s.store.verify(WORLD).to_dict())
            self.assertEqual(other.db.execute('PRAGMA integrity_check').fetchone()[0],'ok')
        with self.assertRaises(ValueError):self.act('rest_cancel')

    def test_pause_and_resume_keep_rest_and_restore_original_pause(self):
        self.act('rest',seconds=1800)
        self.act('time',paused=True,speed=3600)
        before=self.s.store.load(WORLD).to_dict()
        self.s.pump(self.s.last_wall+1000)
        self.assertEqual(self.s.store.load(WORLD).to_dict(),before)
        self.act('time',paused=False,speed=3600)
        self.act('rest_cancel')
        self.assertEqual((self.s.paused,self.s.speed),(True,10))

    def test_rejected_duration_overlap_and_forged_cancel_leave_world_unchanged(self):
        before=self.s.store.load(WORLD).to_dict()
        for seconds in (True,0,1799,1801,28801,86400,'3600',None):
            with self.assertRaises(ValueError):self.act('rest',seconds=seconds)
            self.assertEqual(self.s.store.load(WORLD).to_dict(),before)
        self.act('rest',seconds=1800)
        before=self.s.store.load(WORLD)
        with self.assertRaises(ValueError):self.act('rest',seconds=1800)
        with self.assertRaises(ValueError):self.act('time',paused=False,speed=60)
        signal=player_rest_signal(before,PLAYER)
        with self.assertRaises(InvalidEvent):
            self.s.store.append(WORLD,'forged-cancel',before.revision,
                [DomainEvent('ScheduledEventCancelled',None,'forged rest cancellation',before.time,{'id':signal[0]})])
        self.assertEqual(self.s.store.verify(WORLD).to_dict(),before.to_dict())


if __name__=='__main__':unittest.main()
