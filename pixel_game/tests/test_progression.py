"""PIXEL-07 mechanics, exact-once practice, hostile commands and engine replay."""
from copy import deepcopy
from pathlib import Path
import sys
import unittest

sys.path.insert(0,str(Path(__file__).resolve().parents[1]))
from engine_bridge import EngineReadSession,WORLD,PLAYER
from carlos_sim.pixel_combat import configure,enter,step,IDLE,CLASSES,reward_kills
from carlos_sim import pixel_progression as growth
from carlos_sim.rpg_state import unknown_profile,validate_rpg_profile
from carlos_sim.store import InvalidEvent
from carlos_sim.production import finish_production


def character(kind='warrior',level=1):
    p=unknown_profile();p.update(level=level,xp_current=0,xp_goal=60)
    configure(p,kind);growth.enable(p)
    return p


class CharacterRulesTests(unittest.TestCase):
    def test_all_classes_keep_baseline_and_distinct_primary_abilities(self):
        for kind in CLASSES:
            p=character(kind);s=growth.stats(p,kind)
            for key in CLASSES[kind]:self.assertEqual(s[key],CLASSES[kind][key])
            self.assertEqual(growth.view(p)['attributes'],dict(zip(growth.ATTRIBUTES,growth.BASE_ATTRIBUTES[kind])))
            validate_rpg_profile(p)

    def test_each_attribute_changes_real_combat_values(self):
        for key in growth.ATTRIBUTES:
            p=character('mage' if key=='intelligence' else 'warrior',3)
            before=growth.stats(p,p['combat']['class_id']);damage=growth.damage(p,22)
            growth.allocate(p,key,0);after=growth.stats(p,p['combat']['class_id'])
            if key=='strength':self.assertGreater(growth.damage(p,22),damage)
            if key=='vitality':self.assertEqual(after['hp'],before['hp']+8)
            if key=='agility':self.assertGreater(after['speed'],before['speed']);self.assertLess(after['rate'],before['rate'])
            if key=='intelligence':self.assertGreater(after['mp'],before['mp']);self.assertGreater(after['heal'],before['heal']);self.assertGreater(growth.damage(p,22),damage)
            if key=='endurance':self.assertGreater(after['st'],before['st']);self.assertGreater(after['st_regen'],before['st_regen'])
            validate_rpg_profile(p)

    def test_allocation_rejects_stale_negative_bool_unknown_cap_and_empty(self):
        p=character(level=2);growth.allocate(p,'strength',0);before=deepcopy(p)
        for key,expected in [('strength',0),('strength',True),('strength',-1),('luck',1),(None,1)]:
            with self.assertRaises(ValueError):growth.allocate(p,key,expected)
            self.assertEqual(p,before)
        p=character()
        with self.assertRaises(ValueError):growth.allocate(p,'strength',0)
        p=character(level=20)
        for i in range(growth.BALANCE['attribute_cap']):growth.allocate(p,'strength',i)
        with self.assertRaises(ValueError):growth.allocate(p,'strength',growth.BALANCE['attribute_cap'])

    def test_allocation_and_reclass_preserve_injury_points_and_masteries(self):
        p=character(level=3);p['vitals']['hp']['current']=70
        growth.allocate(p,'vitality',0)
        self.assertEqual(p['vitals']['hp'],{'current':74,'max':148})
        growth.practice(p['development']['combat']['warrior'],110,'combat')
        dev=deepcopy(p['development'])
        for kind in ['mage','goblin','ranger','warrior']:
            configure(p,kind);self.assertEqual(p['development'],dev);validate_rpg_profile(p)
        self.assertLessEqual(p['vitals']['hp']['current']/p['vitals']['hp']['max'],.5)
        p['vitals']['hp']['current']=0;growth.allocate(p,'vitality',1)
        self.assertEqual(p['vitals']['hp']['current'],0)

    def test_real_damage_increases_only_current_class_mastery_and_not_combat_xp(self):
        for kind in CLASSES:
            p=character(kind);enter(p);c=p['combat'];c['player'].update(x=455.,y=270.)
            step(p,100,{**IDLE,'attack':True},progression=True)
            dealt=75-c['enemies'][0]['hp']
            self.assertGreater(dealt,0)
            self.assertEqual(p['development']['combat'][kind]['xp'],dealt)
            self.assertEqual(p['xp_current'],0)
            self.assertTrue(all(v==growth.track() for k,v in p['development']['combat'].items() if k!=kind))

    def test_air_swings_safe_idle_healing_and_defense_never_grant_practice(self):
        for kind in CLASSES:
            p=character(kind);enter(p);before=deepcopy(p['development'])
            for _ in range(12):step(p,100,{**IDLE,'attack':True,'utility':True,'special':True},progression=True)
            self.assertEqual(p['development'],before)

    def test_enemy_recovery_cannot_reset_practice_budget_or_duplicate_kill_reward(self):
        p=character();enter(p);c=p['combat'];c['enemies']=c['enemies'][:1]
        c['player'].update(x=455.,y=270.)
        for _ in range(12):
            e=c['enemies'][0];e.update(hp=75,x=490.,y=270.,mode='patrol')
            c['clock']=max(c['clock'],c['cooldowns']['attack'])
            step(p,100,{**IDLE,'attack':True},progression=True)
        self.assertEqual(p['development']['combat']['warrior']['xp'],75)
        e['hp']=0;reward_kills(p,{'slime'});xp=p['xp_current']
        reward_kills(p,{'slime'});self.assertEqual(p['xp_current'],xp)

    def test_multi_level_reward_and_mastery_cap_have_bounded_state(self):
        p=character();enter(p);c=p['combat'];e=c['enemies'][1];e.update(id='warden',hp=0)
        reward_kills(p,{'warden'})
        self.assertEqual((p['level'],p['development']['points']),(2,3))
        before=growth.damage(p,22)
        growth.practice(p['development']['combat']['warrior'],100,'combat')
        self.assertGreater(growth.damage(p,22),before)
        growth.practice(p['development']['combat']['warrior'],100000,'combat')
        self.assertEqual(p['development']['combat']['warrior'],{'level':10,'xp':0})
        self.assertGreater(growth.damage(p,22),before)
        growth.practice(p['development']['combat']['warrior'],100000,'combat')
        self.assertEqual(p['development']['combat']['warrior'],{'level':10,'xp':0})

    def test_allocated_damage_is_used_by_each_class_attack(self):
        for kind in CLASSES:
            p=character(kind,2)
            growth.allocate(p,'intelligence' if kind=='mage' else 'strength',0)
            expected=growth.damage(p,CLASSES[kind]['damage'])
            enter(p);c=p['combat'];c['player'].update(x=455.,y=270.)
            step(p,100,{**IDLE,'attack':True},progression=True)
            self.assertEqual(c['enemies'][0]['hp'],75-expected)
            validate_rpg_profile(p)

    def test_allocation_event_requires_capability_and_expected_spent(self):
        from carlos_sim.pixel_combat import project
        from carlos_sim import DomainEvent
        p=character(level=2)
        state={'rpg_profiles':{PLAYER:p},'entities':{PLAYER:{'location_id':'market'}}}
        event=DomainEvent('PlayerCombatAction',PLAYER,'test allocation',0,
                          {'player_id':PLAYER,'action':'allocate','attribute':'strength','expected_spent':0})
        with self.assertRaises(ValueError):project(state,event,authorized=False)
        self.assertEqual(p['development']['points'],3)
        project(state,event,authorized=True)
        self.assertEqual(p['development']['points'],2)
        with self.assertRaises(ValueError):project(state,event,authorized=True)
        self.assertEqual(p['development']['points'],2)
        enter(p)
        with self.assertRaises(ValueError):growth.allocate(p,'strength',1)

    def test_invalid_development_budget_and_mastery_are_rejected(self):
        for mutate in [lambda d:d.update(points=1),lambda d:d['allocated'].update(strength=True),
                       lambda d:d['combat']['warrior'].update(xp=100),lambda d:d['baker'].update(level=11)]:
            p=character();mutate(p['development'])
            with self.assertRaises(ValueError):validate_rpg_profile(p)


