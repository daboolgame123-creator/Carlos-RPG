"""Actual observer travel must not expose stale departures from another site."""
from pathlib import Path
import sys
import unittest

sys.path.insert(0,str(Path(__file__).resolve().parents[1]))
from engine_bridge import EngineReadSession, WORLD


class VisibilityTests(unittest.TestCase):
    def test_automatic_arrival_scopes_previously_witnessed_motions_to_the_current_site(self):
        session=EngineReadSession()
        try:
            session.advance(300)
            first=session.snapshot()
            self.assertTrue(first['motions'],'Huda made a real locally witnessed departure')
            self.assertTrue(all(m['origin']=='market' for m in first['motions']))
            session.control({'action':'travel','route_id':'bakery-market','command_id':'visibility-actual-road'})
            session.advance(40)
            view=session.snapshot()
            self.assertEqual(view['location_id'],'bakery')
            self.assertIsNone(view['player_travel'])
            self.assertTrue(session.motions,'Historical sighting is retained internally')
            self.assertEqual(view['motions'],[],'A historical market sighting is not current bakery perception')
            self.assertEqual({p['id'] for p in view['people']},
                             {p['id'] for p in session.gateway.local_people().details['people']})
            for motion in first['motions']:
                self.assertIn(motion['id'],session.store.load(WORLD).travels)
        finally:
            session.close()


if __name__=='__main__':unittest.main()
