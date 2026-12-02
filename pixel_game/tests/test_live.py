import json
import time
import unittest
import test_bridge as previous_tests
from engine_bridge import EngineReadSession,WORLD,PLAYER

class LiveTests(unittest.TestCase):
    def setUp(self): self.s=EngineReadSession()
    def tearDown(self): self.s.close()
    def time_control(self,paused,speed=10,cid='test-control'):
        return self.s.control({'action':'time','paused':paused,'speed':speed,'command_id':cid})
    def test_pause_resume_idle_server_and_bounded_debt(self):
        base=self.s.last_wall
        self.s.pump(base+2)
        self.assertEqual(self.s.snapshot()['time_seconds'],0)
        self.time_control(False)
        base=self.s.last_wall;self.s.pump(base+.3)
        advanced=self.s.snapshot()['time_seconds'];self.assertGreater(advanced,0)
        self.time_control(True,cid='pause')
        self.s.pump(self.s.last_wall+60)
        self.assertEqual(self.s.snapshot()['time_seconds'],advanced)
        self.time_control(False,3600,'resume')
        self.s.pump(self.s.last_wall+10000)
        self.assertLessEqual(self.s.snapshot()['time_seconds']-advanced,300)
        self.assertTrue(self.s.lagging)
    def test_player_arrives_only_at_due_and_cannot_issue_remote_or_duplicate_trip(self):
        payload={'action':'travel','route_id':'bakery-market','command_id':'journey-one'}
        first=self.s.control(payload);revision=first['revision']
        self.assertEqual(self.s.control(payload)['revision'],revision)
        self.assertEqual(self.s.store.load(WORLD).entities[PLAYER]['location_id'],'market')
        self.assertEqual(first['player_travel']['due'],40)
        self.s.advance(39)
        self.assertIsNotNone(self.s.snapshot()['player_travel'])
        self.s.advance(1)
        view=self.s.snapshot();self.assertIsNone(view['player_travel'])
        self.assertEqual(view['location_id'],'bakery')
        self.assertIn('basim',{p['id'] for p in view['people']})
        with self.assertRaises(ValueError): self.s.control({'action':'travel','route_id':'well-farm','command_id':'remote'})
        with self.assertRaises(ValueError): self.s.control({**payload,'route_id':'home-market'})
    def test_real_npc_departure_matches_engine_and_private_data_is_not_exported(self):
        # Huda arrives at market at150 and departs on the recorded return leg.
        self.s.advance(300)
        view=self.s.snapshot();state=self.s.store.load(WORLD)
        self.assertTrue(view['motions'],'At least one actual locally witnessed departure')
        for motion in view['motions']:
            source=state.travels[motion['id']]
            self.assertEqual(motion['actor_id'],source['npc_id'])
            self.assertEqual(motion['start'],source['start']);self.assertEqual(motion['due'],source['due'])
            self.assertEqual(motion['origin'],'market')
            self.assertNotIn('needs',motion);self.assertNotIn('goals',motion)
            self.assertEqual(motion['actor_id'],'huda')
    def test_failed_pulse_stops_without_fake_time(self):
        self.time_control(False)
        def fail(_): raise RuntimeError('probe')
        self.s.advance=fail
        self.s.pump(self.s.last_wall+1)
        self.assertTrue(self.s.paused);self.assertIsNotNone(self.s.error)
        self.assertEqual(self.s.snapshot()['time_seconds'],0)
    def test_invalid_controls_preserve_engine(self):
        before=self.s.store.load(WORLD).to_dict()
        for p in [None,{}, {'action':'time','paused':False,'speed':True,'command_id':'x'},
                  {'action':'time','paused':False,'speed':600000,'command_id':'x'},
                  {'action':'time','paused':False,'speed':10,'command_id':'x','seconds':86400},
                  {'action':'travel','route_id':'well-farm','command_id':'remote'}]:
            with self.assertRaises((ValueError,TypeError)): self.s.control(p)
        self.assertEqual(self.s.store.load(WORLD).to_dict(),before)

