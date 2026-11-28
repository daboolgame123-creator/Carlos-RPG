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
from play_village_regional_trader_genesis import TRADER, SQUARE, RIVER, CUSTOMER, SECOND_CUSTOMER, ROAD, ROAD_SECONDS, TRADER_COPPER
from play_village_earned_trade_genesis import WORKSHOP, WORK_ROAD, ROPE_RECIPE, WORK_SECONDS
from play_village_net_genesis import NET_SHOP, NET_ROAD, NET_MAKER, NET_RECIPE, NET_COPPER


def rows(store):
    return tuple(store.db.execute(
        'SELECT seq, command_id, payload, hash FROM events WHERE world_id=? ORDER BY seq', (WORLD,)))


@pytest.mark.parametrize('profile', ['reinvest', 'earned', 'net'], ids=['01R-B-reinvestment', '01S-earned-customer', '01T-net-workshop'])
def test_regional_trader_reinvests_after_two_independent_customer_sales(tmp_path, profile):
    earned = profile != 'reinvest'
    with_net = profile == 'net'
    path = tmp_path / 'regional-trader.sqlite'
    with SQLiteEventStore(path) as store:
        clock = TimeEngine(store)
        gateway = create_session(store, clock, player_needs_enabled=True,
                                 career_regional_trader=not earned, career_earned_trade=profile == 'earned',
                                 career_net=with_net)
        total_copper = NET_COPPER if with_net else TRADER_COPPER
        ui = BrowserPlaySession(gateway)
        try:
            def read():
                s = store.load(WORLD)
                assert sum(v.get('coin_copper', 0) for v in s.resources.values()) == total_copper
                return s

            def command(line):
                ui.command(line)
                assert 'رُفض الأمر' not in ui.notice, (line, ui.notice)
                return read()

            opening = store.verify(WORLD)
            assert len(opening.npcs) == (23 if with_net else 22)
            assert len(opening.locations) == (21 if with_net else 20 if earned else 19)
            if with_net:
                assert opening.resources[NET_SHOP]['rope'] == opening.resources[NET_SHOP]['net_kit'] == 0
                assert opening.resources[NET_MAKER]['rope'] == 0
                assert opening.resources[NET_MAKER]['coin_copper'] == 3
                assert opening.market_stalls[WORKSHOP]['keeper_id'] == SECOND_CUSTOMER
            assert opening.resources[RIVER]['food'] == opening.resources[TRADER]['food'] == 0
            assert opening.resources[TRADER]['coin_copper'] == 2
            assert opening.resources[CUSTOMER]['coin_copper'] == 3
            assert opening.resources[SECOND_CUSTOMER]['coin_copper'] == (0 if earned else 3)
            assert opening.npc_routines[SECOND_CUSTOMER]['workplace_id'] == (WORKSHOP if earned else None)
            if earned:
                assert opening.entities[SECOND_CUSTOMER]['location_id'] == WORKSHOP
                assert opening.resources[WORKSHOP]['coin_copper'] == 3
                assert opening.resources[WORKSHOP]['flax'] == 1
                assert opening.resources[WORKSHOP]['rope'] == 0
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
            if earned:
                job, = [j for j in early.production_jobs.values() if j['npc_id'] == SECOND_CUSTOMER]
                assert job['recipe_id'] == ROPE_RECIPE and job['status'] == 'running'
                assert 'work_wage' not in job
                assert early.resources[SECOND_CUSTOMER]['coin_copper'] == 0
                assert early.resources[WORKSHOP]['rope'] == 0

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
            # No new money for Louay: the first sale's actual receipt funds
            # the next purchase. The second customer has only declared genesis
            # funds, and every physical leg must be recorded again.
            assert state.resources[SECOND_CUSTOMER]['coin_copper'] == 3
            if earned:
                wage_job, = [j for j in state.production_jobs.values()
                             if j['npc_id'] == SECOND_CUSTOMER]
                assert wage_job['recipe_id'] == ROPE_RECIPE and wage_job['status'] == 'completed'
                assert wage_job['finished_at'] - wage_job['started_at'] == WORK_SECONDS
                assert wage_job['output_after'] - wage_job['output_before'] == 1
                assert wage_job['work_wage']['worker_id'] == SECOND_CUSTOMER
                assert wage_job['work_wage']['amount'] == 3
                assert state.resources[WORKSHOP]['rope'] == (0 if with_net else 1)
                assert state.resources[WORKSHOP]['flax'] == 0
                assert state.resources[WORKSHOP]['coin_copper'] == (3 if with_net else 0)
                homeward, = [t for t in state.travels.values()
                            if t['npc_id'] == SECOND_CUSTOMER and t['origin'] == WORKSHOP
                            and t['destination'] == SQUARE and t['status'] == 'arrived']
                assert homeward['route_id'] == WORK_ROAD
                assert wage_job['work_wage']['paid_at'] <= homeward['arrived_at'] <= sale['executed_at']
            assert state.resources[TRADER]['coin_copper'] == 3
            assert state.resources[TRADER]['food'] == 0
            first_sale_at = sale['executed_at']
            first_wallet = sale['pay_target_after']
            while state.time < 9000 and len(sales(state)) < 2:
                state = command('انتظر ' + str(min(180, 9000 - state.time)))
                store.snapshot(WORLD)
            all_sales = sorted(sales(state), key=lambda t: t['executed_at'])
            all_purchases = sorted((t for t in state.market_trades.values()
                                    if t['buyer_id'] == TRADER),
                                   key=lambda t: t['executed_at'])
            trips = [dict(t) for t in state.travels.values() if t['npc_id'] == TRADER]
            second_trace = json.dumps({
                'time': state.time, 'sales': [dict(t) for t in all_sales],
                'purchases': [dict(t) for t in all_purchases],
                'trips': trips, 'trader': dict(state.resources[TRADER]),
                'second_customer': dict(state.resources[SECOND_CUSTOMER]),
                'river': dict(state.resources[RIVER]),
                'trader_needs': dict(state.npcs[TRADER]['needs']),
                'second_needs': dict(state.npcs[SECOND_CUSTOMER]['needs']),
            }, default=str)
            assert len(all_sales) == len(all_purchases) == 2, second_trace
            first_sale, second_sale = all_sales
            first_buy, second_buy = all_purchases
            assert first_sale == sale and first_buy == purchase
            assert (second_sale['buyer_id'], second_sale['stock_owner_id'],
                    second_sale['resource'], second_sale['quantity'],
                    second_sale['total_paid']) == (SECOND_CUSTOMER, TRADER, 'food', 1, 3)
            assert (second_buy['seller_id'], second_buy['stock_owner_id'],
                    second_buy['site_id'], second_buy['resource'],
                    second_buy['quantity'], second_buy['total_paid']) == (
                        FISHER, RIVER, RIVER, 'food', 1, 2)
            assert first_sale_at < second_buy['executed_at'] < second_sale['executed_at']
            assert second_buy['pay_source_before'] == first_wallet == 3
            assert second_buy['pay_source_after'] == second_sale['pay_target_before'] == 1
            assert second_sale['pay_target_after'] == 4
            assert state.resources[TRADER]['coin_copper'] == 4
            assert state.resources[TRADER]['food'] == 0
            second_out, = [t for t in trips if t['origin'] == SQUARE
                           and t['destination'] == RIVER and t['status'] == 'arrived'
                           and t['arrived_at'] > first_sale_at]
            second_back, = [t for t in trips if t['origin'] == RIVER
                            and t['destination'] == SQUARE and t['status'] == 'arrived'
                            and t['arrived_at'] > second_buy['executed_at']]
            assert second_out['route_id'] == second_back['route_id'] == ROAD
            assert second_out['arrived_at'] <= second_buy['executed_at']
            assert second_back['arrived_at'] <= second_sale['executed_at']
            second_quote = state.market_offers[second_sale['offer_id']]
            assert second_back['arrived_at'] <= second_quote['posted_at'] <= second_sale['executed_at']
            assert state.resources[SECOND_CUSTOMER]['coin_copper'] == 0
            if earned:
                assert second_sale['pay_source_before'] == wage_job['work_wage']['amount'] == 3
                assert wage_job['work_wage']['paid_at'] < second_sale['executed_at']
                assert homeward['arrived_at'] <= second_sale['executed_at']
                assert state.resources[WORKSHOP]['rope'] == (0 if with_net else 1)
            assert state.resources[CUSTOMER]['coin_copper'] == 0
            assert any(m['npc_id'] == SECOND_CUSTOMER for m in state.consumptions.values())
            assert state.resources[PLAYER]['coin_copper'] == opening.resources[PLAYER]['coin_copper']
            assert not any(t['buyer_id'] == PLAYER for t in state.market_trades.values())
            assert not any(j['npc_id'] == PLAYER for j in state.production_jobs.values())
            # Inspect the immutable receipt history rather than claiming
            # sustainable trade from the ending wallet alone.
            print('REGIONAL_TRADE_REINVESTMENT ' + json.dumps({
                'first_sale_at': first_sale_at,
                'second_sale_at': second_sale['executed_at'],
                'wallet_open': 2, 'wallet_after_first_sale': first_wallet,
                'wallet_after_second_sale': second_sale['pay_target_after'],
                'total_copper': total_copper,
            }, sort_keys=True), flush=True)
            if with_net:
                rope_trades = [t for t in state.market_trades.values() if t['resource'] == 'rope']
                rope_sale, = rope_trades
                assert (rope_sale['buyer_id'], rope_sale['seller_id'],
                        rope_sale['stock_owner_id'], rope_sale['site_id'],
                        rope_sale['quantity'], rope_sale['total_paid']) == (
                            NET_MAKER, SECOND_CUSTOMER, WORKSHOP, WORKSHOP, 1, 3)
                assert rope_sale['pay_target_before'] == 0 and rope_sale['pay_target_after'] == 3
                assert wage_job['finished_at'] <= rope_sale['executed_at']
                assert state.resources[WORKSHOP]['coin_copper'] == wage_job['work_wage']['amount'] == 3
                assert state.resources[WORKSHOP]['rope'] == state.resources[WORKSHOP]['flax'] == 0
                net_job, = [j for j in state.production_jobs.values() if j['npc_id'] == NET_MAKER]
                assert net_job['recipe_id'] == NET_RECIPE and net_job['status'] == 'completed'
                assert net_job['output_after'] - net_job['output_before'] == 1
                assert net_job['work_wage']['amount'] == 1
                assert state.resources[NET_SHOP]['net_kit'] == 1
                assert state.resources[NET_SHOP]['rope'] == state.resources[NET_MAKER]['rope'] == 0
                assert state.resources[NET_SHOP]['coin_copper'] == 0
                assert state.resources[NET_MAKER]['coin_copper'] == 1
                legs = [t for t in state.travels.values() if t['npc_id'] == NET_MAKER
                        and t['route_id'] == NET_ROAD and t['status'] == 'arrived']
                there, = [t for t in legs if t['destination'] == WORKSHOP]
                back, = [t for t in legs if t['destination'] == NET_SHOP]
                assert there['arrived_at'] <= rope_sale['executed_at'] <= back['arrived_at']
                assert back['arrived_at'] <= net_job['started_at']
                events = [json.loads(row[2]) for row in rows(store)]
                deposit, = [e for e in events if e['event_type'] == 'WorkshopMaterialDeposited'
                            and e['actor_id'] == NET_MAKER]
                assert deposit['data'] == {'site_id': NET_SHOP, 'resource': 'rope', 'quantity': 1}
                assert back['arrived_at'] <= deposit['time'] <= net_job['started_at']
                assert any(e['event_type'] == 'ProductionStarted' and e['actor_id'] == NET_MAKER
                           and e['cause'].startswith('autonomous production:') for e in events)
                print('ROPE_SALE_WAGE_REFILL ' + json.dumps({
                    'rope_produced_at': wage_job['finished_at'],
                    'rope_sold_at': rope_sale['executed_at'],
                    'workshop_till_after_sale': rope_sale['pay_target_after'],
                    'net_finished_at': net_job['finished_at'],
                    'total_copper': total_copper,
                }, sort_keys=True), flush=True)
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
