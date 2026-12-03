"""Finite playable mining/charcoal/forge/repair against real SQLite authority."""
import json
from pathlib import Path
from dataclasses import replace
from tempfile import TemporaryDirectory
import sys
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
sys.path.insert(0, str(Path(__file__).resolve().parent))
from engine_bridge import EngineReadSession, WORLD, PLAYER
from carlos_sim import SQLiteEventStore
from carlos_sim.store import InvalidEvent
from durability_fixture import battle_and_return
from world_content import (MINE, FORGE, KILN, FOREST, MINERS, SMITH, BURNER,
                           WOODCUTTER, MINE_CONTRACT, FORGE_CONTRACT, REPAIR_SERVICE,
                           configure_world_content)


def copper(state):
    return sum(stock.get('coin_copper', 0) for stock in state.resources.values())


class WorldContentTests(unittest.TestCase):
    def session(self):
        session = EngineReadSession(economic_play=True, world_content=True)
        self.addCleanup(session.close)
        self.serial = 0
        return session

    def call(self, session, method, *args, **kwargs):
        self.serial += 1
        return getattr(session.gateway, method)(*args, command_id=f'content-{self.serial}',
                                               expected_revision=session.store.load(WORLD).revision,
                                               **kwargs)

    def advance(self, session, seconds):
        while seconds:
            batch = min(seconds, 300)
            session.advance(batch)
            session.store.snapshot(WORLD)
            seconds -= batch

    def travel(self, session, road, seconds):
        session.walk_target = None
        self.call(session, 'move', road)
        self.advance(session, seconds)

    def buy(self, session, resource):
        offers = session.gateway.offers().details['offers']
        quote = next((offer for offer in offers if offer['resource'] == resource), None)
        self.assertIsNotNone(quote, (resource, offers))
        return self.call(session, 'buy', quote['offer_id'], 1, quote['unit_price'])

    def test_new_world_declares_sources_workers_and_service_without_player_gifts(self):
        session = self.session()
        state = session.store.verify(WORLD)
        self.assertEqual(state.time, 0)
        self.assertEqual(copper(state), 36)
        self.assertEqual(state.resources[MINE]['iron_ore_reserve'], 12)
        self.assertEqual(state.resources[FOREST]['standing_timber'], 12)
        for site, output in ((MINE, 'iron_ore'), (FOREST, 'wood'),
                             (KILN, 'charcoal'), (FORGE, 'iron_fitting')):
            self.assertEqual(state.resources[site][output], 0)
        self.assertEqual({who for who in (*MINERS, SMITH, BURNER, WOODCUTTER)
                          if who in state.npcs}, {*MINERS, SMITH, BURNER, WOODCUTTER})
        for material in ('iron_ore', 'charcoal', 'iron_fitting', 'wood'):
            self.assertEqual(state.resources[PLAYER][material], 0)
        self.assertEqual(dict(state.equipment_repair_services[REPAIR_SERVICE]),
                         {'smith_id': SMITH, 'site_id': FORGE, 'unit_price': 1})
        before = state.to_dict()
        with self.assertRaises(ValueError):
            self.call(session, 'work', MINE_CONTRACT)
        self.assertEqual(session.store.verify(WORLD).to_dict(), before)
        self.assertNotIn(PLAYER, state.npcs)
        self.assertFalse(state.production_jobs)
        scene = session.snapshot()
        atlas = session.atlas_view()
        for view in (scene, atlas):
            self.assertEqual(view['clock_origin_seconds'], 21600)
            self.assertEqual(view['time_seconds'], 0)
            self.assertEqual(view['simulation']['speed'], 60)
        mine = next(place for place in atlas['places'] if place['id'] == MINE)
        self.assertFalse(mine['discovered'])
        self.assertNotIn(FORGE, {place['id'] for place in atlas['places']})
        crossing = session.control({'action': 'travel', 'route_id': 'market-mine',
                                    'command_id': 'content-public-arrival'})
        self.assertEqual(crossing['people'], [])
        self.advance(session, 89)
        self.assertFalse(next(place for place in session.atlas_view()['places']
                              if place['id'] == MINE)['discovered'])
        self.advance(session, 1)
        local = session.snapshot()
        self.assertEqual(local['location_id'], MINE)
        miners = [person for person in local['people'] if person['id'] in MINERS]
        self.assertEqual({person['id'] for person in miners}, set(MINERS))
        public_fields = {'id', 'name', 'profession', 'activity', 'activity_code', 'location_id', 'x', 'y'}
        for person in miners:
            self.assertEqual(person['profession'], 'عامل منجم')
            self.assertEqual(set(person), public_fields)
            self.assertTrue({'needs', 'goals', 'beliefs', 'resources', 'trust'}.isdisjoint(person))
        discovered = session.atlas_view()['places']
        self.assertTrue(next(place for place in discovered if place['id'] == MINE)['discovered'])
        self.assertFalse(next(place for place in discovered if place['id'] == FORGE)['discovered'])

    def test_real_player_mine_buy_carry_deposit_forge_and_repair_replay(self):
        session = self.session()
        battle_and_return(session)
        self.assertEqual(session.store.load(WORLD).entities[PLAYER]['location_id'], 'market')
        self.travel(session, 'market-mine', 90)
        before = session.store.load(WORLD)
        reserve = before.resources[MINE]['iron_ore_reserve']
        started = self.call(session, 'work', MINE_CONTRACT)
        running = session.store.load(WORLD)
        self.assertEqual(running.resources[MINE]['iron_ore_reserve'], reserve - 1)
        self.assertEqual(running.production_jobs[started.details['job_id']]['npc_id'], PLAYER)
        self.advance(session, 119)
        almost = session.store.load(WORLD)
        self.assertEqual(almost.production_jobs[started.details['job_id']]['status'], 'running')
        self.assertEqual(almost.resources[PLAYER]['coin_copper'], before.resources[PLAYER]['coin_copper'])
        self.advance(session, 1)
        mined = session.store.load(WORLD)
        self.assertEqual(mined.production_jobs[started.details['job_id']]['work_wage']['amount'], 1)
        self.assertEqual(mined.resources[PLAYER]['coin_copper'], before.resources[PLAYER]['coin_copper'] + 1)
        self.buy(session, 'iron_ore')
        before = session.store.load(WORLD).to_dict()
        with self.assertRaises(ValueError):
            self.call(session, 'deposit_material', FORGE_CONTRACT, 'iron_ore', 1)
        self.assertEqual(session.store.verify(WORLD).to_dict(), before)
        self.travel(session, 'mine-smithy', 120)
        self.travel(session, 'smithy-kiln', 40)
        self.buy(session, 'charcoal')
        fueled = session.store.load(WORLD)
        charcoal_jobs = [job for job in fueled.production_jobs.values()
                         if job['npc_id'] == BURNER and job['status'] == 'completed']
        self.assertTrue(charcoal_jobs)
        wood_trades = [trade for trade in fueled.market_trades.values()
                       if trade['buyer_id'] == BURNER and trade['resource'] == 'wood']
        self.assertTrue(wood_trades)
        self.assertTrue(any(job['npc_id'] == WOODCUTTER and job['status'] == 'completed'
                            for job in fueled.production_jobs.values()))
        self.call(session, 'move', 'smithy-kiln')
        before = session.store.load(WORLD).to_dict()
        with self.assertRaises(ValueError):
            self.call(session, 'deposit_material', FORGE_CONTRACT, 'charcoal', 1)
        self.assertEqual(session.store.verify(WORLD).to_dict(), before)
        self.advance(session, 40)
        deposit = {'action': 'deposit', 'recipe_id': FORGE_CONTRACT,
                   'resource': 'iron_ore', 'quantity': 1, 'command_id': 'content-adapter-ore'}
        for index, changes in enumerate(({'quantity': True}, {'quantity': 0}, {'quantity': 1001},
                                          {'owner_id': SMITH}, {'resource': 1})):
            before_bad_deposit = session.store.load(WORLD).to_dict()
            with self.assertRaises(ValueError):
                session.control({**deposit, **changes, 'command_id': f'content-adapter-bad-{index}'})
            self.assertEqual(session.store.verify(WORLD).to_dict(), before_bad_deposit)
        response = session.control(deposit)
        self.assertEqual(response['economy']['balances']['iron_ore'], 0)
        deposited = session.store.load(WORLD).to_dict()
        session.control(deposit)
        self.assertEqual(session.store.verify(WORLD).to_dict(), deposited)
        before = session.store.load(WORLD).to_dict()
        with self.assertRaises((ValueError, InvalidEvent)):
            self.call(session, 'work', FORGE_CONTRACT)
        self.assertEqual(session.store.verify(WORLD).to_dict(), before)
        response = session.control({'action': 'deposit', 'recipe_id': FORGE_CONTRACT,
                                    'resource': 'charcoal', 'quantity': 1,
                                    'command_id': 'content-adapter-charcoal'})
        self.assertEqual(response['economy']['balances']['charcoal'], 0)
        started = self.call(session, 'work', FORGE_CONTRACT)
        self.advance(session, 89)
        self.assertEqual(session.store.load(WORLD).production_jobs[started.details['job_id']]['status'], 'running')
        self.advance(session, 1)
        forged = session.store.load(WORLD)
        job = forged.production_jobs[started.details['job_id']]
        self.assertEqual(job['status'], 'completed')
        self.assertEqual(job['output_after'] - job['output_before'], 1)
        self.assertEqual(job['work_wage']['amount'], 1)
        self.buy(session, 'iron_fitting')
        gear = session.combat.view()['gear']
        vest = next(row for row in gear['items'] if row['id'] == 'scout-vest')
        self_quote = next(q for q in vest['repairs'] if q['method'] == 'self')
        self.assertTrue(self_quote['allowed'], self_quote)
        payload = {key: self_quote[key] for key in
                   ('item', 'method', 'service_id', 'expected_condition', 'expected_nonce')}
        session.combat.repair('content-self-repair', payload)
        after_self = session.store.load(WORLD)
        self.assertEqual(after_self.resources[PLAYER]['iron_fitting'], 0)
        receipt = after_self.rpg_profiles[PLAYER]['durability']['receipt']
        self.assertEqual((receipt['material'], receipt['material_cost']), ('iron_fitting', 1))
        bow = next(row for row in session.combat.view()['gear']['items'] if row['id'] == 'practice-bow')
        smith_quote = next(q for q in bow['repairs'] if q['method'] == 'smith')
        self.assertTrue(smith_quote['allowed'], smith_quote)
        smith_stock = after_self.resources[SMITH]['wood']
        player_coin = after_self.resources[PLAYER]['coin_copper']
        session.combat.repair('content-smith-repair', {key: smith_quote[key] for key in
                              ('item', 'method', 'service_id', 'expected_condition', 'expected_nonce')})
        final = session.store.verify(WORLD)
        self.assertEqual(final.resources[SMITH]['wood'], smith_stock - smith_quote['material_cost'])
        self.assertEqual(final.resources[PLAYER]['coin_copper'], player_coin - smith_quote['fee'])
        self.assertEqual(final.rpg_profiles[PLAYER]['durability']['items']['practice-bow'], 1000)
        self.assertEqual(copper(final), 36)
        rows = [json.loads(row[0]) for row in session.store.db.execute(
            'SELECT payload FROM events WHERE world_id=? ORDER BY seq', (WORLD,))]
        self.assertTrue(any(row['event_type'] == 'ProductionStarted'
                            and row['actor_id'] in MINERS
                            and row['cause'].startswith('autonomous production:') for row in rows))
        session.store.snapshot(WORLD)
        path = session.store.db.execute('PRAGMA database_list').fetchone()[2]
        with SQLiteEventStore(path) as reopened:
            self.assertEqual(reopened.verify(WORLD).to_dict(), final.to_dict())
            self.assertEqual(reopened.load(WORLD).to_dict(), final.to_dict())
            self.assertEqual(reopened.db.execute('PRAGMA integrity_check').fetchone(), ('ok',))

    def test_one_purchased_ore_cannot_back_six_sales(self):
        from carlos_sim import NPCMarketService
        from market_view import MarketCommandError

        session = self.session()
        self.travel(session, 'market-mine', 90)
        self.advance(session, 60)
        self.buy(session, 'iron_ore')
        opening = session.store.load(WORLD)
        listing = dict(action='sell', resource='iron_ore', quantity=1, unit_price=1)
        first = session.control({**listing, 'command_id': 'ore-list-0'})['economy']
        offer_id = first['sales'][0]['offer_id']
        self.assertEqual(first['sale_stock']['iron_ore'], {'available': 0, 'listed': 1})
        self.assertEqual(first['balances'], dict(opening.resources[PLAYER]))
        self.assertEqual(first['sale_receipts'], [])
        posted = session.store.load(WORLD).to_dict()
        for index in range(1, 6):
            with self.assertRaises(MarketCommandError) as rejected:
                session.control({**listing, 'command_id': f'ore-list-{index}'})
            self.assertEqual(rejected.exception.code, 'insufficient_owned')
            self.assertEqual(session.store.load(WORLD).to_dict(), posted)

        withdrawal = dict(action='withdraw', offer_id=offer_id, command_id='ore-withdraw')
        for _ in range(2):
            economy = session.control(withdrawal)['economy']
            self.assertEqual(economy['sale_stock']['iron_ore'], {'available': 1, 'listed': 0})
            self.assertEqual(economy['balances'], dict(opening.resources[PLAYER]))

        self.travel(session, 'mine-smithy', 120)
        self.advance(session, 60)  # The smith returns from buying ore at the mine.
        economy = session.control({**listing, 'command_id': 'ore-list-at-smithy'})['economy']
        offer_id = next(row['offer_id'] for row in economy['sales'] if row['status'] == 'open')
        before = session.store.load(WORLD)
        market = NPCMarketService(session.store, session.clock)
        result = market.buy(WORLD, SMITH, 'ore-sale-accepted', offer_id, 1, 1,
                            expected_revision=before.revision)
        sold = result.state
        self.assertEqual(sold.resources[PLAYER]['iron_ore'], 0)
        self.assertEqual(sold.resources[PLAYER]['coin_copper'], before.resources[PLAYER]['coin_copper'] + 1)
        self.assertEqual(sold.resources[SMITH]['iron_ore'], before.resources[SMITH]['iron_ore'] + 1)
        self.assertEqual(sold.resources[SMITH]['coin_copper'], before.resources[SMITH]['coin_copper'] - 1)
        self.assertEqual(copper(before), copper(sold))
        with self.assertRaises(InvalidEvent):
            market.buy(WORLD, SMITH, 'ore-sale-again', offer_id, 1, 1,
                       expected_revision=sold.revision)
        with self.assertRaises(MarketCommandError):
            session.control(dict(action='withdraw', offer_id=offer_id, command_id='ore-cancel-sold'))
        self.assertEqual(session.store.verify(WORLD).to_dict(), sold.to_dict())
        economy = session.snapshot()['economy']
        self.assertEqual(economy['sale_stock']['iron_ore'], {'available': 0, 'listed': 0})
        self.assertEqual([(receipt['quantity'], receipt['total_paid']) for receipt in economy['sale_receipts']],
                         [(1, 1)])

    def test_genesis_hook_rejects_runtime_or_duplicate_world_configuration(self):
        from carlos_sim import DomainEvent
        events = [DomainEvent('EntityCreated', None, 'test', 1,
                              {'id': PLAYER, 'controller': 'player', 'name': 'Carlos', 'location_id': 'home'})]
        before = list(events)
        with self.assertRaises(ValueError):
            configure_world_content(events)
        self.assertEqual(events, before)
        events = [DomainEvent('EntityCreated', None, 'test', 0,
                              {'id': PLAYER, 'controller': 'player', 'name': 'Carlos', 'location_id': 'home'})]
        configure_world_content(events)
        before = list(events)
        with self.assertRaises(ValueError):
            configure_world_content(events)
        self.assertEqual(events, before)

    def test_depleted_mine_rejects_new_work_without_events_or_refills(self):
        from carlos_sim import LivingWorldEngine, TimeEngine, PlayerGateway
        from play_physical_supply import seed_physical_supply
        from play_village_career_genesis import prepare_career_bakery_genesis
        from workshop_view import configure_village_shifts
        self.serial = 0
        with TemporaryDirectory(prefix='pixel-world-content-') as directory:
            with SQLiteEventStore(Path(directory) / 'finite.sqlite') as db:
                def genesis(events):
                    prepare_career_bakery_genesis(events)
                    configure_village_shifts(events)
                    configure_world_content(events)
                    for index, event in enumerate(events):
                        if (event.event_type == 'ResourceChanged' and event.data['owner_id'] == MINE
                                and event.data['resource'] == 'iron_ore_reserve'):
                            events[index] = replace(event, data={**event.data, 'current': 1})
                seed_physical_supply(db, personal_food=2, harvest_yield=3,
                                     initial_market_food=2, playable_demo=True,
                                     player_needs_enabled=True, trusted_genesis_hook=genesis)
                clock = TimeEngine(db)
                clock.open_session(WORLD)
                engine = LivingWorldEngine(db, clock, max_events_per_advance=5000,
                                           economic_enabled=True, agriculture_enabled=True,
                                           navigation_enabled=True, routines_enabled=True,
                                           survival_enabled=True, consumption_enabled=True,
                                           supply_enabled=True, multi_professional_markets_enabled=True,
                                           compound_procurement_enabled=True,
                                           professional_full_life_enabled=True)
                gateway = PlayerGateway(db, clock, world_id=WORLD, player_id=PLAYER, engine=engine)
                for index, (road, seconds) in enumerate((('home-market', 90), ('market-mine', 90))):
                    gateway.move(road, command_id=f'finite-move-{index}', expected_revision=db.load(WORLD).revision)
                    engine.advance(WORLD, seconds=seconds, command_id=f'finite-time-{index}',
                                   expected_revision=db.load(WORLD).revision)
                    db.snapshot(WORLD)
                state = db.verify(WORLD)
                self.assertEqual(state.resources[MINE]['iron_ore_reserve'], 0)
                self.assertGreater(state.resources[MINE]['coin_copper'], 0)
                before = state.to_dict()
                event_rows = tuple(db.db.execute('SELECT * FROM events ORDER BY seq'))
                with self.assertRaises(InvalidEvent):
                    gateway.work(MINE_CONTRACT, command_id='finite-refuse', expected_revision=state.revision)
                self.assertEqual(db.verify(WORLD).to_dict(), before)
                self.assertEqual(tuple(db.db.execute('SELECT * FROM events ORDER BY seq')), event_rows)
                engine.advance(WORLD, seconds=300, command_id='finite-after-depletion',
                               expected_revision=state.revision)
                final = db.verify(WORLD)
                self.assertEqual(final.resources[MINE]['iron_ore_reserve'], 0)
                jobs = [job for job in final.production_jobs.values()
                        if job['recipe_id'] == 'world01-finite-mining']
                self.assertEqual(len(jobs), 1)
                self.assertEqual(jobs[0]['status'], 'completed')
                self.assertEqual(copper(final), 36)
                clock.close_session(WORLD)