class LiveHTTPTests(previous_tests.ReadHTTPTests):
    def post(self,payload,headers=None,path='/api/control'):
        import http.client
        conn=http.client.HTTPConnection('127.0.0.1',self.server.server_port,timeout=10)
        hdr={'X-Carlos-Read':self.token(),'Content-Type':'application/json',**(headers or {})}
        conn.request('POST',path,body=json.dumps(payload),headers=hdr)
        response=conn.getresponse();body=response.read();status=response.status;conn.close();return status,body
    def test_controls_require_authority_strict_schema_and_small_body(self):
        command={'action':'time','paused':True,'speed':60,'command_id':'http-pause'}
        self.assertEqual(self.post(command,{'X-Carlos-Read':'wrong'})[0],403)
        self.assertEqual(self.post(command,{'Origin':'https://elsewhere.example'})[0],403)
        self.assertEqual(self.post({**command,'seconds':86400})[0],400)
        self.assertEqual(self.post({'junk':'x'*2200})[0],413)
        status,body=self.post(command);self.assertEqual(status,200)
        self.assertTrue(json.loads(body)['simulation']['paused'])

    def test_market_rejections_export_a_bounded_code(self):
        command={'action':'buy','offer_id':'not-a-local-quote','quantity':1,'unit_price':2,
                 'command_id':'market-missing'}
        self.assertEqual(self.post(command,{'X-Carlos-Read':'wrong'})[0],403)
        status,body=self.post(command)
        self.assertEqual(status,409)
        self.assertEqual(json.loads(body),{'market_error':'offer_unavailable'})

    def test_combat_inputs_require_same_authority_and_reject_client_damage_or_time(self):
        from carlos_sim.pixel_combat import IDLE
        path='/api/combat/input'
        self.assertEqual(self.post(IDLE,{'X-Carlos-Read':'wrong'},path)[0],403)
        self.assertEqual(self.post(IDLE,{'Origin':'https://elsewhere.example'},path)[0],403)
        for extra in ({'hp':999},{'milliseconds':999},{'damage':999},{'player_id':'adel'}):
            self.assertEqual(self.post({**IDLE,**extra},path=path)[0],400)
        status,body=self.post(IDLE,path=path);self.assertEqual(status,200)
        self.assertNotIn('resources',json.loads(body))

    def test_character_read_has_same_authority_and_no_remote_world_data(self):
        headers={'X-Carlos-Read':self.token()}
        self.assertEqual(self.request('/api/character')[0],403)
        self.assertEqual(self.request('/api/character',{**headers,'Origin':'https://elsewhere.example'})[0],403)
        self.assertEqual(self.request('/api/character?player_id=adel',headers)[0],400)
        status,body=self.request('/api/character',headers)
        self.assertEqual(status,200)
        data=json.loads(body)
        self.assertIn('revision',data)
        for key in ('resources','people','economy','npcs'):self.assertNotIn(key,data)

    def test_clock_runs_without_scene_requests(self):
        status,body=self.post({'action':'time','paused':False,'speed':10,'command_id':'idle-server-start'})
        self.assertEqual(status,200);started=json.loads(body)['time_seconds']
        time.sleep(.8)  # No GET/POST request drives this interval.
        status,body=self.request('/api/scene',{'X-Carlos-Read':self.token()})
        self.assertEqual(status,200);self.assertGreater(json.loads(body)['time_seconds'],started)
        self.post({'action':'time','paused':True,'speed':10,'command_id':'idle-server-stop'})

    def test_atlas_has_same_authority_and_cannot_select_an_actor_or_time(self):
        headers={'X-Carlos-Read':self.token()}
        self.assertEqual(self.request('/api/atlas')[0],403)
        for extra in ({'Origin':'https://elsewhere.example'},{'Sec-Fetch-Site':'cross-site'}):
            self.assertEqual(self.request('/api/atlas',{**headers,**extra})[0],403)
        for query in ('player=nora','time=3600','location=well'):
            self.assertEqual(self.request('/api/atlas?'+query,headers)[0],400)
        status,body=self.request('/api/atlas',headers)
        self.assertEqual(status,200);view=json.loads(body)
        self.assertEqual(view['format'],'carlos-atlas-v1')
        self.assertNotIn('people',view)
        command={'action':'map_travel','site_id':'bakery','command_id':'map-http'}
        self.assertEqual(self.post(command,{'X-Carlos-Read':'wrong'})[0],403)
        self.assertEqual(self.post({**command,'seconds':0})[0],400)
        self.assertEqual(self.post({**command,'site_id':'saru'})[0],400)
        for asset in ('atlas.mjs','atlas_geometry.mjs','atlas.css','interaction.mjs'):
            self.assertEqual(self.request('/'+asset)[0],200)

    def test_speculative_idle_socket_cannot_block_server(self):
        import socket
        with socket.create_connection(('127.0.0.1',self.server.server_port),timeout=2):
            status,_=self.request('/api/scene',{'X-Carlos-Read':self.token()})
            self.assertEqual(status,200)

    def test_equipment_commands_keep_same_authority_and_reject_forged_ownership(self):
        setup={'action':'equipment_setup','command_id':'http-gear-setup'}
        self.assertEqual(self.post(setup,{'X-Carlos-Read':'wrong'})[0],403)
        self.assertEqual(self.post(setup,{'Origin':'https://elsewhere.example'})[0],403)
        self.assertEqual(self.post({'action':'combat_class','class_id':'warrior','command_id':'http-gear-class'})[0],200)
        status,body=self.post(setup);self.assertEqual(status,200)
        view=json.loads(body);self.assertEqual(len(view['gear']['items']),7)
        self.assertTrue(view['player_only'])
        for payload,status in (({'action':'equipment_equip','item':'gate-plate'},409),
                               ({'action':'equipment_equip','item':'woodland-axe','damage':999},400),
                               ({'action':'equipment_remove','slot':'weapon','player_id':'adel'},400),
                               ({'action':'equipment_repair','item':'training-sword'},400)):
            self.assertEqual(self.post({'command_id':'invalid-gear',**payload})[0],status)
        for asset in ('sword','axe','dagger','spear','bow','staff','light-armor','medium-armor','heavy-armor','dawn-sword','avatar'):
            self.assertEqual(self.request('/equipment-art/'+asset+'.png')[0],200)

if __name__=='__main__': unittest.main()
