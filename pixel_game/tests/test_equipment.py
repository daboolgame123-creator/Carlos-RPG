"""Actual local authority, SQLite events and equipment replay acceptance."""
import json
from pathlib import Path
import sys
import unittest
sys.path.insert(0,str(Path(__file__).resolve().parents[1]))
from engine_bridge import EngineReadSession,WORLD,PLAYER
from carlos_sim import DomainEvent
from carlos_sim.store import InvalidEvent


class EquipmentTests(unittest.TestCase):
    def setUp(self):
        self.s=EngineReadSession(economic_play=True);self.addCleanup(self.s.close);self.serial=0
        self.act('combat_class',class_id='warrior')
        self.act('equipment_setup')

    def act(self,action,**data):
        self.serial+=1
        return self.s.control({'command_id':f'gear-{self.serial}','action':action,**data})

    def test_initial_kit_once_read_only_comparison_and_actual_removal(self):
        s=self.s;before=s.store.load(WORLD).to_dict();view=s.combat.view()
        self.assertEqual(len(view['gear']['items']),7)
        self.assertTrue(s.snapshot()['economy']['equipment_configured'])
        self.assertTrue(s.snapshot()['economy']['inventory_configured'])
        self.assertEqual(view['gear']['effective']['family'],'sword')
        self.assertEqual({r['family'] for r in view['gear']['items'] if r['slot']=='weapon'},
                         {'sword','axe','dagger','spear','bow','staff'})
        json.dumps(view)  # Immutable engine mappings must remain JSON-safe.
        view['items']['training-sword']['damage']=999
        view['gear']['items'][0]['effective']['damage']=999
        self.assertNotEqual(s.combat.view()['items']['training-sword']['damage'],999)
        self.assertNotEqual(s.combat.view()['gear']['items'][0]['effective']['damage'],999)
        self.assertEqual(s.store.verify(WORLD).to_dict(),before)
        self.act('equipment_setup');self.assertEqual(s.store.load(WORLD).to_dict(),before)
        self.act('equipment_equip',item='woodland-axe')
        self.assertEqual(s.combat.view()['gear']['effective']['family'],'axe')
        self.act('equipment_remove',slot='weapon')
        self.assertEqual(s.combat.view()['gear']['effective']['family'],'unarmed')
        self.assertEqual(len(s.combat.view()['gear']['items']),7)
        self.assertEqual(s.store.verify(WORLD).to_dict(),s.store.load(WORLD).to_dict())

    def test_forged_items_stats_actor_and_repair_rejected_with_no_world_changes(self):
        before=self.s.store.load(WORLD).to_dict()
        for action,data in [('equipment_equip',{'item':'gate-plate'}),
                            ('equipment_equip',{'item':'training-sword','damage':999}),
                            ('equipment_equip',{'item':'training-sword','player_id':'salma'}),
                            ('equipment_setup',{'source':'warden'}),
                            ('equipment_remove',{'slot':'other'}),
                            ('equipment_repair',{'item':'training-sword'})]:
            with self.subTest(action=action,data=data),self.assertRaises((ValueError,InvalidEvent)):
                self.act(action,**data)
            self.assertEqual(self.s.store.load(WORLD).to_dict(),before)

    def test_travel_cannot_be_replaced_by_equipment_and_duplicate_is_exact_once(self):
        s=self.s
        self.act('map_travel',site_id='bakery');before=s.store.load(WORLD).to_dict()
        with self.assertRaises((ValueError,InvalidEvent)):self.act('equipment_equip',item='practice-bow')
        self.assertEqual(s.store.verify(WORLD).to_dict(),before)
        s.advance(40)
        command={'command_id':'same-equipment','action':'equipment_equip','item':'practice-bow'}
        s.control(command);state=s.store.load(WORLD).to_dict();s.control(command)
        self.assertEqual(s.store.load(WORLD).to_dict(),state)
        with self.assertRaises(ValueError):s.control({**command,'item':'woodland-axe'})

    def test_actual_battle_grants_sourced_loot_xp_and_mastery_without_minting_money(self):
        s=self.s;cash=dict(s.store.load(WORLD).resources[PLAYER])
        self.act('equipment_equip',item='practice-bow')
        self.act('walk',site_id='farm');s.advance(100)
        self.act('combat_enter');s.advance(20);s.combat.pump(s.combat.last+1)
        from carlos_sim.pixel_combat import IDLE
        for _ in range(18):s.combat.record('explore_step',milliseconds=100,input={**IDLE,'mx':1})
        for _ in range(90):
            slime=s.combat.view()['combat']['enemies'][0]
            if not slime['hp']:break
            s.combat.record('explore_step',milliseconds=100,input={**IDLE,'attack':True,
                'target_x':slime['x'],'target_y':slime['y']})
        view=s.combat.view();self.assertEqual(view['progress']['xp_current'],25)
        drop=next(r for r in view['gear']['items'] if r['id']=='iron-sword')
        self.assertEqual(drop['source'],'loot:slime')
        self.assertEqual(view['development']['combat']['warrior']['xp'],75)
        self.assertEqual(dict(s.store.load(WORLD).resources[PLAYER]),cash)
        self.assertFalse(view['gear']['can_change'])
        with self.assertRaises((ValueError,InvalidEvent)):self.act('equipment_equip',item='iron-sword')
        before=s.store.load(WORLD).to_dict();self.assertEqual(s.store.verify(WORLD).to_dict(),before)
        for _ in range(5):s.combat.record('explore_step',milliseconds=100,input=IDLE)
        self.assertEqual(s.combat.view()['progress']['xp_current'],25)
