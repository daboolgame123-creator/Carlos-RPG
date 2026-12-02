"""Workshop display and receipts against a real isolated village."""
import sys
import unittest
from pathlib import Path
from types import SimpleNamespace

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from engine_bridge import EngineReadSession, PLAYER, WORLD
from carlos_sim.store import InvalidEvent
from workshop_view import local_contracts


class WorkshopTests(unittest.TestCase):
    def setUp(self):
        self.session = EngineReadSession(economic_play=True)
        self.addCleanup(self.session.close)

    def test_local_work_consumes_real_input_and_records_output_and_wage_at_due(self):
        session = self.session
        self.assertEqual(session.snapshot()['economy']['contracts'], [])
        crossing = session.control({'command_id': 'go', 'action': 'travel', 'route_id': 'bakery-market'})
        self.assertEqual(crossing['economy']['contracts'], [])
        session.advance(40)
        before = session.store.load(WORLD)
        stock = before.resources['bakery']
        contract, = session.snapshot()['economy']['contracts']
        self.assertEqual(contract['inputs'], [
            {'resource': 'grain', 'required': 1, 'available': stock['grain'], 'missing': 0}])
        self.assertEqual(contract['tool'], {'resource': 'oven', 'available': stock['oven'], 'reserved': 0})
        self.assertEqual(contract['output'], {'resource': 'food', 'quantity': 1, 'in_stock': stock['food']})
        self.assertEqual(contract['blockers'], [])
        command = {'action': 'work', 'recipe_id': contract['recipe_id']}
        running = session.control({'command_id': 'work-1', **command})['economy']
        self.assertEqual(running['jobs'][0]['result'], None)
        self.assertEqual(running['jobs'][0]['wage_paid'], None)
        self.assertEqual(running['contracts'][0]['inputs'][0]['available'], stock['grain'] - 1)
        self.assertEqual(running['contracts'][0]['tool']['reserved'], 1)
        session.advance(contract['duration_seconds'] - 1)
        self.assertEqual(session.snapshot()['economy']['jobs'][0]['status'], 'running')
        session.advance(1)
        done = session.snapshot()['economy']['jobs'][0]
        after = session.store.load(WORLD)
        self.assertEqual(done['result'], {'resource': 'food', 'quantity': 1})
        self.assertEqual(done['wage_paid'], contract['wage_coin'])
        self.assertEqual(done['paid_at'], done['due'])
        self.assertEqual(after.resources['bakery']['food'] - stock['food'], 1)
        self.assertEqual(after.resources[PLAYER]['coin_copper'] - before.resources[PLAYER]['coin_copper'], 2)
        session.control({'command_id': 'work-2', **command})
        session.advance(90)
        self.assertEqual(session.snapshot()['economy']['contracts'][0]['blockers'], ['wage'])
        before_refusal = session.store.load(WORLD).to_dict()
        with self.assertRaises((ValueError, InvalidEvent)):
            session.control({'command_id': 'work-3', **command})
        self.assertEqual(session.store.verify(WORLD).to_dict(), before_refusal)

    def test_material_shortage_and_unknown_stock_are_distinct_read_states(self):
        original = self.session.store.load(WORLD)
        recipe = original.production_recipes['carlos-baker-contract']
        term = {'recipe_id': recipe['id'], 'wage_coin': recipe['wage_coin']}
        stock = dict(original.resources['bakery'])
        state = SimpleNamespace(production_recipes=original.production_recipes, production_jobs={},
                                resources={'bakery': stock})
        for amount, expected_missing in ((0, 1), (None, None)):
            with self.subTest(amount=amount):
                stock['grain'] = amount
                contract, = local_contracts(state, [term])
                self.assertEqual(contract['inputs'][0]['missing'], expected_missing)
                self.assertEqual(contract['inputs'][0]['available'], amount)
                self.assertIn('inputs', contract['blockers'])
