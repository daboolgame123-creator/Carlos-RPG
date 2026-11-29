"""02F: preserve real work, wages, local knowledge and calibrated needs."""
from pathlib import Path
import sys

import pytest
from carlos_sim import SQLiteEventStore, TimeEngine

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'scenarios' / 'test_village'))
from play_physical_supply import WORLD, PLAYER
from play_village_local import create_session
from play_village_browser import BrowserPlaySession
from play_village_daily_needs_genesis import NPC_DAILY_NEEDS
from play_village_farm_carpentry_genesis import CARPENTRY_RECIPE


def test_daily_livelihoods_composes_existing_contracts_and_needs(tmp_path):
    states = {}
    for flag in ('career_daily_needs', 'career_earned_provisions', 'career_daily_livelihoods'):
        with SQLiteEventStore(tmp_path / (flag + '.sqlite')) as store:
            clock = TimeEngine(store)
            gateway = create_session(store, clock, player_needs_enabled=True, **{flag: True})
            try:
                s = store.verify(WORLD)
                states[flag] = s.to_dict()
                assert len(s.npcs) == 29 and len(s.locations) == 23
                assert sum(x.get('coin_copper', 0) for x in s.resources.values()) == 64
                daily = flag != 'career_earned_provisions'
                wages = flag != 'career_daily_needs'
                assert dict(s.metabolism_policy) == (NPC_DAILY_NEEDS if daily else {})
                assert gateway.engine.bounded_shopping_legs_enabled is daily
                assert gateway.engine.shopping_routes_enabled is daily
                assert gateway.engine.food_for_work_enabled is wages
                assert gateway.engine.integrated_livelihoods_enabled is wages
                if wages:
                    assert s.production_recipes['grain-to-bread']['wage_food'] == 1
                    assert s.market_stalls['market']['food_wage_sales_required'] == 2
                    assert s.supply_circuits['huda']['food_payroll']['interval_seconds'] == 43200
                    assert not s.supply_circuits['huda']['food_payroll']['receipts']
                    assert not s.production_jobs and not s.market_trades
            finally:
                clock.close_session(WORLD)
    daily, wages, combined = (states[f] for f in ('career_daily_needs',
                             'career_earned_provisions', 'career_daily_livelihoods'))
    for key in ('resources', 'npcs', 'entities', 'routes', 'locations',
                'npc_routines', 'farm_plots', 'player_needs'):
        assert daily[key] == wages[key] == combined[key], key
    for key in ('production_recipes', 'market_stalls', 'supply_circuits'):
        assert combined[key] == wages[key], key


@pytest.mark.parametrize('flags', [
    {'career_daily_livelihoods': 1},
    {'career_daily_livelihoods': True, 'career_daily_needs': True},
    {'career_daily_livelihoods': True, 'career_earned_provisions': True},
])
def test_new_profile_is_exclusive_trusted_setup(tmp_path, flags):
    with SQLiteEventStore(tmp_path / 'invalid.sqlite') as store:
        with pytest.raises(ValueError):
            create_session(store, TimeEngine(store), **flags)


def test_regional_browser_work_and_travel_are_real_and_locally_visible(tmp_path):
    with SQLiteEventStore(tmp_path / 'regional-ui.sqlite') as store:
        clock = TimeEngine(store)
        gateway = create_session(store, clock, player_needs_enabled=True,
                                 career_daily_livelihoods=True)
        ui = BrowserPlaySession(gateway)
        try:
            initial = store.verify(WORLD).to_dict()
            page = ui.page().decode('utf-8')
            assert '<html lang="ar" dir="rtl">' in page
            assert 'الموقع: المنزل (home)' in page
            assert 'قرية السهل' in page and 'قرية التل' not in page
            assert 'carpentry-ridge' not in page and 'ridge_market' not in page
            assert store.verify(WORLD).to_dict() == initial

            def command(line):
                ui.command(line)
                assert 'رُفض الأمر' not in ui.notice, (line, ui.notice)
                s = store.load(WORLD)
                assert sum(x.get('coin_copper', 0) for x in s.resources.values()) == 64
                return s

            def travel(route, seconds, destination):
                before = store.load(WORLD)
                command('اذهب ' + route)
                assert gateway.inspect().status == 'traveling'
                if seconds > 1:
                    almost = command('انتظر ' + str(seconds - 1))
                    assert almost.entities[PLAYER]['location_id'] == before.entities[PLAYER]['location_id']
                    assert 'data-route-id=' not in ui.page().decode('utf-8')
                arrived = command('انتظر 1')
                assert arrived.entities[PLAYER]['location_id'] == destination
                assert arrived.time == before.time + seconds
                return arrived

            travel('home-carpentry', 120, 'carpentry')
            page = ui.page().decode('utf-8')
            assert 'ابدأ العمل: نجار' in page and 'طريق القوافل' in page
            command('اعمل ' + CARPENTRY_RECIPE)
            before = command('انتظر 119')
            assert before.resources[PLAYER]['coin_copper'] == initial['resources'][PLAYER]['coin_copper']
            assert 'كارلوس يعمل' in ui.page().decode('utf-8')
            after = command('انتظر 1')
            job, = [j for j in after.production_jobs.values() if j['npc_id'] == PLAYER]
            assert job['status'] == 'completed'
            assert job['work_wage']['amount'] == 2
            assert after.resources[PLAYER]['coin_copper'] == initial['resources'][PLAYER]['coin_copper'] + 2
            assert job['output_after'] - job['output_before'] == 2
            assert 'استلم كارلوس أجرًا فعليًا' in ui.notice

            travel('carpentry-ridge', 900, 'ridge_workshop')
            assert 'القرية: <strong>قرية التل</strong>' in ui.page().decode('utf-8')
            final = travel('ridge-workshop-market', 30, 'ridge_market')
            assert 'الموقع: سوق السراج (ridge_market)' in ui.page().decode('utf-8')
            assert dict(final.metabolism_policy) == NPC_DAILY_NEEDS
            assert store.verify(WORLD).to_dict() == final.to_dict()
            store.snapshot(WORLD)
            assert store.db.execute('PRAGMA integrity_check').fetchone() == ('ok',)
        finally:
            clock.close_session(WORLD)
    with SQLiteEventStore(tmp_path / 'regional-ui.sqlite') as reopened:
        assert reopened.verify(WORLD).to_dict() == final.to_dict()
