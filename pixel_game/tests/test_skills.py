"""SQLite/real combat/work/food, persistent duplicate rejection and source bounds."""
from pathlib import Path
from types import SimpleNamespace
import sys
import unittest
sys.path.insert(0,str(Path(__file__).resolve().parents[1]))
from engine_bridge import EngineReadSession,WORLD,PLAYER
from combat_service import CombatService
from carlos_sim import SQLiteEventStore,TimeEngine
from carlos_sim.store import DuplicateCommand,InvalidEvent
from carlos_sim.pixel_progression import BAKER_RECIPE
from skills_fixture import earn_points,seed_survival_source


class SkillsTests(unittest.TestCase):
    def session(self):
        s=EngineReadSession(economic_play=True);self.addCleanup(s.close);return s

    def test_real_start_has_no_prototype_budget_or_practice_endpoint_and_reads_are_pure(self):
        s=self.session()
        s.control(dict(action='combat_class',class_id='mage',command_id='skill-class'))
        s.control(dict(action='equipment_setup',command_id='skill-setup'))
        before=s.store.load(WORLD).to_dict();view=s.combat.view()
        self.assertEqual(view['skills']['points'],0);self.assertEqual(view['skills']['acquired'],[])
        self.assertEqual(len(view['skills']['items']),15)
        self.assertEqual(sum(len(row['requires']) for row in view['skills']['items']),12)
        self.assertTrue(all(row['status']=='locked' for row in view['skills']['items']))
        self.assertEqual(view['skills']['survival'],{'level':1,'xp':0})
        self.assertNotIn('wild_food',before['resources']['market'])
        for action,data in [('skill_practice',{'domain':'combat'}),('skill_acquire',{'skill_id':'arms','expected_spent':0}),
                            ('skill_acquire',{'skill_id':'arms','expected_spent':0,'points':7})]:
            with self.assertRaises((ValueError,InvalidEvent)):s.control(dict(action=action,command_id=action+str(len(data)),**data))
            self.assertEqual(s.store.load(WORLD).to_dict(),before)
        view['skills']['items'][0]['requires'].append('forge');view['skills']['points']=999
        s.control(dict(action='equipment_setup',command_id='repeated-setup'))
        self.assertEqual(s.store.verify(WORLD).to_dict(),before)

    def test_earned_budget_real_work_and_durable_command_across_restart(self):
        s=self.session();view=earn_points(s)
        self.assertEqual(view['skills']['points'],2);self.assertEqual(view['development']['points'],3)
        before=view['gear']['effective']['damage']
        command=dict(action='skill_acquire',skill_id='arms',expected_spent=0,command_id='durable-skill')
        s.control(command);state=s.store.verify(WORLD).to_dict()
        self.assertGreater(s.combat.view()['gear']['effective']['damage'],before)
        s.commands.clear();s.control(command);self.assertEqual(s.store.verify(WORLD).to_dict(),state)
        for data in ({'skill_id':'gather'},{'expected_spent':False},{'expected_spent':0.0}):
            with self.assertRaises(DuplicateCommand):s.control({**command,**data})
        path=s.store.db.execute('PRAGMA database_list').fetchone()[2]
        with SQLiteEventStore(path) as db:
            clock=TimeEngine(db);clock.open_session(WORLD)
            service=CombatService(SimpleNamespace(store=db),WORLD,PLAYER)
            service.acquire_skill('durable-skill',{'skill_id':'arms','expected_spent':0})
            self.assertEqual(db.verify(WORLD).to_dict(),state)
        s.control(dict(action='skill_acquire',skill_id='tools',expected_spent=1,command_id='learn-tools'))
        self.assertEqual(s.combat.view()['skills']['points'],0)
        self.assertEqual(s.combat.view()['development']['rules']['baker_xp_per_job'],25)
        self.assertEqual(s.combat.view()['development']['points'],3)
        s.control(dict(action='walk',site_id='bakery',command_id='workshop-walk'));s.advance(100)
        work=dict(action='work',recipe_id=BAKER_RECIPE,command_id='actual-skilled-work')
        s.control(work);before=s.store.load(WORLD)
        s.advance(89);self.assertEqual(s.combat.view()['development']['baker'],{'level':1,'xp':0})
        s.advance(1);self.assertEqual(s.combat.view()['development']['baker'],{'level':1,'xp':25})
        after=s.store.load(WORLD)
        self.assertEqual(after.resources[PLAYER]['coin_copper']-before.resources[PLAYER]['coin_copper'],2)
        old=after.to_dict();s.control(work);self.assertEqual(s.store.verify(WORLD).to_dict(),old)
        self.assertEqual(s.combat.view()['skills']['points'],0)

    def test_real_food_transfer_practice_timer_and_meal_consumption_do_not_mint_resources(self):
        s=self.session();seed_survival_source(s);earn_points(s,all_monsters=True)
        s.control(dict(action='skill_acquire',skill_id='gather',expected_spent=0,command_id='learn-gather'))
        def state():return s.store.load(WORLD)
        def forage(cid):return s.gateway.forage(command_id=cid,expected_revision=state().revision)
        first=forage('first');self.assertEqual(first.details['remaining_seconds'],48)
        initial_food=state().resources[PLAYER]['food']
        s.advance(47);self.assertEqual(state().resources[PLAYER]['food'],initial_food)
        before=state().to_dict()
        with self.assertRaises(InvalidEvent):s.control(dict(action='skill_acquire',skill_id='arms',expected_spent=1,command_id='while-foraging'))
        self.assertEqual(state().to_dict(),before)
        s.advance(1);self.assertEqual(state().resources[PLAYER]['food'],initial_food+1)
        self.assertEqual(s.combat.view()['skills']['survival'],{'level':1,'xp':1})
        before=state().to_dict()
        with self.assertRaises(DuplicateCommand):forage('first')
        self.assertEqual(state().to_dict(),before)
        s.gateway.eat(command_id='meal-1',expected_revision=state().revision)
        self.assertEqual(s.combat.view()['skills']['survival'],{'level':2,'xp':0})
        forage('second');s.advance(48);s.gateway.eat(command_id='meal-2',expected_revision=state().revision)
        forage('third');s.advance(48)
        self.assertEqual(s.combat.view()['skills']['survival'],{'level':3,'xp':0})
        self.assertLessEqual(state().resources['market']['wild_food'],17)
        s.control(dict(action='skill_acquire',skill_id='rations',expected_spent=1,command_id='learn-rations'))
        old=state();s.gateway.eat(command_id='ration-meal',expected_revision=old.revision);new=state()
        self.assertEqual(new.resources[PLAYER]['food'],old.resources[PLAYER]['food']-1)
        self.assertEqual(new.player_needs[PLAYER]['hunger'],max(0,old.player_needs[PLAYER]['hunger']-42))
        self.assertEqual(new.rpg_profiles[PLAYER]['skills']['points'],1)
        self.assertEqual(new.rpg_profiles[PLAYER]['development']['points'],6)
        self.assertEqual(s.store.verify(WORLD).to_dict(),new.to_dict())
