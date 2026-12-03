import json
import http.client
import re
from threading import Thread
from pathlib import Path
import sys
import unittest

sys.path.insert(0,str(Path(__file__).resolve().parents[1]))
from engine_bridge import EngineReadSession,WORLD,PLAYER
from carlos_sim.pixel_combat import IDLE
from run import GameHTTPServer


class CombatPerformanceTests(unittest.TestCase):
    def setUp(self):
        self.s=EngineReadSession(economic_play=True);self.serial=0
        self.act('combat_class',class_id='ranger');self.act('equipment_setup')
    def tearDown(self):self.s.close()
    def act(self,action,**data):
        self.serial+=1
        return self.s.control(dict(action=action,command_id='performance-'+str(self.serial),**data))
    def test_compact_reply_preserves_all_live_values_and_full_endpoint(self):
        before=self.s.store.load(WORLD).to_dict()
        full=self.s.combat.input(dict(IDLE));frame=self.s.combat.input(dict(IDLE),compact=True)
        self.assertEqual(frame['format'],'carlos-combat-frame-v1')
        for key,value in frame.items():
            if key!='format':self.assertEqual(value,full[key],key)
        self.assertEqual(set(full)-set(frame),{'items','classes','layout','skills'})
        self.assertLess(len(json.dumps(frame)),len(json.dumps(full)))
        self.assertEqual(self.s.store.verify(WORLD).to_dict(),before)
        self.assertEqual(self.s.combat.view(),full)
    def test_fast_ack_does_not_shorten_either_real_road_or_authorize_remote_actions(self):
        s=self.s;self.act('walk',site_id='farm');s.advance(100)
        result=self.act('combat_enter');trip=result['transition']
        self.assertTrue(result['combat_only']);self.assertEqual(trip['due']-trip['start'],20)
        self.assertEqual(result['combat']['status'],'village')
        with self.assertRaises(ValueError):self.act('work',recipe_id='carlos-baker-contract')
        self.assertFalse(s.relationships_view()['can_interact'])
        s.advance(19);s.combat.pump(s.combat.last+.1)
        self.assertEqual(s.combat.view()['combat']['status'],'village')
        s.advance(1);s.combat.pump(s.combat.last+.1)
        self.assertEqual(s.combat.view()['combat']['status'],'active')
        self.assertIsNone(s.combat.view()['transition'])
        result=self.act('combat_leave');self.assertEqual(result['transition']['destination'],'farm')
        s.advance(19);s.combat.pump(s.combat.last+.1)
        self.assertEqual(s.combat.view()['combat']['status'],'returning')
        s.advance(1);s.combat.pump(s.combat.last+.1)
        self.assertEqual(s.combat.view()['combat']['status'],'village')
        state=s.store.verify(WORLD)
        self.assertEqual(state.entities[PLAYER]['location_id'],'farm')
        self.assertEqual(state.resources[PLAYER]['coin_copper'],6)
    def test_compact_read_flag_is_not_a_gameplay_input(self):
        before=self.s.store.load(WORLD).to_dict()
        with self.assertRaises(ValueError):self.s.combat.input({**IDLE,'compact':True})
        self.assertEqual(self.s.store.verify(WORLD).to_dict(),before)



class CompactHTTPTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.server=GameHTTPServer(('127.0.0.1',0))
        cls.thread=Thread(target=cls.server.serve_forever,daemon=True);cls.thread.start()
    @classmethod
    def tearDownClass(cls):
        cls.server.shutdown();cls.thread.join();cls.server.server_close()
    def request(self,body,headers=None,path='/api/combat/input'):
        conn=http.client.HTTPConnection('127.0.0.1',self.server.server_port,timeout=15)
        conn.request('GET','/');r=conn.getresponse();token=re.search(rb'name="carlos-read-token" content="([^"]+)"',r.read())[1].decode();conn.close()
        conn=http.client.HTTPConnection('127.0.0.1',self.server.server_port,timeout=15)
        conn.request('POST',path,body=json.dumps(body),headers={'X-Carlos-Read':token,'Content-Type':'application/json',**(headers or {})})
        r=conn.getresponse();status,raw=r.status,r.read();conn.close();return status,raw
    def test_explicit_frame_opt_in_keeps_legacy_full_response_and_revision(self):
        status,raw=self.request(dict(IDLE));self.assertEqual(status,200);full=json.loads(raw)
        status,raw=self.request(dict(IDLE),{'X-Carlos-Combat-View':'frame-v1'});self.assertEqual(status,200);frame=json.loads(raw)
        self.assertEqual(frame['revision'],full['revision'])
        self.assertEqual(frame['format'],'carlos-combat-frame-v1')
        for key in ('classes','items','layout','skills'):self.assertIn(key,full);self.assertNotIn(key,frame)
        for key in frame:
            if key!='format':self.assertEqual(frame[key],full[key])
    def test_frame_header_never_bypasses_token_origin_or_strict_input(self):
        headers={'X-Carlos-Combat-View':'frame-v1'}
        self.assertEqual(self.request(dict(IDLE),{**headers,'X-Carlos-Read':'wrong'})[0],403)
        self.assertEqual(self.request(dict(IDLE),{**headers,'Origin':'https://untrusted.example'})[0],403)
        self.assertEqual(self.request({**IDLE,'checkpoint':True},headers)[0],400)
