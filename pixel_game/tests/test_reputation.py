"""Actual social gateway, durable receipts, local perception and private boundary."""
import json
import http.client
import re
import threading
from pathlib import Path
from types import SimpleNamespace
import sys
import unittest
sys.path.insert(0,str(Path(__file__).resolve().parents[1]))
from engine_bridge import EngineReadSession,WORLD,PLAYER
from reputation_view import RoadFaces
from carlos_sim import SQLiteEventStore,TimeEngine,NPCSocialService
from carlos_sim.store import DuplicateCommand,InvalidEvent
from run import GameHTTPServer


class ReputationTests(unittest.TestCase):
    def setUp(self):
        self.s=EngineReadSession(economic_play=True)
        self.addCleanup(self.s.close)

    def command(self,action,cid,**data):
        return self.s.control(dict(action=action,command_id=cid,**data))

    def speak(self,who,kind,cid):
        return self.command('social_speak',cid,recipient_id=who,kind=kind,text='Player chose '+kind)

    def assert_unchanged(self,before):
        self.assertEqual(self.s.store.verify(WORLD).to_dict(),before)

    def test_read_is_pure_current_faces_have_no_preset_attitudes_or_remote_residents(self):
        s=self.s;before=s.store.load(WORLD).to_dict()
        for _ in range(2):
            view=s.relationships_view()
            self.assertEqual({p['id'] for p in view['people']},{'salma','adel','omar','layla'})
            self.assertTrue(all(p['response'] is None and p['last_seen'] is None for p in view['people']))
            self.assertEqual(view['history'],[]);self.assertEqual(view['witnesses'],[])
            for private in ('trust_before','trust_after','beliefs','needs','relations','goals','temperament','bounty','reputation_score'):
                self.assertNotIn(private,json.dumps(view))
        self.assert_unchanged(before)

    def test_player_behavior_changes_only_the_target_response_and_physical_gift_can_be_refused(self):
        self.speak('adel','threat','threat-1');self.s.advance(1)
        self.speak('adel','request_help','request-1')
        self.speak('salma','offer_help','help-1')
        faces={p['id']:p for p in self.s.relationships_view()['people']}
        self.assertEqual(faces['adel']['response']['reaction'],'refused')
        self.assertEqual(faces['salma']['response']['reaction'],'welcomed')
        self.assertIsNone(faces['layla']['response']);self.assertIsNone(faces['omar']['response'])
        self.speak('adel','threat','threat-2');self.s.advance(1)
        self.speak('adel','offer_help','distrusted')
        before=self.s.store.load(WORLD).to_dict()
        with self.assertRaises(InvalidEvent):
            self.command('social_gift','refused-gift',recipient_id='adel',resource='coin_copper',quantity=1)
        self.assert_unchanged(before)
        self.assertEqual(self.s.relationships_view()['people'][0]['response']['reaction'],'distrusted')

    def test_gift_is_owned_conserved_not_gratitude_and_retry_survives_cache_eviction_and_reopen(self):
        s=self.s;before=s.store.load(WORLD).to_dict()
        payload=dict(action='social_gift',command_id='durable-gift',recipient_id='adel',resource='coin_copper',quantity=1)
        view=s.control(payload)['relationships'];after=s.store.load(WORLD).to_dict()
        self.assertEqual(after['resources'][PLAYER]['coin_copper'],before['resources'][PLAYER]['coin_copper']-1)
        self.assertEqual(after['resources']['adel']['coin_copper'],before['resources']['adel']['coin_copper']+1)
        self.assertEqual(after['relations'],before['relations']);self.assertEqual(after['npcs'],before['npcs'])
        self.assertEqual(after['rpg_profiles'],before['rpg_profiles'])
        self.assertEqual(sum(r.get('coin_copper',0) for r in after['resources'].values()),sum(r.get('coin_copper',0) for r in before['resources'].values()))
        self.assertEqual(view['history'][0]['type'],'gift');self.assertIsNone(view['people'][0]['response'])
        s.commands.clear();s.control(payload);self.assert_unchanged(after)
        for data in ({'quantity':True},{'quantity':1.0},{'quantity':2},{'recipient_id':'salma'},{'resource':'food'}):
            with self.assertRaises(DuplicateCommand):s.control({**payload,**data})
            self.assert_unchanged(after)
        path=s.store.db.execute('PRAGMA database_list').fetchone()[2]
        with SQLiteEventStore(path) as db:
            # Replay acknowledgement needs no live gateway or scene at all.
            faces=RoadFaces(SimpleNamespace(store=db),WORLD,PLAYER)
            faces.command('social_gift','durable-gift',{k:v for k,v in payload.items() if k not in ('action','command_id')})
            self.assertEqual(db.verify(WORLD).to_dict(),after)

    def test_speech_observation_and_question_have_durable_distinct_payloads(self):
        commands=[dict(action='social_observe',command_id='observe'),
                  dict(action='social_speak',command_id='greet',recipient_id='adel',kind='greeting',text='Hello'),
                  dict(action='social_food',command_id='food',recipient_id='salma',site_id='market')]
        for c in commands:self.s.control(c)
        before=self.s.store.load(WORLD).to_dict();self.s.commands.clear()
        for c in commands:self.s.control(c)
        self.assert_unchanged(before)
        with self.assertRaises(DuplicateCommand):self.s.control({**commands[1],'text':'changed'})
        with self.assertRaises(DuplicateCommand):self.s.control({**commands[2],'site_id':'home'})
        with self.assertRaises(DuplicateCommand):self.s.control(dict(action='social_gift',command_id='greet',recipient_id='adel',resource='coin_copper',quantity=1))
        self.assert_unchanged(before)

    def test_private_third_party_dialogue_is_neither_player_history_nor_witness_without_receipt(self):
        s=self.s;state=s.store.load(WORLD)
        NPCSocialService(s.store,s.clock).interact(WORLD,'salma','adel',kind='greeting',text='SECRET THIRD PARTY WORDS',message_id='private-talk',expected_revision=state.revision)
        view=s.relationships_view();self.assertEqual(view['history'],[]);self.assertEqual(view['witnesses'],[])
        self.assertTrue(all(p['response'] is None for p in view['people']))
        self.assertNotIn('SECRET THIRD PARTY WORDS',json.dumps(view))

    def test_observation_is_explicit_and_known_remote_faces_keep_historical_sighting_only(self):
        s=self.s;self.command('social_observe','look')
        s.control(dict(action='travel',command_id='leave',route_id='bakery-market'))
        view=s.relationships_view();self.assertFalse(view['can_interact']);self.assertTrue(all(not p['local'] for p in view['people']))
        s.advance(40);view=s.relationships_view()
        faces={p['id']:p for p in view['people']}
        self.assertTrue(faces['basim']['local']);self.assertFalse(faces['salma']['local'])
        self.assertEqual(faces['salma']['last_seen'],{'site_id':'market','at':0})
        self.assertIsNone(faces['salma']['profession']);self.assertIsNone(faces['salma']['activity']);self.assertEqual(faces['salma']['offers'],[])
        self.assertNotIn('nora',faces);self.assertNotIn('huda',faces)

    def test_rejected_inputs_are_atomic_and_cannot_impersonate_or_mint_goods(self):
        commands=[
            dict(action='social_observe',player_id='adel'),
            dict(action='social_speak',recipient_id='nora',kind='greeting',text='remote'),
            dict(action='social_speak',recipient_id='adel',kind='greeting',text='x',trust=99),
            dict(action='social_speak',recipient_id='adel',kind='invent',text='x'),
            dict(action='social_speak',recipient_id='adel',kind='greeting',text='x'*501),
            dict(action='social_food',recipient_id='adel',site_id='farm'),
            dict(action='social_gift',recipient_id='adel',resource='food',quantity=1),
            *[dict(action='social_gift',recipient_id='adel',resource='coin_copper',quantity=q) for q in (0,-1,1001,True,1.0,'1',7)],
            dict(action='social_gift',recipient_id='adel',resource='labor_units',quantity=1),
            dict(action='social_gift',recipient_id=PLAYER,resource='coin_copper',quantity=1),
        ]
        before=self.s.store.load(WORLD).to_dict()
        for i,c in enumerate(commands):
            with self.subTest(c=c):
                with self.assertRaises((ValueError,TypeError,InvalidEvent,PermissionError)):
                    self.s.control(dict(command_id='bad-'+str(i),**c))
                self.assert_unchanged(before)

    def test_pending_arrival_rest_and_combat_gate_all_social_actions(self):
        s=self.s
        s.control(dict(action='walk',command_id='walk',site_id='bakery'))
        before=s.store.load(WORLD).to_dict()
        for action,data in [('social_observe',{}),('social_speak',dict(recipient_id='adel',kind='greeting',text='hi')),
                            ('social_food',dict(recipient_id='adel',site_id='market')),
                            ('social_gift',dict(recipient_id='adel',resource='coin_copper',quantity=1))]:
            with self.assertRaises(ValueError):self.command(action,'travelling-'+action,**data)
            self.assert_unchanged(before)
        s.advance(40)
        s.control(dict(action='rest',command_id='rest'));before=s.store.load(WORLD).to_dict()
        with self.assertRaises(ValueError):self.command('social_observe','rest-look')
        self.assert_unchanged(before)

    def test_trade_terms_are_existing_quotes_independent_of_view_and_speech(self):
        s=self.s;s.advance(170)
        original=list(s.gateway.offers().details['offers']);self.assertTrue(original)
        self.speak('salma','offer_help','market-help')
        view=s.relationships_view();salma=next(p for p in view['people'] if p['id']=='salma')
        self.assertEqual(salma['offers'],[dict(o) for o in original if o['seller_id']=='salma'])
        self.assertEqual(list(s.gateway.offers().details['offers']),original)
        quote=original[0]
        s.control(dict(action='buy',command_id='earned-food',offer_id=quote['offer_id'],quantity=1,unit_price=quote['unit_price']))
        before=s.store.load(WORLD).to_dict()
        self.command('social_gift','physical-food',recipient_id=quote['seller_id'],resource=quote['resource'],quantity=1)
        after=s.store.verify(WORLD).to_dict()
        self.assertEqual(after['resources'][PLAYER][quote['resource']],before['resources'][PLAYER][quote['resource']]-1)
        self.assertEqual(after['resources'][quote['seller_id']][quote['resource']],before['resources'][quote['seller_id']][quote['resource']]+1)

    def test_work_and_combat_reject_social_commands_without_mutating_previous_systems(self):
        s=self.s
        s.control(dict(action='walk',command_id='to-work',site_id='bakery'));s.advance(40)
        s.control(dict(action='work',command_id='job',recipe_id='carlos-baker-contract'))
        before=s.store.load(WORLD).to_dict()
        with self.assertRaises(ValueError):self.command('social_speak','at-work',recipient_id='basim',kind='greeting',text='Hello')
        self.assert_unchanged(before)
        s.advance(90)
        s.control(dict(action='combat_class',command_id='class',class_id='warrior'))
        s.control(dict(action='walk',command_id='to-farm',site_id='farm'));s.advance(300)
        s.control(dict(action='combat_enter',command_id='arena'))
        before=s.store.load(WORLD).to_dict()
        with self.assertRaises(ValueError):self.command('social_observe','during-combat')
        self.assert_unchanged(before)


class ReputationHTTPTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.server=GameHTTPServer(('127.0.0.1',0))
        cls.thread=threading.Thread(target=cls.server.serve_forever,daemon=True);cls.thread.start()

    @classmethod
    def tearDownClass(cls):
        cls.server.shutdown();cls.thread.join(timeout=10);cls.server.server_close()

    def request(self,path='/api/relationships',*,headers=None,data=None,method=None):
        conn=http.client.HTTPConnection('127.0.0.1',self.server.server_port,timeout=15)
        body=json.dumps(data) if data is not None else None
        conn.request(method or ('POST' if data is not None else 'GET'),path,body=body,headers=headers or {})
        response=conn.getresponse();result=response.status,response.read();conn.close();return result

    def headers(self):
        status,body=self.request('/');self.assertEqual(status,200)
        return {'X-Carlos-Read':re.search(rb'name="carlos-read-token" content="([^"]+)"',body)[1].decode(),'Content-Type':'application/json'}

    def test_authorized_read_is_pure_and_unauthorized_origin_identity_or_query_is_denied(self):
        headers=self.headers();status,body=self.request(headers=headers)
        self.assertEqual(status,200)
        self.assertEqual(self.request(headers=headers),(status,body))
        self.assertEqual(self.request(headers=headers,method='HEAD'),(200,b''))
        for bad in ({},{**headers,'Origin':'https://hostile.example'},{**headers,'Sec-Fetch-Site':'cross-site'},{**headers,'X-Carlos-Read':'wrong'}):
            self.assertEqual(self.request(headers=bad)[0],403)
        self.assertEqual(self.request('/api/relationships?player=adel',headers=headers)[0],400)
        self.assertEqual(self.request('/api/relationships/adel',headers=headers)[0],404)
        self.assertEqual(self.request('/reputation_view.py',headers=headers)[0],404)
        self.assertEqual(self.request('/api/control',headers=headers,data={'action':'social_observe','command_id':'forge','player_id':'adel'})[0],400)
        self.assertEqual(self.request(headers=headers),(status,body))

    def test_real_http_gift_exact_retry_is_acknowledged_and_changed_payload_is_rejected(self):
        headers=self.headers();command=dict(action='social_gift',command_id='http-gift',recipient_id='adel',resource='coin_copper',quantity=1)
        status,_=self.request('/api/control',headers=headers,data=command);self.assertEqual(status,200)
        before=self.request(headers=headers)
        self.assertEqual(self.request('/api/control',headers=headers,data=command)[0],200)
        self.assertEqual(self.request(headers=headers),before)
        self.assertEqual(self.request('/api/control',headers=headers,data={**command,'quantity':2})[0],409)
        self.assertEqual(self.request(headers=headers),before)


if __name__=='__main__':unittest.main()
