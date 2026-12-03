"""Atlas evidence, knowledge limits and travel through the existing gateway."""
import json
from pathlib import Path
import sys
import unittest

sys.path.insert(0,str(Path(__file__).resolve().parents[1]))
from engine_bridge import EngineReadSession,WORLD,PLAYER


class AtlasTests(unittest.TestCase):
    def setUp(self):
        self.session=EngineReadSession(economic_play=True)
        self.addCleanup(self.session.close)
        self.serial=0

    def act(self,site,cid=None,**extra):
        self.serial+=1
        return self.session.control({'action':'map_travel','site_id':site,
                                     'command_id':cid or f'map-{self.serial}',**extra})

    def discovered(self):
        return {p['id'] for p in self.session.atlas_view()['places'] if p['discovered']}

    def test_initial_map_is_a_read_only_local_projection_without_npc_or_prototype_truth(self):
        s=self.session;before=s.store.load(WORLD).to_dict()
        view=s.atlas_view()
        self.assertEqual(self.discovered(),{'market'})
        self.assertEqual({p['id'] for p in view['places']},{'market','bakery','home'})
        self.assertEqual({r['id'] for r in view['roads']},{'bakery-market','home-market'})
        for private in ('people','resources','npcs','market_offers','profile','inventory'):
            self.assertNotIn(private,view)
        self.assertFalse(any(p in json.dumps(view) for p in ('saru','caravan','horse','nora','salma')))
        self.assertEqual((before['schema_version'],before['rules_version']),(53,84))
        self.assertEqual(s.store.verify(WORLD).to_dict(),before)

    def test_discovery_waits_for_real_arrival_and_reveals_only_adjacent_roads(self):
        s=self.session;self.act('bakery')
        s.advance(39);self.assertEqual(self.discovered(),{'market'})
        s.advance(1);self.assertEqual(self.discovered(),{'market','bakery'})
        view=s.atlas_view()
        self.assertEqual({p['id'] for p in view['places']},{'market','bakery','home','farm'})
        quote=next(q for q in view['quotes'] if q['destination']=='farm')
        self.assertEqual((quote['seconds'],quote['route_ids']),(60,['farm-bakery']))

    def test_multi_leg_atlas_travel_preserves_due_times_money_and_replay(self):
        s=self.session;self.act('bakery');s.advance(40)
        opening=s.store.load(WORLD)
        quote=next(q for q in s.atlas_view()['quotes'] if q['destination']=='home')
        self.assertEqual((quote['seconds'],quote['route_ids']),(130,['bakery-market','home-market']))
        self.act('home');s.advance(129)
        self.assertNotIn('home',self.discovered())
        self.assertIsNotNone(s.atlas_view()['journey'])
        s.advance(1);self.assertIn('home',self.discovered())
        final=s.store.load(WORLD)
        self.assertEqual(final.time,170)
        self.assertEqual(dict(final.resources[PLAYER]),dict(opening.resources[PLAYER]))
        self.assertEqual(sum(r.get('coin_copper',0) for r in final.resources.values()),12)
        self.assertEqual(s.store.verify(WORLD).to_dict(),final.to_dict())

    def test_unknown_destinations_and_client_supplied_time_or_actor_are_rejected_without_writes(self):
        s=self.session;before=s.store.load(WORLD).to_dict()
        for place,extra in [('well',{}),('farm',{}),('saru',{}),(False,{}),
                            ('bakery',{'seconds':0}),('bakery',{'player_id':'salma'})]:
            with self.subTest(place=place,extra=extra),self.assertRaises(ValueError):
                self.act(place,**extra)
        self.assertIsNone(s.walk_target)
        self.assertEqual(s.store.verify(WORLD).to_dict(),before)

    def test_redirect_and_old_duplicate_do_not_cancel_or_shorten_committed_travel(self):
        s=self.session;first=self.act('bakery',cid='first')['player_travel']
        s.advance(10);self.act('home',cid='redirect')
        retried=self.act('bakery',cid='first')
        self.assertEqual(retried['player_travel'],first)
        self.assertEqual(retried['navigation']['target_id'],'home')
        s.advance(159);self.assertEqual(s.atlas_view()['journey']['due'],170)
        s.advance(1);self.assertEqual(s.atlas_view()['location_id'],'home')
        self.assertIsNone(s.atlas_view()['journey'])

    def test_manual_chain_discovery_uses_real_intermediate_arrivals_and_retains_combat_gate(self):
        s=self.session
        s.control({'action':'walk','site_id':'well','command_id':'manual'})
        s.advance(150)
        self.assertEqual(self.discovered(),{'market','bakery','farm','well'})
        quote=next(q for q in s.atlas_view()['quotes'] if q['destination']=='glade')
        self.assertEqual((quote['seconds'],quote['entry']),(70,'combat_gate'))
        before=s.store.load(WORLD).to_dict()
        with self.assertRaises(ValueError):self.act('glade')
        self.assertEqual(s.store.verify(WORLD).to_dict(),before)

    def test_npc_travel_does_not_discover_places_for_the_player(self):
        s=self.session;s.advance(300);s.advance(300)
        self.assertEqual(self.discovered(),{'market'})
        self.assertNotIn('well',{p['id'] for p in s.atlas_view()['places']})

    def test_work_blocks_new_atlas_travel_without_changing_target_or_world(self):
        s=self.session;self.act('bakery');s.advance(40)
        s.control({'action':'work','recipe_id':'carlos-baker-contract','command_id':'job'})
        before=s.store.load(WORLD).to_dict();target=s.walk_target
        with self.assertRaisesRegex(ValueError,'current activity'):self.act('home')
        self.assertEqual(s.walk_target,target)
        self.assertEqual(s.store.verify(WORLD).to_dict(),before)

    def test_atlas_read_is_detached_and_knows_the_real_exploration_entry_after_arrival(self):
        s=self.session;s.control({'action':'walk','site_id':'farm','command_id':'farm'})
        s.advance(100)
        s.control({'action':'combat_class','class_id':'warrior','command_id':'class'})
        s.control({'action':'combat_enter','command_id':'entry'});s.advance(19)
        self.assertNotIn('glade',self.discovered())
        s.advance(1);s.combat.pump(s.combat.last+1)
        view=s.atlas_view();self.assertIn('glade',self.discovered());self.assertTrue(view['combat'])
        view['roads'][0]['seconds']=0;view['places'][0]['discovered']=False
        self.assertTrue(all(r['seconds']>0 for r in s.atlas_view()['roads']))
        with self.assertRaises(ValueError):self.act('home')
