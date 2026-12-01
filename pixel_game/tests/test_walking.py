"""Actual scheduled travel behind free walking, with real money/work guards."""
from pathlib import Path
import sys
import unittest
sys.path.insert(0,str(Path(__file__).resolve().parents[1]))
from engine_bridge import EngineReadSession,WORLD,PLAYER

class WalkingTests(unittest.TestCase):
    def setUp(self):self.s=EngineReadSession(economic_play=True)
    def tearDown(self):self.s.close()
    def walk(self,destination,cid=None):
        return self.s.control({'action':'walk','site_id':destination,'command_id':cid or 'walk-'+destination})
    def test_chained_existing_roads_never_arrive_early_or_expose_intermediate_presence(self):
        s=self.s;opening=s.store.load(WORLD);money=sum(r.get('coin_copper',0) for r in opening.resources.values())
        view=self.walk('well');self.assertEqual(view['player_travel']['destination'],'bakery')
        self.assertEqual(view['player_travel']['due'],40)
        self.assertEqual(s.store.load(WORLD).entities[PLAYER]['location_id'],'market')
        self.assertEqual(view['people'],[]);self.assertEqual(view['economy']['contracts'],[])
        before=s.store.load(WORLD).to_dict()
        for action,data in [('work',{'recipe_id':'carlos-baker-contract'}),('buy',{'offer_id':'x','quantity':1,'unit_price':1}),('sell',{'resource':'food','quantity':1,'unit_price':1}),('eat',{'resource':'food'}),('rest',{})]:
            with self.assertRaises(ValueError):s.control({'action':action,'command_id':'deny-'+action,**data})
            self.assertEqual(s.store.load(WORLD).to_dict(),before)
        s.advance(39);self.assertEqual(s.snapshot()['player_travel']['destination'],'bakery')
        s.advance(1);v=s.snapshot();self.assertEqual(v['player_travel']['destination'],'farm')
        self.assertEqual(v['player_travel']['start'],40);self.assertEqual(v['player_travel']['due'],100)
        self.assertEqual(v['people'],[]);self.assertEqual(v['economy']['contracts'],[])
        s.advance(60);self.assertEqual(s.snapshot()['player_travel']['due'],150)
        s.advance(49);self.assertTrue(s.snapshot()['navigation']['pending'])
        s.advance(1);v=s.snapshot();self.assertEqual(v['location_id'],'well');self.assertFalse(v['navigation']['pending'])
        final=s.store.load(WORLD)
        self.assertEqual(sum(r.get('coin_copper',0) for r in final.resources.values()),money)
        self.assertEqual(dict(final.resources[PLAYER]),dict(opening.resources[PLAYER]))
        self.assertEqual(s.store.verify(WORLD).to_dict(),final.to_dict())
    def test_redirect_does_not_cancel_shorten_or_duplicate_a_committed_journey(self):
        s=self.s;v=self.walk('well');trip=v['player_travel'];revision=v['revision']
        self.assertEqual(self.walk('well')['revision'],revision)
        s.advance(20);v=self.walk('home');self.assertEqual(v['player_travel'],trip)
        self.walk('well') # Retried OLD request cannot overwrite latest intent.
        self.assertEqual(s.snapshot()['navigation']['target_id'],'home')
        s.advance(20);v=s.snapshot();self.assertEqual(v['player_travel']['destination'],'market')
        self.assertEqual(v['player_travel']['due'],80)
        s.advance(40);self.assertEqual(s.snapshot()['player_travel']['due'],170)
        s.advance(90);self.assertEqual(s.snapshot()['location_id'],'home')
        self.assertFalse(s.snapshot()['navigation']['pending'])
    def test_accelerated_pulse_preserves_exact_chain_duration_without_extra_time(self):
        s=self.s;self.walk('well');s.advance(150)
        view=s.snapshot();self.assertEqual(view['time_seconds'],150)
        self.assertEqual(view['location_id'],'well');self.assertFalse(view['navigation']['pending'])
        state=s.store.load(WORLD)
        self.assertFalse(any('__player_travel' in t['payload'] for t in state.scheduled.values()))
        self.assertEqual(s.store.verify(WORLD).to_dict(),state.to_dict())
    def test_paused_walking_invalid_requests_and_automatic_mode(self):
        s=self.s;before=s.store.load(WORLD).to_dict()
        for data in [{'site_id':'unknown'},{'site_id':True},{'site_id':'well','seconds':0},{'site_id':'well','player_id':'salma'}]:
            with self.assertRaises(ValueError):s.control({'action':'walk','command_id':'invalid',**data})
        self.assertEqual(s.store.load(WORLD).to_dict(),before)
        self.walk('bakery');s.pump(s.last_wall+100)
        self.assertEqual(s.snapshot()['time_seconds'],0);self.assertTrue(s.snapshot()['navigation']['pending'])
        s.advance(40);self.assertEqual(s.snapshot()['location_id'],'bakery')
        s.control({'action':'travel','route_id':'farm-bakery','command_id':'auto'})
        self.assertEqual(s.snapshot()['navigation'],{'mode':'auto','target_id':None,'pending':False})
        s.advance(59);self.assertIsNotNone(s.snapshot()['player_travel'])
        s.advance(1);self.assertEqual(s.snapshot()['location_id'],'farm')
    def test_walk_arrival_allows_only_real_local_work_and_wages(self):
        s=self.s;self.walk('bakery');s.advance(40)
        v=s.control({'action':'work','recipe_id':'carlos-baker-contract','command_id':'work'})
        self.assertEqual(v['economy']['activity']['kind'],'working')
        cash=v['economy']['balances']['coin_copper']
        s.advance(89);self.assertEqual(s.snapshot()['economy']['balances']['coin_copper'],cash)
        s.advance(1);self.assertEqual(s.snapshot()['economy']['balances']['coin_copper'],cash+2)
        self.walk('market');s.advance(40);v=s.snapshot()
        quote=next(o for o in v['economy']['offers'] if o['resource']=='food')
        s.control({'action':'buy','offer_id':quote['offer_id'],'quantity':1,'unit_price':quote['unit_price'],'command_id':'buy'})
        s.control({'action':'eat','resource':'food','command_id':'eat'})
        self.assertEqual(s.snapshot()['economy']['needs']['hunger'],0)
        self.walk('bakery',cid='return-work')
        before=s.store.load(WORLD).to_dict()
        with self.assertRaisesRegex(ValueError,'no confirmed local arrival'):
            s.control({'action':'buy','offer_id':quote['offer_id'],'quantity':1,'unit_price':quote['unit_price'],'command_id':'remote-valid-quote'})
        self.assertEqual(s.store.load(WORLD).to_dict(),before)
        self.assertEqual(s.store.verify(WORLD).to_dict(),s.store.load(WORLD).to_dict())

if __name__=='__main__':unittest.main()
