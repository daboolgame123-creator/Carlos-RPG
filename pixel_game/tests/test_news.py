"""Read the bulletin in a real world and compare each transition to its ledger."""
from pathlib import Path
import sys
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from engine_bridge import EngineReadSession, PLAYER, WORLD


class NewsTests(unittest.TestCase):
    def test_market_news_tracks_real_stock_price_work_and_delivery(self):
        session = EngineReadSession(economic_play=True)
        self.addCleanup(session.close)

        def command(action, cid, **fields):
            return session.control({'action': action, 'command_id': cid, **fields})

        def by_kind(view, kind):
            expected, = [row for row in view['news_board'] if row['kind'] == kind]
            self.assertLessEqual(expected['at'], view['time_seconds'])
            return expected

        opening = session.snapshot()
        work = by_kind(opening, 'work')
        recipe = session.store.load(WORLD).production_recipes['carlos-baker-contract']
        self.assertTrue(work['active'])
        self.assertEqual((work['site_id'], work['wage'], work['duration']),
                         (recipe['site_id'], recipe['wage_coin'], recipe['duration_seconds']))
        self.assertEqual(set(work), {'id','at','kind','site_id','active','wage','duration','resource','quantity'})
        session.advance(170)
        quoted = session.snapshot()
        by_kind(quoted, 'available')
        quote, = session.gateway.offers().details['offers']
        sold = command('buy', 'buy-out', offer_id=quote['offer_id'],
                       quantity=quote['available'], unit_price=quote['unit_price'])
        depleted = by_kind(sold, 'depleted')
        self.assertEqual(depleted['reason'], 'sold_out')
        empty = session.store.load(WORLD)
        self.assertEqual(empty.market_offers[quote['offer_id']]['status'], 'filled')
        self.assertEqual(empty.resources['market']['food'], 0)
        for _ in range(3):
            self.assertEqual(session.snapshot()['news_board'], sold['news_board'])
            self.assertEqual(session.store.load(WORLD).revision, sold['revision'])

        self.assertIsNone(command('travel','go',route_id='bakery-market')['news_board'])
        session.advance(40)
        self.assertIsNone(session.snapshot()['news_board'])
        for i in range(2):
            started = command('work',f'bake-{i}',recipe_id='carlos-baker-contract')
            self.assertIsNone(started['news_board'])
            session.advance(recipe['duration_seconds'])
        self.assertIsNone(command('travel','return',route_id='bakery-market')['news_board'])
        session.advance(40)
        arrived = session.snapshot()
        self.assertFalse(by_kind(arrived, 'work')['active'])
        production = by_kind(arrived, 'production')
        ready = session.store.load(WORLD)
        job = ready.production_jobs[production['job_id']]
        self.assertEqual(job['npc_id'], PLAYER)
        self.assertEqual(production['quantity'], job['output_after']-job['output_before'])
        self.assertEqual(production['at'], job['finished_at'])
        self.assertFalse(any(row['kind']=='price' for row in arrived['news_board']))

        # Clock only: Huda brings a real loaf and Salma posts the new quote.
        session.advance(90)
        restocked = session.snapshot()
        new_quote, = session.gateway.offers().details['offers']
        self.assertGreater(new_quote['available'], 0)
        self.assertEqual(by_kind(restocked, 'restocked')['resource'], new_quote['resource'])
        change = by_kind(restocked, 'price')
        self.assertEqual((change['before'], change['price']), (quote['unit_price'], new_quote['unit_price']))
        self.assertNotEqual(change['before'], change['price'])
        self.assertNotIn('reason', change)
        self.assertNotIn('depleted', {row['kind'] for row in restocked['news_board']})
        state = session.store.load(WORLD)
        self.assertGreater(state.supply_circuits['huda']['deliveries'], empty.supply_circuits['huda']['deliveries'])
        self.assertEqual(sum(stock.get('coin_copper',0) for stock in state.resources.values()), 12)
        self.assertEqual(len({row['id'] for row in restocked['news_board']}), len(restocked['news_board']))
        self.assertEqual(session.store.verify(WORLD).to_dict(), state.to_dict())