class ProgressionIntegrationTests(unittest.TestCase):
    def setUp(self):self.s=EngineReadSession(economic_play=True);self.serial=0
    def tearDown(self):self.s.close()
    def act(self,action,**data):
        self.serial+=1;return self.s.control({'action':action,'command_id':f'growth-{self.serial}',**data})

    def test_baker_completion_once_separate_from_combat_and_npc_production(self):
        self.act('combat_class',class_id='mage');self.act('walk',site_id='bakery');self.s.advance(40)
        before=self.s.store.load(WORLD);profile=deepcopy(before.to_dict()['rpg_profiles'][PLAYER])
        result=self.act('work',recipe_id=growth.BAKER_RECIPE)
        self.assertEqual(result['combat_view']['development']['baker'],growth.track())
        self.s.advance(89)
        self.assertEqual(self.s.combat.view()['development']['baker'],growth.track())
        self.s.advance(1);view=self.s.combat.view()
        self.assertEqual(view['development']['baker'],{'level':1,'xp':20})
        self.assertEqual(view['progress']['level'],profile['level'])
        self.assertEqual(view['progress']['xp_current'],profile['xp_current'])
        state=self.s.store.load(WORLD);job_id,job=next((k,j) for k,j in state.production_jobs.items() if j['npc_id']==PLAYER)
        self.assertEqual(job['work_wage']['amount'],2)
        self.assertEqual(sum(r.get('coin_copper',0) for r in state.resources.values()),12)
        with self.assertRaises(ValueError):finish_production(state.to_dict(),'production:'+job_id,job_id,state.time)
        for _ in range(3):self.s.snapshot()
        self.assertEqual(self.s.combat.view()['development']['baker'],{'level':1,'xp':20})
        self.act('work',recipe_id=growth.BAKER_RECIPE);self.s.advance(90)
        self.assertEqual(self.s.combat.view()['development']['baker'],{'level':2,'xp':10})
        # Wages and materials remain finite; no mastery reward for refused work.
        before=self.s.store.load(WORLD).to_dict()
        with self.assertRaises((ValueError,InvalidEvent)):self.act('work',recipe_id=growth.BAKER_RECIPE)
        self.assertEqual(self.s.store.load(WORLD).to_dict(),before)
        self.assertEqual(self.s.store.verify(WORLD).to_dict(),before)

    def test_no_remote_work_or_forged_xp_and_exact_command_replay(self):
        self.act('combat_class',class_id='warrior');before=self.s.store.load(WORLD).to_dict()
        for action,data in [('work',{'recipe_id':growth.BAKER_RECIPE}),('character_allocate',{'attribute':'strength','expected_spent':0}),
                            ('character_allocate',{'attribute':'strength','expected_spent':0,'points':10}),
                            ('combat_class',{'class_id':'mage','xp':100}),('grant_xp',{'amount':100})]:
            with self.assertRaises((ValueError,InvalidEvent)):self.act(action,**data)
            self.assertEqual(self.s.store.load(WORLD).to_dict(),before)
        self.act('walk',site_id='bakery');self.s.advance(40)
        command={'action':'work','command_id':'same-job','recipe_id':growth.BAKER_RECIPE}
        self.s.control(command);self.s.advance(90);self.s.control(command)
        self.assertEqual(self.s.combat.view()['development']['baker']['xp'],20)
        state=self.s.store.load(WORLD).to_dict();self.assertEqual(self.s.store.verify(WORLD).to_dict(),state)


if __name__=='__main__':unittest.main()
