"""Real SQLite/gateway parity, privacy and read-only HTTP acceptance."""
import http.client
import json
from pathlib import Path
import re
import sys
import threading
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from engine_bridge import EngineReadSession, PROFESSIONS, SITES, WORLD, PLAYER
from run import GameHTTPServer


class BridgeTests(unittest.TestCase):
    def setUp(self):
        self.session = EngineReadSession()

    def tearDown(self):
        self.session.close()

    def test_walk_clock_preserves_elapsed_time_and_drains_in_bounded_slices(self):
        session = self.session
        for speed, cap in ((60, 12), (600, 30)):
            with self.subTest(speed=speed):
                session.paused = False
                session.speed = speed
                session.last_wall = 0
                session.credit = 0
                session.walk_clock = False
                session.locomotion.buttons = {'mx': 1, 'my': 0, 'sprint': False}
                batches = []
                with patch.object(session, 'advance', side_effect=batches.append):
                    for tick in range(1, 121):
                        now = tick / 20
                        session.locomotion.input_at = now
                        session.pump(now)
                    self.assertAlmostEqual(sum(batches) + session.credit +
                                           (6 - session.last_wall) * speed, 6 * speed)

                    # A delayed service pass must finish in one slice and keep
                    # the unprocessed seconds available after key release.
                    session.locomotion.input_at = 7
                    session.pump(7)
                    self.assertGreaterEqual(session.credit, speed - cap)
                    session.locomotion.buttons = {'mx': 0, 'my': 0, 'sprint': False}
                    for _ in range(40):
                        session.pump(7)
                    self.assertFalse(session.walk_clock)
                    self.assertEqual(sum(batches), 7 * speed)
                    self.assertAlmostEqual(session.credit, 0)
                    self.assertTrue(all(0 < batch <= cap for batch in batches))

    def test_exact_local_ids_professions_time_and_no_private_fields(self):
        db = self.session.store
        state = db.load(WORLD)
        view = self.session.snapshot()
        self.assertEqual(view['time_seconds'], state.time)
        self.assertEqual(view['revision'], state.revision)
        self.assertEqual(view['player_hp'], dict(state.rpg_profiles[PLAYER]['vitals']['hp']))
        self.assertEqual(view['player_level'], state.rpg_profiles[PLAYER]['level'])
        self.assertEqual(view['location_id'], state.entities[PLAYER]['location_id'])
        self.assertEqual({p['id'] for p in view['people']}, {'salma','adel','omar','layla'})
        allowed = {'id','name','profession','activity','activity_code','location_id','x','y'}
        for p in view['people']:
            self.assertEqual(set(p), allowed)
            self.assertEqual(p['profession'], PROFESSIONS[state.npcs[p['id']]['role']])
            self.assertEqual(state.entities[p['id']]['location_id'], 'market')
        self.assertEqual({s['id'] for s in view['sites']}, set(state.locations))
        self.assertEqual({s['id'] for s in SITES if s['id'] in state.locations}, set(state.locations))
        self.assertNotIn('nora', json.dumps(view))
        self.assertNotIn('basim', json.dumps(view))
        self.assertNotIn('huda', json.dumps(view))

    def test_repeated_reads_preserve_state_events_replay_and_file(self):
        db=self.session.store
        before = db.load(WORLD).to_dict()
        events = db.db.execute('SELECT COUNT(*) FROM events').fetchone()[0]
        db_path=Path(self.session.temporary.name)/'preview.sqlite'
        file_before=db_path.read_bytes()
        for _ in range(12):
            self.session.snapshot()
        self.assertEqual(before, db.load(WORLD).to_dict())
        self.assertEqual(before, db.verify(WORLD).to_dict())
        self.assertEqual(events, db.db.execute('SELECT COUNT(*) FROM events').fetchone()[0])
        self.assertEqual(file_before, db_path.read_bytes())

    def test_gateway_in_transit_hides_people(self):
        gw=self.session.gateway
        gw.move('bakery-market', command_id='test-travel', expected_revision=gw.inspect().revision)
        self.assertEqual(gw.local_people().details['people'], ())
        self.assertEqual(self.session.snapshot()['people'], [])

    def test_cleanup_removes_disposable_database(self):
        path=Path(self.session.temporary.name)
        self.session.close()
        self.assertFalse(path.exists())
        # tearDown remains safe after explicit close.


class ReadHTTPTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.server=GameHTTPServer(('127.0.0.1',0))
        cls.thread=threading.Thread(target=cls.server.serve_forever,daemon=True)
        cls.thread.start()

    @classmethod
    def tearDownClass(cls):
        cls.server.shutdown();cls.thread.join();cls.server.server_close()

    def request(self,path='/',headers=None,method='GET'):
        conn=http.client.HTTPConnection('127.0.0.1',self.server.server_port,timeout=10)
        conn.request(method,path,headers=headers or {})
        response=conn.getresponse();body=response.read();status=response.status
        conn.close();return status,body

    def token(self):
        status,body=self.request()
        self.assertEqual(status,200)
        return re.search(rb'name="carlos-read-token" content="([^"]+)"',body)[1].decode()

    def test_valid_read_and_stable_revision(self):
        headers={'X-Carlos-Read':self.token()}
        status,body=self.request('/api/scene',headers)
        self.assertEqual(status,200)
        first=json.loads(body)
        status,body=self.request('/api/scene',headers)
        self.assertEqual(status,200)
        self.assertEqual(first,json.loads(body))
        self.assertEqual(len(first['people']),4)

    def test_foreign_origin_site_missing_or_wrong_token_denied(self):
        token=self.token()
        for headers in [{},{'X-Carlos-Read':'wrong'},
                        {'X-Carlos-Read':token,'Origin':'https://elsewhere.example'},
                        {'X-Carlos-Read':token,'Sec-Fetch-Site':'cross-site'}]:
            self.assertEqual(self.request('/api/scene',headers)[0],403)

    def test_no_query_identity_locations_commands_or_raw_state(self):
        headers={'X-Carlos-Read':self.token()}
        for query in ['player=nora','location=farm','time=3600','command=wait']:
            self.assertEqual(self.request('/api/scene?'+query,headers)[0],400)
        for path in ['/api/state','/api/person/nora','/engine_bridge.py','/preview.sqlite']:
            self.assertEqual(self.request(path,headers)[0],404)
        self.assertEqual(self.request('/api/scene',headers,method='POST')[0],404)


if __name__=='__main__':
    unittest.main()
