"""Real SQLite/HTTP authority and durable command receipts across reopen."""
import json
from pathlib import Path
from types import SimpleNamespace
import sys
import unittest
sys.path.insert(0,str(Path(__file__).resolve().parents[1]))
from engine_bridge import EngineReadSession, WORLD, PLAYER
from combat_service import CombatService
from carlos_sim import SQLiteEventStore, TimeEngine, DomainEvent
from carlos_sim.store import DuplicateCommand, InvalidEvent
from durability_fixture import seed_repair_fixture, battle_and_return


class DurabilityTests(unittest.TestCase):
    def test_default_world_has_no_free_materials_or_implicit_service(self):
        with_session=EngineReadSession(economic_play=True)
        self.addCleanup(with_session.close)
        s=with_session
        for action,data in [('combat_class',{'class_id':'warrior'}),('equipment_setup',{})]:
            s.control({'action':action,'command_id':action,**data})
        state=s.store.load(WORLD)
        self.assertFalse(state.equipment_repair_services)
        self.assertNotIn('wood',state.resources[PLAYER]);self.assertNotIn('iron_fitting',state.resources[PLAYER])
        before=state.to_dict();view=s.combat.view()
        self.assertTrue(view['gear']['durability_enabled'])
        self.assertTrue(all(not q['allowed'] for r in view['gear']['items'] for q in r.get('repairs',[])))
        view['gear']['items'][0]['condition']=0
        self.assertEqual(s.store.verify(WORLD).to_dict(),before)

    def test_persisted_retry_after_cache_eviction_restart_and_changed_payload(self):
        s=EngineReadSession(economic_play=True);self.addCleanup(s.close)
        seed_repair_fixture(s);view=battle_and_return(s)
        row=next(r for r in view['gear']['items'] if r['id']=='practice-bow')
        q=next(q for q in row['repairs'] if q['method']=='smith')
        self.assertTrue(q['allowed'],q)
        payload={k:q[k] for k in ('item','method','service_id','expected_condition','expected_nonce')}
        command=dict(command_id='durable-repair',action='equipment_repair',**payload)
        before=s.store.load(WORLD);money=sum(r.get('coin_copper',0) or 0 for r in before.resources.values())
        s.control(command);after=s.store.verify(WORLD).to_dict()
        self.assertEqual(after['rpg_profiles'][PLAYER]['durability']['items']['practice-bow'],1000)
        self.assertEqual(sum(r.get('coin_copper',0) or 0 for r in after['resources'].values()),money)
        s.commands.clear();s.control(command)
        self.assertEqual(s.store.verify(WORLD).to_dict(),after)
        with self.assertRaises(DuplicateCommand):s.control({**command,'item':'training-sword'})
        for value in (False,0.0):
            with self.assertRaises(DuplicateCommand):s.control({**command,'expected_nonce':value})
            self.assertEqual(s.store.load(WORLD).to_dict(),after)
        path=s.store.path if hasattr(s.store,'path') else s.store.db.execute('PRAGMA database_list').fetchone()[2]
        with SQLiteEventStore(path) as reopened:
            clock=TimeEngine(reopened);clock.open_session(WORLD)
            service=CombatService(SimpleNamespace(store=reopened),WORLD,PLAYER)
            service.repair('durable-repair',payload)
            self.assertEqual(reopened.verify(WORLD).to_dict(),after)
            with self.assertRaises(DuplicateCommand):service.repair('durable-repair',{**payload,'method':'self'})
        self.assertEqual(s.store.load(WORLD).to_dict(),after)

    def test_service_requires_bootstrap_real_smith_tool_and_no_client_configuration(self):
        s=EngineReadSession(economic_play=True);self.addCleanup(s.close)
        state=s.store.load(WORLD)
        event=DomainEvent('EquipmentRepairServiceConfigured',None,'hostile',0,
                          dict(id='fake',smith_id='salma',site_id='market',unit_price=1))
        for bootstrap in (False,True):
            with self.assertRaises(InvalidEvent):s.store.append(WORLD,'fake'+str(bootstrap),state.revision,[event],bootstrap=bootstrap)
            self.assertEqual(s.store.load(WORLD).to_dict(),state.to_dict())
