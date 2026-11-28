"""01W: a second autonomous rope job requires sourced flax and prior sales."""
import json
from pathlib import Path
import sys

from carlos_sim import SQLiteEventStore, TimeEngine
from carlos_sim.economic_autonomy import choose_local_production
from carlos_sim.multi_professional_trade import choose_local_material_purchase

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'scenarios' / 'test_village'))
from play_physical_supply import WORLD, PLAYER
from play_village_local import create_session
from play_village_browser import BrowserPlaySession
from play_village_earned_trade_genesis import WORKSHOP, ROPE_RECIPE, WORK_SECONDS
from play_village_regional_trader_genesis import SECOND_CUSTOMER, TRADER, CUSTOMER
from play_village_net_genesis import NET_MAKER, NET_RECIPE, NET_SHOP
from play_village_cove_genesis import COVE, FISHER, FISH_RECIPE, INSTALL_RECIPE
from play_village_cove_payroll_genesis import BUYERS
from play_village_flax_genesis import FARM, GROWER, WORKER, ROAD, HARVEST_RECIPE, FLAX_COPPER


def rows(store):
    return tuple(store.db.execute(
        'SELECT seq, command_id, payload, hash FROM events WHERE world_id=? ORDER BY seq', (WORLD,)))


def test_flax_harvest_sale_and_second_rope_wage_from_actual_rope_receipt(tmp_path):
    database = tmp_path / 'flax.sqlite'
    with SQLiteEventStore(database) as store:
        clock = TimeEngine(store)
        gateway = create_session(store, clock, player_needs_enabled=True, career_flax=True)
        ui = BrowserPlaySession(gateway)
        try:
            def command(line):
                ui.command(line)
                assert 'رُفض الأمر' not in ui.notice, (line, ui.notice)
                s = store.load(WORLD)
                assert sum(v.get('coin_copper', 0) for v in s.resources.values()) == FLAX_COPPER == 62
                return s

            def completed(s, recipe):
                return [j for j in s.production_jobs.values()
                        if j['recipe_id'] == recipe and j['status'] == 'completed']

            opening = store.verify(WORLD)
            assert len(opening.npcs) == 28 and len(opening.locations) == 23
            assert opening.resources[FARM]['standing_flax'] == 1
            assert opening.resources[FARM]['flax'] == opening.resources[WORKER]['flax'] == 0
            assert opening.resources[WORKSHOP]['flax'] == 1
            assert opening.resources[WORKSHOP]['rope'] == 0
            assert opening.resources[WORKSHOP]['coin_copper'] == 3
            assert opening.resources[FARM]['coin_copper'] == opening.resources[WORKER]['coin_copper'] == 1
            assert choose_local_material_purchase(opening, WORKER) is None
            assert choose_local_production(opening, WORKER) is None
            assert 'مزرعة الكتان' not in ui.page().decode('utf-8')
            state = command('انتظر 1')
            assert state.resources[FARM]['standing_flax'] == 0
            assert state.resources[FARM]['flax'] == 0
            assert state.resources[GROWER]['coin_copper'] == 0
            assert not any(t['buyer_id'] == WORKER for t in state.market_trades.values())
            while state.time < 9000:
                if (len(completed(state, ROPE_RECIPE)) == 2
                        and len(completed(state, FISH_RECIPE)) == 2
                        and len([t for t in state.market_trades.values()
                                 if t['seller_id'] == TRADER]) == 2):
                    break
                state = command('انتظر ' + str(min(120, 9000-state.time)))
                store.snapshot(WORLD)
            relevant = (GROWER, WORKER, SECOND_CUSTOMER, NET_MAKER, FISHER, TRADER)
            trace = json.dumps({'time': state.time,
                'balances': {who: dict(state.resources[who]) for who in
                             (*relevant, FARM, WORKSHOP, NET_SHOP, COVE)},
                'jobs': [dict(j) for j in state.production_jobs.values() if j['npc_id'] in relevant],
                'trades': [dict(t) for t in state.market_trades.values() if t['buyer_id'] in relevant
                           or t['seller_id'] in relevant],
                'worker_trips': [dict(t) for t in state.travels.values() if t['npc_id'] == WORKER],
            }, default=str)
            harvests = completed(state, HARVEST_RECIPE)
            ropes = sorted(completed(state, ROPE_RECIPE), key=lambda j: j['started_at'])
            nets = completed(state, NET_RECIPE)
            installs = completed(state, INSTALL_RECIPE)
            catches = completed(state, FISH_RECIPE)
            assert len(harvests) == len(nets) == len(installs) == 1, trace
            assert len(ropes) == len(catches) == 2, trace
            harvest, = harvests
            first_rope, second_rope = ropes
            assert harvest['npc_id'] == GROWER
            assert harvest['output_after']-harvest['output_before'] == 1
            assert harvest['work_wage']['amount'] == 1
            assert first_rope['npc_id'] == SECOND_CUSTOMER and second_rope['npc_id'] == WORKER
            assert all(j['work_wage']['amount'] == 3 for j in ropes)
            assert second_rope['output_after']-second_rope['output_before'] == 1
            assert second_rope['finished_at']-second_rope['started_at'] == WORK_SECONDS
            rope_sale, = [t for t in state.market_trades.values() if t['resource'] == 'rope']
            flax_sale, = [t for t in state.market_trades.values() if t['resource'] == 'flax']
            assert (rope_sale['buyer_id'], rope_sale['stock_owner_id'], rope_sale['total_paid']) == (
                NET_MAKER, WORKSHOP, 3)
            assert (flax_sale['buyer_id'], flax_sale['seller_id'], flax_sale['site_id'],
                    flax_sale['stock_owner_id'], flax_sale['quantity'], flax_sale['total_paid']) == (
                WORKER, GROWER, FARM, FARM, 1, 1)
            assert first_rope['work_wage']['paid_at'] <= rope_sale['executed_at'] <= second_rope['started_at']
            assert rope_sale['pay_target_before'] == 0 and rope_sale['pay_target_after'] == 3
            assert harvest['finished_at'] <= flax_sale['executed_at']
            assert flax_sale['pay_source_before'] == 1 and flax_sale['pay_source_after'] == 0
            assert flax_sale['pay_target_before'] == 0 and flax_sale['pay_target_after'] == 1
            trips = [t for t in state.travels.values() if t['npc_id'] == WORKER
                     and t['origin'] == FARM and t['destination'] == WORKSHOP
                     and t['status'] == 'arrived']
            assert trips, trace
            carried = next(t for t in trips if t['arrived_at'] >= flax_sale['executed_at'])
            assert carried['route_id'] == ROAD
            assert flax_sale['executed_at'] <= carried['arrived_at'] <= second_rope['started_at']
            assert state.resources[FARM]['standing_flax'] == state.resources[FARM]['flax'] == 0
            assert state.resources[FARM]['coin_copper'] == 1
            assert state.resources[GROWER]['coin_copper'] == 1
            assert state.resources[WORKSHOP]['flax'] == state.resources[WORKER]['flax'] == 0
            assert state.resources[WORKSHOP]['rope'] == 1
            assert state.resources[WORKSHOP]['coin_copper'] == 0
            assert state.resources[WORKER]['coin_copper'] == 3
            assert state.resources[COVE]['fish_stock'] == 0
            assert state.resources[COVE]['food'] == 2 and state.resources[COVE]['coin_copper'] == 3
            assert len([t for t in state.market_trades.values() if t['seller_id'] == TRADER]) == 2
            assert all(any(m['npc_id'] == who for m in state.consumptions.values())
                       for who in (*BUYERS, CUSTOMER, SECOND_CUSTOMER))
            assert state.resources[PLAYER]['coin_copper'] == opening.resources[PLAYER]['coin_copper']
            assert not any(t['buyer_id'] == PLAYER for t in state.market_trades.values())
            assert not any(j['npc_id'] == PLAYER for j in state.production_jobs.values())
            saved = rows(store)
            events = [json.loads(row[2]) for row in saved]
            deposit, = [e for e in events if e['event_type'] == 'WorkshopMaterialDeposited'
                        and e['actor_id'] == WORKER]
            assert deposit['data'] == {'site_id': WORKSHOP, 'resource': 'flax', 'quantity': 1}
            assert carried['arrived_at'] <= deposit['time'] <= second_rope['started_at']
            assert store.verify(WORLD).to_dict() == state.to_dict()
            store.snapshot(WORLD)
            assert store.db.execute('PRAGMA integrity_check').fetchone() == ('ok',)
            print('FLAX_TO_SECOND_ROPE ' + json.dumps({
                'flax_harvested_at': harvest['finished_at'],
                'flax_sale_at': flax_sale['executed_at'],
                'rope_sale_receipt': 3,
                'second_wage_paid_at': second_rope['work_wage']['paid_at'],
                'remaining_rope': 1, 'total_copper': FLAX_COPPER,
            }), flush=True)
        finally:
            clock.close_session(WORLD)
    with SQLiteEventStore(database) as reopened:
        assert reopened.verify(WORLD).to_dict() == state.to_dict()
        assert rows(reopened) == saved
