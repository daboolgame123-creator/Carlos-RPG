"""01R: no player orders or purchases needed for a paid regional resale."""
import json
from pathlib import Path
import sys

import pytest

from carlos_sim import SQLiteEventStore, TimeEngine
from carlos_sim.domain import WorldState
from carlos_sim.food_peddler import REGIONAL_ROUTE, choose_walk, choose_purchase, choose_offer, choose_withdrawal

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'scenarios' / 'test_village'))
from play_physical_supply import WORLD, PLAYER
from play_village_browser import BrowserPlaySession
from play_village_local import create_session
from play_village_river_genesis import FISHER, NPC_RECIPE
from play_village_regional_trader_genesis import TRADER, SQUARE, RIVER, CUSTOMER, ROAD, ROAD_SECONDS, TRADER_COPPER


def rows(store):
    return tuple(store.db.execute(
        'SELECT seq, command_id, payload, hash FROM events WHERE world_id=? ORDER BY seq', (WORLD,)))


def test_regional_trader_buys_carries_and_resells_to_independent_customer(tmp_path):
    path = tmp_path / 'regional-trader.sqlite'
    with SQLiteEventStore(path) as store:
        clock = TimeEngine(store)
        gateway = create_session(store, clock, player_needs_enabled=True, career_regional_trader=True)
        ui = BrowserPlaySession(gateway)
        try:
            def read():
                s = store.load(WORLD)
                assert sum(v.get('coin_copper', 0) for v in s.resources.values()) == TRADER_COPPER == 43
                return s

            def command(line):
                ui.command(line)
                assert 'رُفض الأمر' not in ui.notice, (line, ui.notice)
                return read()

            opening = store.verify(WORLD)
            assert len(opening.npcs) == 21 and len(opening.locations) == 19
            assert opening.resources[RIVER]['food'] == opening.resources[TRADER]['food'] == 0
            assert opening.resources[TRADER]['coin_copper'] == 2
            assert opening.resources[CUSTOMER]['coin_copper'] == 3
            assert opening.npc_routines[CUSTOMER]['home_id'] == SQUARE
            assert opening.npc_routines[CUSTOMER]['workplace_id'] is None
            assert opening.npc_routines[CUSTOMER]['work_start'] == opening.npc_routines[CUSTOMER]['work_end'] == 0
            assert choose_walk(opening, route=REGIONAL_ROUTE) is None
            assert choose_purchase(opening, route=REGIONAL_ROUTE) is None
            assert choose_offer(opening, route=REGIONAL_ROUTE) is None
            assert 'ساحة الميزان' in ui.page().decode('utf-8')
            assert 'طريق القصب' not in ui.page().decode('utf-8')
            # Player observes the square without subsidising or commanding trade.
            command('اذهب home-trade-square')
            early = command('انتظر 60')
            assert early.entities[PLAYER]['location_id'] == SQUARE
            assert 'طريق القصب' in ui.page().decode('utf-8')
            assert not any(t['buyer_id'] == TRADER for t in early.market_trades.values())
            outbound, = [t for t in early.travels.values()
                         if t['npc_id'] == TRADER and t['status'] == 'traveling']
            assert outbound['route_id'] == ROAD
            assert choose_purchase(early, route=REGIONAL_ROUTE) is None
            assert choose_offer(early, route=REGIONAL_ROUTE) is None
            assert choose_walk(early, route=REGIONAL_ROUTE) is None

            def sales(s):
                return [t for t in s.market_trades.values()
                        if t['seller_id'] == TRADER and t['site_id'] == SQUARE]

            state = early
            while state.time < 9000 and not sales(state):
                state = command('انتظر ' + str(min(180, 9000 - state.time)))
                store.snapshot(WORLD)
            purchases = [dict(t) for t in state.market_trades.values() if t['buyer_id'] == TRADER]
            trips = [dict(t) for t in state.travels.values() if t['npc_id'] == TRADER]
            trace = json.dumps({'time': state.time, 'purchases': purchases, 'trips': trips,
                                'sales': [dict(t) for t in sales(state)],
                                'trader': dict(state.resources[TRADER]),
                                'customer': dict(state.resources[CUSTOMER]),
                                'river': dict(state.resources[RIVER]),
                                'npc': dict(state.npcs[TRADER])}, default=str)
            assert len(sales(state)) == 1, trace
            sale, = sales(state)
            assert (sale['buyer_id'], sale['stock_owner_id'], sale['resource'],
                    sale['quantity'], sale['total_paid']) == (CUSTOMER, TRADER, 'food', 1, 3), trace
            purchase = next(t for t in purchases if t['executed_at'] < sale['executed_at'])
            assert (purchase['seller_id'], purchase['site_id'], purchase['stock_owner_id'],
                    purchase['resource'], purchase['quantity'], purchase['total_paid']) == (
                        FISHER, RIVER, RIVER, 'food', 1, 2), trace
            assert purchase['pay_source_before'] - purchase['pay_source_after'] == 2
            assert sale['pay_target_after'] - sale['pay_target_before'] == 3
            assert sale['pay_target_after'] - purchase['pay_source_before'] == 1
            catch, = [j for j in state.production_jobs.values()
                       if j['npc_id'] == FISHER and j['recipe_id'] == NPC_RECIPE
                       and j['status'] == 'completed']
            assert catch['output_after'] - catch['output_before'] == 2
            assert catch['finished_at'] <= purchase['executed_at']
            out = next(t for t in trips if t['origin'] == SQUARE and t['destination'] == RIVER
                       and t['status'] == 'arrived')
            back = next(t for t in trips if t['origin'] == RIVER and t['destination'] == SQUARE
                        and t['status'] == 'arrived')
            assert out['route_id'] == back['route_id'] == ROAD
            assert out['arrived_at'] <= purchase['executed_at'] <= back['arrived_at'] <= sale['executed_at']
            quote = state.market_offers[sale['offer_id']]
            assert back['arrived_at'] <= quote['posted_at'] <= sale['executed_at']
            assert state.resources[CUSTOMER]['coin_copper'] == 0
            assert state.resources[PLAYER]['coin_copper'] == opening.resources[PLAYER]['coin_copper']
            assert not any(t['buyer_id'] == PLAYER for t in state.market_trades.values())
            assert not any(j['npc_id'] == PLAYER for j in state.production_jobs.values())
            assert any(m['npc_id'] == CUSTOMER for m in state.consumptions.values())
            saved = rows(store)
            assert store.verify(WORLD).to_dict() == state.to_dict()
            store.snapshot(WORLD)
            assert store.db.execute('PRAGMA integrity_check').fetchone() == ('ok',)
        finally:
            clock.close_session(WORLD)
    with SQLiteEventStore(path) as reopened:
        assert reopened.verify(WORLD).to_dict() == state.to_dict()
        assert rows(reopened) == saved


def test_regional_profile_does_not_read_remote_stock_or_quote_in_transit(tmp_path):
    with SQLiteEventStore(tmp_path / 'trader-knowledge.sqlite') as store:
        clock = TimeEngine(store)
        create_session(store, clock, career_regional_trader=True)
        try:
            s = store.verify(WORLD)
            raw = s.to_dict()
            raw['navigation'][TRADER] = {'known_routes': [ROAD], 'visited': [SQUARE], 'target': None}
            view = WorldState.from_dict(raw)
            walk = choose_walk(view, route=REGIONAL_ROUTE)
            assert walk and walk.route_id == ROAD and walk.destination == RIVER
            raw['resources'][RIVER]['food'] = 100
            raw['resources'][RIVER]['coin_copper'] = 100
            assert choose_walk(WorldState.from_dict(raw), route=REGIONAL_ROUTE) == walk
            assert choose_purchase(WorldState.from_dict(raw), route=REGIONAL_ROUTE) is None
        finally:
            clock.close_session(WORLD)
