"""01U: completely autonomous rope -> net -> physical installation -> catch."""
import json
from pathlib import Path
import sys

import pytest

from carlos_sim import SQLiteEventStore, TimeEngine
from carlos_sim.economic_autonomy import choose_local_production
from carlos_sim.multi_professional_trade import choose_local_material_purchase, choose_material_known_road

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'scenarios' / 'test_village'))
from play_physical_supply import WORLD, PLAYER
from play_village_local import create_session
from play_village_browser import BrowserPlaySession
from play_village_earned_trade_genesis import WORKSHOP, ROPE_RECIPE
from play_village_net_genesis import NET_SHOP, NET_MAKER, NET_RECIPE
from play_village_regional_trader_genesis import TRADER, CUSTOMER, SECOND_CUSTOMER
from play_village_cove_genesis import COVE, FISHER, ROAD, ROAD_SECONDS, INSTALL_RECIPE, FISH_RECIPE, COVE_COPPER
from play_village_cove_payroll_genesis import BUYERS, PAYROLL_COPPER


def rows(store):
    return tuple(store.db.execute(
        'SELECT seq, command_id, payload, hash FROM events WHERE world_id=? ORDER BY seq', (WORLD,)))


@pytest.mark.parametrize('repeat', [False, True], ids=['01U-catch', '01V-sale-funded-repeat'])
def test_independent_fisher_buys_manufactured_net_and_catches_food(tmp_path, repeat):
    database = tmp_path / 'cove.sqlite'
    with SQLiteEventStore(database) as store:
        clock = TimeEngine(store)
        gateway = create_session(store, clock, player_needs_enabled=True,
                                 career_cove=not repeat, career_cove_payroll=repeat)
        total_copper = PAYROLL_COPPER if repeat else COVE_COPPER
        ui = BrowserPlaySession(gateway)
        try:
            def command(line):
                ui.command(line)
                assert 'رُفض الأمر' not in ui.notice, (line, ui.notice)
                s = store.load(WORLD)
                assert sum(v.get('coin_copper', 0) for v in s.resources.values()) == total_copper
                return s

            def customer_sales(s):
                return [t for t in s.market_trades.values() if t['seller_id'] == TRADER]

            opening = store.verify(WORLD)
            assert len(opening.locations) == 22 and len(opening.npcs) == (26 if repeat else 24)
            assert opening.resources[COVE]['coin_copper'] == 2
            if repeat:
                assert all(opening.resources[who]['coin_copper'] == 2 and
                           opening.resources[who]['food'] == 0 for who in BUYERS)
            assert opening.resources[COVE]['net'] == opening.resources[COVE]['net_kit'] == 0
            assert opening.resources[COVE]['food'] == 0
            assert opening.resources[COVE]['fish_stock'] == (2 if repeat else 1)
            assert opening.resources[NET_SHOP]['net_kit'] == 0
            assert opening.resources[FISHER]['net_kit'] == 0
            assert opening.resources[FISHER]['coin_copper'] == 4
            assert choose_local_production(opening, FISHER) is None
            assert choose_local_material_purchase(opening, FISHER) is None
            assert choose_material_known_road(opening, FISHER) is None
            assert 'خور الندى' not in ui.page().decode('utf-8')
            early = command('انتظر 1')
            trip, = [t for t in early.travels.values() if t['npc_id'] == FISHER]
            assert trip['origin'] == COVE and trip['destination'] == NET_SHOP
            assert trip['route_id'] == ROAD and trip['status'] == 'traveling'
            assert trip['due'] == ROAD_SECONDS
            assert choose_local_material_purchase(early, FISHER) is None
            assert early.resources[COVE]['fish_stock'] == (2 if repeat else 1)
            state = early
            while state.time < 9000:
                done = [j for j in state.production_jobs.values()
                        if j['recipe_id'] == FISH_RECIPE and j['status'] == 'completed']
                if len(done) >= (2 if repeat else 1) and len(customer_sales(state)) >= 2:
                    break
                state = command('انتظر ' + str(min(120, 9000-state.time)))
                store.snapshot(WORLD)
            trace = json.dumps({
                'time': state.time, 'fisher': dict(state.resources[FISHER]),
                'cove': dict(state.resources[COVE]), 'net_shop': dict(state.resources[NET_SHOP]),
                'cove_sales': [dict(t) for t in state.market_trades.values() if t['site_id'] == COVE],
                'jobs': [dict(j) for j in state.production_jobs.values()
                         if j['npc_id'] in (FISHER, NET_MAKER, SECOND_CUSTOMER)],
                'trades': [dict(t) for t in state.market_trades.values()
                           if t['buyer_id'] in (NET_MAKER, FISHER) or t['seller_id'] == TRADER],
                'fisher_trips': [dict(t) for t in state.travels.values() if t['npc_id'] == FISHER],
            }, default=str)
            rope_jobs = [j for j in state.production_jobs.values() if j['recipe_id'] == ROPE_RECIPE]
            net_jobs = [j for j in state.production_jobs.values() if j['recipe_id'] == NET_RECIPE]
            install_jobs = [j for j in state.production_jobs.values() if j['recipe_id'] == INSTALL_RECIPE]
            catch_jobs = [j for j in state.production_jobs.values() if j['recipe_id'] == FISH_RECIPE]
            assert len(rope_jobs) == len(net_jobs) == len(install_jobs) == 1, trace
            assert len(catch_jobs) == (2 if repeat else 1), trace
            rope, = rope_jobs
            net, = net_jobs
            install, = install_jobs
            catches = sorted(catch_jobs, key=lambda j: j['started_at'])
            catch = catches[0]
            assert all(j['status'] == 'completed' for j in (rope, net, install, catch)), trace
            assert rope['npc_id'] == SECOND_CUSTOMER and net['npc_id'] == NET_MAKER
            assert install['npc_id'] == catch['npc_id'] == FISHER
            assert [j['work_wage']['amount'] for j in (rope, net, install, catch)] == [3, 1, 1, 1]
            assert [j['output_after']-j['output_before'] for j in (rope, net, install, catch)] == [1, 1, 1, 2]
            rope_sale, = [t for t in state.market_trades.values() if t['resource'] == 'rope']
            net_sale, = [t for t in state.market_trades.values() if t['resource'] == 'net_kit']
            assert (rope_sale['buyer_id'], rope_sale['stock_owner_id'], rope_sale['total_paid']) == (NET_MAKER, WORKSHOP, 3)
            assert (net_sale['buyer_id'], net_sale['seller_id'], net_sale['stock_owner_id'],
                    net_sale['site_id'], net_sale['quantity'], net_sale['total_paid']) == (
                        FISHER, NET_MAKER, NET_SHOP, NET_SHOP, 1, 4)
            assert rope['finished_at'] <= rope_sale['executed_at'] <= net['started_at']
            assert net['finished_at'] <= net_sale['executed_at'] < install['started_at']
            assert install['finished_at'] <= catch['started_at']
            assert net_sale['pay_source_before'] == 4 and net_sale['pay_source_after'] == 0
            assert net_sale['pay_target_before'] == 0 and net_sale['pay_target_after'] == 4
            legs = [t for t in state.travels.values() if t['npc_id'] == FISHER and t['status'] == 'arrived']
            outbound, = [t for t in legs if t['destination'] == NET_SHOP]
            inbound, = [t for t in legs if t['destination'] == COVE]
            assert outbound['route_id'] == inbound['route_id'] == ROAD
            assert outbound['arrived_at'] <= net_sale['executed_at'] <= inbound['arrived_at'] <= install['started_at']
            assert state.resources[NET_SHOP]['net_kit'] == 0
            assert state.resources[NET_SHOP]['coin_copper'] == 4
            assert state.resources[WORKSHOP]['coin_copper'] == 3
            assert state.resources[COVE]['net'] == 1
            assert state.resources[COVE]['net_kit'] == state.resources[FISHER]['net_kit'] == 0
            assert state.resources[COVE]['fish_stock'] == 0
            assert state.resources[COVE]['food'] == 2
            assert state.resources[COVE]['coin_copper'] == (3 if repeat else 0)
            assert state.resources[FISHER]['coin_copper'] == (3 if repeat else 2)
            if repeat:
                second = catches[1]
                assert second['status'] == 'completed' and second['npc_id'] == FISHER
                assert second['work_wage']['worker_id'] == FISHER
                assert second['work_wage']['amount'] == 1
                assert second['output_after'] - second['output_before'] == 2
                cove_sales = sorted((t for t in state.market_trades.values()
                                     if t['site_id'] == COVE), key=lambda t: (t['executed_at'], t['pay_target_before']))
                assert len(cove_sales) == 2, trace
                assert {t['buyer_id'] for t in cove_sales} == set(BUYERS)
                assert all((t['seller_id'], t['stock_owner_id'], t['resource'], t['quantity'], t['total_paid']) ==
                           (FISHER, COVE, 'food', 1, 2) for t in cove_sales)
                first, last = cove_sales
                assert first['pay_target_before'] == 0 and first['pay_target_after'] == 2
                assert last['pay_target_before'] == 2 and last['pay_target_after'] == 4
                assert catch['work_wage']['paid_at'] <= first['executed_at'] <= last['executed_at'] <= second['started_at']
                assert second['started_at'] < second['work_wage']['paid_at']
                assert all(state.resources[who]['coin_copper'] == 0 for who in BUYERS)
                assert all(any(m['npc_id'] == who for m in state.consumptions.values()) for who in BUYERS)
                print('COVE_SALE_FUNDED_REPEAT ' + json.dumps({
                    'opening_till': 2, 'first_catch_till': 0,
                    'sales_receipts': [t['total_paid'] for t in cove_sales],
                    'second_wage': second['work_wage']['amount'],
                    'second_catch_finished_at': second['finished_at'],
                    'final_till': 3, 'remaining_food': 2, 'total_copper': total_copper,
                }), flush=True)
            assert len(customer_sales(state)) == 2, trace
            assert {t['buyer_id'] for t in customer_sales(state)} == {CUSTOMER, SECOND_CUSTOMER}
            assert all(any(m['npc_id'] == who for m in state.consumptions.values())
                       for who in (CUSTOMER, SECOND_CUSTOMER))
            assert state.entities[PLAYER]['location_id'] == 'home'
            assert state.resources[PLAYER]['coin_copper'] == opening.resources[PLAYER]['coin_copper']
            assert not any(t['buyer_id'] == PLAYER for t in state.market_trades.values())
            assert not any(j['npc_id'] == PLAYER for j in state.production_jobs.values())
            saved = rows(store)
            events = [json.loads(row[2]) for row in saved]
            deposit, = [e for e in events if e['event_type'] == 'WorkshopMaterialDeposited'
                        and e['actor_id'] == FISHER]
            assert deposit['data'] == {'site_id': COVE, 'resource': 'net_kit', 'quantity': 1}
            assert inbound['arrived_at'] <= deposit['time'] <= install['started_at']
            starts = [e for e in events if e['event_type'] == 'ProductionStarted'
                      and e['actor_id'] == FISHER]
            assert len(starts) == (3 if repeat else 2) and all(e['cause'].startswith('autonomous production:') for e in starts)
            assert store.verify(WORLD).to_dict() == state.to_dict()
            store.snapshot(WORLD)
            assert store.db.execute('PRAGMA integrity_check').fetchone() == ('ok',)
            print('REGIONAL_NET_TO_FISH ' + json.dumps({
                'net_sold_at': net_sale['executed_at'], 'installed_at': install['finished_at'],
                'caught_at': catch['finished_at'], 'fish_food': 2,
                'net_till_refilled': 4, 'rope_till_refilled': 3, 'total_copper': total_copper,
            }), flush=True)
        finally:
            clock.close_session(WORLD)
    with SQLiteEventStore(database) as reopened:
        assert reopened.verify(WORLD).to_dict() == state.to_dict()
        assert rows(reopened) == saved
