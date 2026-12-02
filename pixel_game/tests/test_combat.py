from pathlib import Path
import sys
import unittest
import time
sys.path.insert(0,str(Path(__file__).resolve().parents[1]))
from engine_bridge import EngineReadSession,WORLD,PLAYER
from carlos_sim import DomainEvent
from carlos_sim.pixel_combat import IDLE, POWER, configure, enter, project, ruins_monsters, step
from carlos_sim.rpg_state import unknown_profile, validate_rpg_profile
from carlos_sim.store import InvalidEvent
from combat_service import CombatService

class CombatTests(unittest.TestCase):
    def setUp(self):self.s=EngineReadSession(economic_play=True);self.seq=0
    def tearDown(self):self.s.close()
    def act(self,action,**data):
        self.seq+=1;return self.s.control({'action':action,'command_id':f'qa-{self.seq}',**data})
    def enter(self,kind='warrior'):
        self.act('combat_class',class_id=kind)
        self.act('walk',site_id='farm');self.s.advance(100)
        self.act('combat_enter');self.s.advance(19)
        self.assertEqual(self.s.combat.view()['combat']['status'],'village')
        self.s.advance(1);self.s.combat.pump(self.s.combat.last+1)
        self.assertEqual(self.s.combat.view()['combat']['status'],'active')
    def test_progression_grants_once_uses_equipment_and_keeps_boss_defeated(self):
        profile=unknown_profile()
        configure(profile,'warrior')
        enter(profile)
        c=profile['combat']
        c['player'].update(x=665.,y=440.)
        wolf=c['enemies'][1]
        wolf['hp']=22
        attack={**IDLE,'attack':True,'target_x':710,'target_y':440}
        step(profile,100,attack,progression=True)
        self.assertEqual(wolf['hp'],0)
        self.assertEqual(profile['xp_current'],40)
        self.assertEqual(profile['inventory'],{'fang':1})
        step(profile,100,attack,progression=True)
        self.assertEqual(profile['xp_current'],40)
        state={'rpg_profiles':{PLAYER:profile},'entities':{PLAYER:{'location_id':'glade'}}}
        def act(action,**data):
            project(state,DomainEvent('PlayerCombatAction',PLAYER,'test',0,
                    {'player_id':PLAYER,'action':action,**data}),authorized=True)
        with self.assertRaises(ValueError):
            act('equip',item='warden_seal')
        act('equip',item='fang')
        self.assertEqual(profile['equipment'],{'weapon':'fang'})
        c['player'].update(x=900.,y=320.)
        act('ruins')
        self.assertEqual(c['zone'],'ruins')
        boss=c['enemies'][1]
        self.assertEqual((boss['hp'],boss['speed'],boss['damage']),POWER['warden'])
        c['player'].update(x=660.,y=440.)
        step(profile,100,IDLE,progression=True)
        c['player']['x']=665.
        step(profile,100,IDLE,progression=True)
        self.assertEqual(boss['mode'],'windup')
        self.assertFalse(boss['heavy'])
        c['player']['x']=610.
        for _ in range(18):
            step(profile,100,IDLE,progression=True)
        self.assertEqual(boss['mode'],'windup')
        self.assertTrue(boss['heavy'])
        boss['hp']=25
        c['player']['x']=665.
        c['clock']=c['cooldowns']['attack']
        step(profile,100,attack,progression=True)
        self.assertEqual(boss['hp'],0)
        self.assertEqual((profile['level'],profile['xp_current']), (3,10))
        self.assertEqual(profile['inventory']['warden_seal'],1)
        self.assertEqual([e['id'] for e in ruins_monsters(profile)],['stalker'])
        validate_rpg_profile(profile)

    def test_progression_survives_authoritative_event_replay(self):
        self.enter('ranger')
        combat=self.s.combat
        for _ in range(16):
            combat.record('explore_step',milliseconds=100,input={**IDLE,'mx':1})
        for _ in range(65):
            slime=combat.view()['combat']['enemies'][0]
            if slime['hp']==0:
                break
            combat.record('explore_step',milliseconds=100,input={
                **IDLE,'target_x':slime['x'],'target_y':slime['y'],'attack':True,
            })
        self.assertEqual(combat.view()['progress']['xp_current'],25)
        self.assertEqual(self.s.store.verify(WORLD).to_dict(),self.s.store.load(WORLD).to_dict())

    def test_real_travel_and_safe_return_keep_cash_inventory_and_replay(self):
        self.enter('mage');s=self.s;before=dict(s.store.load(WORLD).resources[PLAYER])
        for _ in range(12):s.combat.record('step',milliseconds=100,input={**IDLE,'mx':1})
        self.assertGreater(s.combat.view()['combat']['player']['x'],150)
        with self.assertRaises(Exception):self.act('combat_leave')
        for _ in range(12):s.combat.record('step',milliseconds=100,input={**IDLE,'mx':-1})
        self.act('combat_leave');s.advance(19);s.combat.pump(s.combat.last+1)
        self.assertEqual(s.combat.view()['combat']['status'],'returning')
        s.advance(1);s.combat.pump(s.combat.last+1)
        state=s.store.load(WORLD)
        self.assertEqual(state.entities[PLAYER]['location_id'],'farm')
        self.assertEqual(s.combat.view()['combat']['status'],'village')
        self.assertEqual(dict(state.resources[PLAYER]),before)
        self.assertEqual(s.store.verify(WORLD).to_dict(),state.to_dict())
    def test_real_clock_is_independent_of_economy_speed_and_input_debt_is_bounded(self):
        self.enter();s=self.s
        for speed in (10,60,600,3600):
            self.act('time',paused=False,speed=speed)
            before=s.combat.view()['combat']['clock'];now=s.combat.last+1000
            s.combat.pump(now)
            self.assertEqual(s.combat.view()['combat']['clock']-before,200)
        self.act('combat_pause',paused=True);before=s.combat.view()['combat']['clock'];s.combat.pump(s.combat.last+10)
        self.assertEqual(s.combat.view()['combat']['clock'],before)
        self.act('combat_pause',paused=False)
        s.combat.input({**IDLE,'mx':1});x=s.combat.view()['combat']['player']['x']
        s.combat.pump(s.combat.last+1) # Stale input cannot keep walking.
        self.assertEqual(s.combat.view()['combat']['player']['x'],x)
    def test_death_respawn_is_explicit_legal_and_does_not_mint_resources(self):
        self.enter('mage');s=self.s;state=s.store.load(WORLD)
        # Explicit test-only vulnerability fixture; production has no HP endpoint.
        s.store.append(WORLD,'fixture-vulnerable',state.revision,[DomainEvent('PlayerVitalChanged',None,'test vulnerability fixture',state.time,{'player_id':PLAYER,'vital':'hp','previous':75,'current':1,'source':'test-scenario'})],rpg_authorized=True)
        s.store.snapshot(WORLD)
        for _ in range(30):s.combat.record('step',milliseconds=100,input={**IDLE,'mx':1})
        for _ in range(200):
            if s.combat.view()['combat']['status']=='dead':break
            s.combat.record('step',milliseconds=100,input=IDLE)
        self.assertEqual(s.combat.view()['combat']['status'],'dead')
        self.assertEqual(s.combat.view()['vitals']['hp']['current'],0)
        self.act('combat_leave');s.advance(20);s.combat.pump(s.combat.last+1)
        v=s.combat.view();self.assertEqual(v['location_id'],'farm');self.assertEqual(v['vitals']['hp']['current'],37)
        self.assertEqual(sum(r.get('coin_copper',0) for r in s.store.load(WORLD).resources.values()),12)
        self.assertEqual(s.store.verify(WORLD).to_dict(),s.store.load(WORLD).to_dict())
    def test_hostile_commands_and_village_actions_in_combat_are_atomic(self):
        self.enter();s=self.s;before=s.store.load(WORLD).to_dict()
        for action,data in [('combat_class',{'class_id':'mage'}),('work',{'recipe_id':'x'}),('rest',{}),('walk',{'site_id':'market'}),('combat_pause',{'paused':1}),('combat_leave',{'hp':140})]:
            with self.assertRaises((ValueError,TypeError)):self.act(action,**data)
            self.assertEqual(s.store.load(WORLD).to_dict(),before)
        for data in [{**IDLE,'hp':999},{**IDLE,'mx':float('inf')},{**IDLE,'attack':1}]:
            with self.assertRaises(ValueError):s.combat.input(data)
        self.assertEqual(s.store.load(WORLD).to_dict(),before)

    def test_short_ability_press_is_latched_until_one_real_step(self):
        self.enter('mage');s=self.s;s.combat.last=time.monotonic();s.combat.credit=0.
        s.combat.input({**IDLE,'utility':True});s.combat.input(dict(IDLE))
        s.combat.pump(s.combat.last+.11)
        self.assertEqual(s.combat.view()['vitals']['mp']['current'],95)
        self.assertTrue(s.combat.view()['combat']['cooldowns']['utility']>0)

    def test_combat_service_resumes_pending_engine_travel_and_rejects_untrusted_events(self):
        self.act('combat_class',class_id='warrior');self.act('walk',site_id='farm');self.s.advance(100)
        before=self.s.store.load(WORLD).to_dict()
        with self.assertRaises(ValueError):self.act('travel',route_id='farm-glade')
        self.assertEqual(self.s.store.load(WORLD).to_dict(),before)
        self.act('combat_enter');s=self.s
        # Recreating the adapter must use the existing ledger, including a trip
        # that has started but has not yet reached the encounter.
        s.combat=CombatService(s,WORLD,PLAYER)
        self.assertTrue(s.combat.watching)
        s.advance(20);s.combat.pump(s.combat.last+1)
        self.assertEqual(s.combat.view()['combat']['status'],'active')
        before=s.store.load(WORLD)
        with self.assertRaises(InvalidEvent):
            s.store.append(WORLD,'untrusted-combat',before.revision,[DomainEvent(
                'PlayerCombatAction',PLAYER,'untrusted attempt',before.time,
                {'player_id':PLAYER,'action':'step','milliseconds':100,'input':IDLE})])
        self.assertEqual(s.store.load(WORLD).to_dict(),before.to_dict())
        self.assertEqual(s.store.verify(WORLD).to_dict(),before.to_dict())

if __name__=='__main__':unittest.main()
