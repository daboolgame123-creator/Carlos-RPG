"""01L: real cross-settlement plank trade, autonomous manufacture and food market."""
import json
from pathlib import Path
import sys

from carlos_sim import SQLiteEventStore, TimeEngine

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'scenarios' / 'test_village'))
from play_physical_supply import WORLD, PLAYER
from play_village_browser import BrowserPlaySession
from play_village_local import create_session
from play_village_farm_carpentry_genesis import CARPENTRY, CARPENTRY_RECIPE
from play_village_region_genesis import (
    RIDGE_WORKSHOP, RIDGE_MARKET, RIDGE_HOME, RIDGE_ROAD, RIDGE_ROAD_SECONDS,
    KEEPER, CARPENTER, MERCHANT, RESIDENT, CRATE_RECIPE, REGION_COPPER,
)


def _rows(store):
    return tuple(store.db.execute(
        'SELECT seq, command_id, payload, hash FROM events WHERE world_id=? ORDER BY seq',
        (WORLD,)))


def test_cross_settlement_trade(tmp_path):
    path = tmp_path / 'region.sqlite'
    with SQLiteEventStore(path) as store:
        clock = TimeEngine(store)
        gateway = create_session(store, clock, player_needs_enabled=True, career_region=True)
        ui = BrowserPlaySession(gateway)
        try:
            def read():
                state = store.load(WORLD)
                assert sum(s.get('coin_copper', 0) for s in state.resources.values()) == REGION_COPPER == 29
                return state

            def command(line):
                ui.command(line)
                assert 'رُفض الأمر' not in ui.notice, (line, ui.notice)
                return read()

            def travel(route, seconds):
                command('اذهب ' + route)
                return command('انتظر ' + str(seconds))

            opening = store.verify(WORLD)
            assert len(opening.locations) == 14 and len(opening.npcs) == 15
            assert PLAYER not in opening.npcs
            assert opening.resources[CARPENTRY]['plank'] == 0
            assert opening.resources[RIDGE_WORKSHOP]['crate'] == 0
            assert opening.resources[RIDGE_WORKSHOP]['plank'] == 0
            assert not any(o['site_id'] == RIDGE_MARKET for o in gateway.offers().details['offers'])
            home_page = ui.page().decode('utf-8')
            assert RIDGE_ROAD not in home_page and RIDGE_MARKET not in home_page
            assert "قرية السهل" in home_page and "قرية التل" not in home_page
            assert "طريق القوافل" not in home_page and "درب السوق" in home_page

            travel('home-carpentry', 120)
            visible = ui.page().decode('utf-8')
            assert RIDGE_ROAD in visible and "طريق القوافل" in visible
            assert "قرية السهل" in visible
            command('اعمل ' + CARPENTRY_RECIPE)
            produced = command('انتظر 120')
            jobs = [j for j in produced.production_jobs.values() if j['npc_id'] == PLAYER]
            job, = jobs
            assert job['status'] == 'completed' and job['work_wage']['amount'] == 2
            assert job['output_after'] - job['output_before'] == 2
            assert produced.resources[PLAYER]['coin_copper'] == 2

            command('اذهب ' + RIDGE_ROAD)
            during = command('انتظر ' + str(RIDGE_ROAD_SECONDS - 1))
            assert gateway.inspect().status == 'traveling'
            transit_page = ui.page().decode('utf-8')
            assert "طريق القوافل" in transit_page and 'data-route-id=' not in transit_page
            assert during.entities[PLAYER]['location_id'] == CARPENTRY
            arrived = command('انتظر 1')
            assert arrived.entities[PLAYER]['location_id'] == RIDGE_WORKSHOP
            ridge_page = ui.page().decode('utf-8')
            assert 'ورشة الصناديق' in ridge_page and "درب الحجارة" in ridge_page
            assert 'القرية: <strong>قرية التل</strong>' in ridge_page
            market = travel('ridge-workshop-market', 30)
            assert market.entities[PLAYER]['location_id'] == RIDGE_MARKET
            assert 'سوق السراج' in ui.page().decode('utf-8')
            quotes = [o for o in gateway.offers().details['offers']
                      if o['seller_id'] == MERCHANT and o['resource'] == 'food']
            assert len(quotes) == 1, gateway.offers().details
            q, = quotes
            assert q['unit_price'] == 2 and q['available'] >= 1
            bought = command('اشتر ' + q['offer_id'] + ' 1 2')
            assert bought.resources[PLAYER]['food'] == 1
            assert bought.resources[PLAYER]['coin_copper'] == 0
            arrived_home = travel('ridge-market-homes', 60)
            assert arrived_home.entities[PLAYER]['location_id'] == RIDGE_HOME

            def completed(s):
                return [j for j in s.production_jobs.values()
                        if j['recipe_id'] == CRATE_RECIPE and j['npc_id'] == CARPENTER
                        and j['status'] == 'completed' and 'work_wage' in j]

            state = arrived_home
            while state.time < 7200 and not completed(state):
                state = command('انتظر ' + str(min(180, 7200 - state.time)))
                store.snapshot(WORLD)
            trades = [dict(t) for t in state.market_trades.values() if t['buyer_id'] == CARPENTER]
            trips = [dict(t) for t in state.travels.values() if t['npc_id'] == CARPENTER]
            trace = json.dumps({'time': state.time, 'trades': trades, 'trips': trips,
                                'shop': dict(state.resources[RIDGE_WORKSHOP]),
                                'worker': dict(state.resources[CARPENTER]),
                                'source': dict(state.resources[CARPENTRY])}, default=str)
            assert len(completed(state)) == 1, trace
            crate_job, = completed(state)
            assert crate_job['work_wage']['amount'] == 1
            assert crate_job['output_after'] - crate_job['output_before'] == 1
            assert state.resources[RIDGE_WORKSHOP]['crate'] == 1
            assert state.resources[RIDGE_WORKSHOP]['plank'] == 0
            assert state.resources[CARPENTER]['plank'] == 0
            assert len(trades) == 1, trace
            trade, = trades
            assert (trade['seller_id'], trade['stock_owner_id'], trade['resource'],
                    trade['quantity'], trade['total_paid']) == (KEEPER, CARPENTRY, 'plank', 1, 2)
            assert trade['executed_at'] >= job['finished_at']
            assert state.resources[CARPENTRY]['plank'] == 1
            assert state.resources[CARPENTRY]['coin_copper'] == 2
            assert state.resources[RIDGE_WORKSHOP]['coin_copper'] == 0
            assert state.resources[CARPENTER]['coin_copper'] == 1
            assert any(t['route_id'] == RIDGE_ROAD and t['destination'] == CARPENTRY
                       and t['status'] == 'arrived' for t in trips)
            assert any(t['route_id'] == RIDGE_ROAD and t['destination'] == RIDGE_WORKSHOP
                       and t['status'] == 'arrived' for t in trips)
            assert any(t['buyer_id'] == RESIDENT and t['stock_owner_id'] == RIDGE_MARKET
                       and t['resource'] == 'food' for t in state.market_trades.values())
            assert any(m['npc_id'] == RESIDENT for m in state.consumptions.values())
            assert state.resources[RIDGE_MARKET]['coin_copper'] == 4
            assert state.resources[RIDGE_MARKET]['food'] == 0
            saved = _rows(store)
            events = [json.loads(row[2]) for row in saved]
            deposits = [e for e in events if e['event_type'] == 'WorkshopMaterialDeposited'
                        and e['actor_id'] == CARPENTER]
            assert len(deposits) == 1
            assert deposits[0]['data'] == {'site_id': RIDGE_WORKSHOP, 'resource': 'plank', 'quantity': 1}
            assert trade['executed_at'] < deposits[0]['time'] <= crate_job['started_at']
            assert any(e['event_type'] == 'ProductionStarted' and e['actor_id'] == CARPENTER
                       and e['cause'].startswith('autonomous production:') for e in events)
            assert store.verify(WORLD).to_dict() == state.to_dict()
            store.snapshot(WORLD)
            assert store.db.execute('PRAGMA integrity_check').fetchone() == ('ok',)
        finally:
            clock.close_session(WORLD)
    with SQLiteEventStore(path) as reopened:
        assert reopened.verify(WORLD).to_dict() == state.to_dict()
        assert _rows(reopened) == saved
