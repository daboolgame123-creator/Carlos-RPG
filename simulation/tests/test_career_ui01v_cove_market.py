"""01V: actual autonomous catch, local sale and finite employer revenue."""
import json
from pathlib import Path
import sys

import pytest

from carlos_sim import SQLiteEventStore, TimeEngine
from carlos_sim.economic_autonomy import choose_local_food_purchase

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'scenarios' / 'test_village'))
import play_village_local
from play_physical_supply import WORLD, PLAYER
from play_village_browser import BrowserPlaySession
from play_village_cove_genesis import COVE, FISHER, FISH_RECIPE, COVE_COPPER
from play_village_cove_market_genesis import (
    prepare_career_cove_market_genesis, COVE_BUYER, BUYER_COPPER,
)


def ledger(store):
    return tuple(store.db.execute(
        'SELECT seq, command_id, payload, hash FROM events WHERE world_id=? ORDER BY seq', (WORLD,)))


@pytest.mark.parametrize('buyer_copper', [BUYER_COPPER, 0])
def test_cove_catch_local_sale_and_cashless_control(tmp_path, monkeypatch, buyer_copper):
    if buyer_copper == 0:
        monkeypatch.setattr(play_village_local, 'prepare_career_cove_market_genesis',
            lambda events: prepare_career_cove_market_genesis(events, buyer_copper=0))
    database = tmp_path / 'cove-market.sqlite'
    total = COVE_COPPER + buyer_copper
    with SQLiteEventStore(database) as store:
        clock = TimeEngine(store)
        gateway = play_village_local.create_session(
            store, clock, player_needs_enabled=True, career_cove_market=True)
        ui = BrowserPlaySession(gateway)
        try:
            opening = store.verify(WORLD)
            assert len(opening.locations) == 22 and len(opening.npcs) == 25
            assert opening.entities[COVE_BUYER]['location_id'] == COVE
            assert opening.resources[COVE_BUYER]['coin_copper'] == buyer_copper
            assert opening.resources[COVE]['food'] == 0
            assert opening.resources[COVE]['coin_copper'] == 2
            assert opening.resources[COVE]['fish_stock'] == 1
            assert choose_local_food_purchase(opening, COVE_BUYER) is None

            def sales(s):
                return [t for t in s.market_trades.values()
                        if t['stock_owner_id'] == COVE and t['resource'] == 'food']

            def meals(s):
                return [m for m in s.consumptions.values() if m['npc_id'] == COVE_BUYER]

            state = opening
            while state.time < 9000:
                if buyer_copper and sales(state) and meals(state):
                    break
                ui.command('انتظر ' + str(min(120, 9000-state.time)))
                assert 'رُفض الأمر' not in ui.notice, ui.notice
                newer = store.load(WORLD)
                assert newer.time > state.time
                state = newer
                assert sum(v.get('coin_copper', 0) for v in state.resources.values()) == total
                store.snapshot(WORLD)

            trace = json.dumps({
                'time': state.time, 'buyer': dict(state.resources[COVE_BUYER]),
                'buyer_location': state.entities[COVE_BUYER]['location_id'],
                'cove': dict(state.resources[COVE]), 'trades': [dict(t) for t in sales(state)],
                'offers': [dict(t) for t in state.market_offers.values() if t['site_id'] == COVE],
                'meals': [dict(m) for m in meals(state)],
            }, default=str)
            catch_jobs = [j for j in state.production_jobs.values()
                          if j['recipe_id'] == FISH_RECIPE]
            assert len(catch_jobs) == 1, trace
            catch = catch_jobs[0]
            assert catch['status'] == 'completed' and catch['npc_id'] == FISHER, trace
            assert catch['output_after'] - catch['output_before'] == 2
            assert state.resources[COVE]['fish_stock'] == 0
            assert state.resources[COVE]['net'] == 1
            assert state.resources[PLAYER]['coin_copper'] == opening.resources[PLAYER]['coin_copper']
            assert not any(t['buyer_id'] == PLAYER for t in state.market_trades.values())
            assert not any(j['npc_id'] == PLAYER for j in state.production_jobs.values())

            if buyer_copper:
                assert len(sales(state)) == 1 and len(meals(state)) == 1, trace
                trade = sales(state)[0]
                assert (trade['buyer_id'], trade['seller_id'], trade['site_id'],
                        trade['quantity'], trade['total_paid']) == (
                            COVE_BUYER, FISHER, COVE, 1, BUYER_COPPER)
                assert catch['finished_at'] <= trade['executed_at']
                assert trade['pay_source_before'] == BUYER_COPPER and trade['pay_source_after'] == 0
                assert trade['pay_target_before'] == 0 and trade['pay_target_after'] == BUYER_COPPER
                assert state.resources[COVE]['food'] == 1
                assert state.resources[COVE]['coin_copper'] == BUYER_COPPER
                assert state.resources[COVE_BUYER]['food'] == 0
                assert state.resources[COVE_BUYER]['coin_copper'] == 0
            else:
                assert not any(t['buyer_id'] == COVE_BUYER for t in state.market_trades.values()), trace
                assert not meals(state), trace
                assert not sales(state), trace
                assert state.resources[COVE]['food'] == 2
                assert state.resources[COVE]['coin_copper'] == 0
                assert state.resources[COVE_BUYER]['coin_copper'] == 0
            saved = ledger(store)
            assert store.verify(WORLD).to_dict() == state.to_dict()
            store.snapshot(WORLD)
            assert store.db.execute('PRAGMA integrity_check').fetchone() == ('ok',)
            print('COVE_MARKET ' + trace + ' total_copper=' + str(total), flush=True)
        finally:
            clock.close_session(WORLD)
    with SQLiteEventStore(database) as reopened:
        assert reopened.verify(WORLD).to_dict() == state.to_dict()
        assert ledger(reopened) == saved


def test_cove_market_profile_flag_is_trusted_and_exclusive(tmp_path):
    with SQLiteEventStore(tmp_path / 'rejected.sqlite') as store:
        clock = TimeEngine(store)
        with pytest.raises(ValueError, match='trusted boolean'):
            play_village_local.create_session(store, clock, career_cove_market=1)
        with pytest.raises(ValueError, match='mutually exclusive'):
            play_village_local.create_session(
                store, clock, career_cove=True, career_cove_market=True)
