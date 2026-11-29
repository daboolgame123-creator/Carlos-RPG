"""01Y: bounded delayed ecology and in-kind fisher contract A/B.

Same 01V world, same four physical prey lots, same money, population,
contract and tools. Only time-zero accessible vs delayed prey differs.
No runtime grants, forced NPC actions, or changes to historical profiles.
This is a diagnostic, not an assertion that anyone must survive or repeat work.
"""
from dataclasses import replace
import json

import pytest

from carlos_sim import SQLiteEventStore, TimeEngine, LivingWorldEngine
import play_village_local
from play_physical_supply import WORLD, PLAYER
from play_village_cove_genesis import COVE, FISHER, FISH_RECIPE
from play_village_cove_market_genesis import (
    prepare_career_cove_market_genesis, COVE_MARKET_COPPER,
)

CYCLE = 'cove-finite-ecology'
PERIOD = 1800
PREY_TOTAL = 4
HOUR = 3600
CHECKPOINTS = (0, 3, 6, 12, 18, 24)


def prepare_finite_cove(events, *, paced):
    if type(paced) is not bool:
        raise ValueError('paced must be an explicit test choice')
    result = list(events)
    prepare_career_cove_market_genesis(result)
    cause = '01Y trusted finite cove ecology and in-kind contract'
    i, = [i for i, e in enumerate(result)
          if e.event_type == 'ResourceChanged' and e.data['owner_id'] == COVE
          and e.data['resource'] == 'fish_stock']
    stock = result[i]
    if stock.data['current'] != 1 or stock.data['previous'] is not None:
        raise ValueError('unexpected 01V cove fish stock')
    # Existing environment reducer exposes wild_food only. Reinterpret the
    # original one catch lot and declare three extra physical lots at genesis
    # in BOTH arms. Neither arm uses the old fish_stock commodity.
    accessible = 1 if paced else PREY_TOTAL
    result[i:i+1] = [
        replace(stock, cause=cause, data={**stock.data, 'resource': 'wild_food',
                                         'current': accessible}),
        replace(stock, cause=cause, data={**stock.data, 'resource': 'regrowth_reserve',
                                         'current': PREY_TOTAL-accessible}),
    ]
    i, = [i for i, e in enumerate(result)
          if e.event_type == 'ProductionRecipeConfigured' and e.data['id'] == FISH_RECIPE]
    old = result[i]
    if old.data['input_resource'] != 'fish_stock' or old.data['wage_coin'] != 1:
        raise ValueError('unexpected original fishing terms')
    terms = dict(old.data)
    del terms['wage_coin']
    # Reuse existing finite wildlife production and protected real food-wage
    # rules. The historical 36h wage cooldown is NOT modified or bypassed.
    terms.update(input_resource='wild_food', wage_food=2)
    result[i] = replace(old, cause=cause, data=terms)
    result.append(replace(stock, cause=cause, event_type='EnvironmentalCycleConfigured',
        data={'id': CYCLE, 'site_id': COVE, 'period_seconds': PERIOD,
              'capacity': PREY_TOTAL}))
    events[:] = result


def measure(state):
    stock = state.resources[COVE]
    cycle = state.environment_cycles[CYCLE]
    catches = [j for j in state.production_jobs.values()
               if j['recipe_id'] == FISH_RECIPE]
    completed = [j for j in catches if j['status'] == 'completed']
    collected = sum(f['quantity'] for f in state.foraging_attempts.values()
                    if f['site_id'] == COVE)
    # Count reserved prey even for jobs that have not completed yet.
    assert stock['wild_food'] + stock['regrowth_reserve'] + len(catches) + collected == PREY_TOTAL
    assert 0 <= cycle['converted'] <= cycle['ticks']
    assert all(j['input_before'] - j['input_after'] == 1 for j in catches)
    assert all(j['npc_id'] == FISHER for j in catches)
    assert all(j['output_after'] - j['output_before'] == 2 for j in completed)
    wage_receipts = [j['food_wage'] for j in completed if 'food_wage' in j]
    assert len(wage_receipts) <= 1  # 36h cooldown unchanged
    for w in wage_receipts:
        assert w['amount'] == 2 and w['worker_id'] == FISHER
        assert w['site_before'] - w['site_after'] == w['worker_after'] - w['worker_before'] == 2
    total = sum(v.get('coin_copper', 0) for v in state.resources.values())
    assert total == COVE_MARKET_COPPER == 58
    sales = [t for t in state.market_trades.values()
             if t['stock_owner_id'] == COVE and t['resource'] == 'food']
    assert all(t['total_paid'] == t['unit_price'] * t['quantity'] for t in sales)
    fisher_meals = sum(m['quantity'] for m in state.consumptions.values() if m['npc_id'] == FISHER)
    return {
        'hour': state.time // HOUR, 'events': state.revision,
        'available_prey': stock['wild_food'], 'reserve': stock['regrowth_reserve'],
        'converted': cycle['converted'], 'ticks': cycle['ticks'],
        'catch_starts': len(catches), 'completed_catches': len(completed),
        'cove_forage': collected, 'cove_food': stock['food'],
        'cove_cash': stock['coin_copper'], 'cove_sales': len(sales),
        'fisher_hunger': state.npcs[FISHER]['needs']['hunger'],
        'fisher_meals': fisher_meals,
        'fisher_food_wage_portions': sum(w['amount'] for w in wage_receipts),
        'npc_meals': len(state.consumptions),
        'jobs': sum(j['status'] == 'completed' for j in state.production_jobs.values()),
        'trades': len(state.market_trades),
        'hunger100': sum(n['needs']['hunger'] == 100 for n in state.npcs.values()),
        'copper': total,
    }


@pytest.mark.parametrize('paced', [False, True], ids=['upfront', 'paced'])
def test_finite_cove_equal_resource_day(tmp_path, monkeypatch, paced):
    monkeypatch.setattr(play_village_local, 'prepare_career_cove_market_genesis',
                        lambda events: prepare_finite_cove(events, paced=paced))
    # Constructor-validated existing opt-in policy, identical in both arms.
    monkeypatch.setattr(play_village_local, 'LivingWorldEngine',
                        lambda *a, **kw: LivingWorldEngine(*a, food_for_work_enabled=True, **kw))
    path = tmp_path / 'finite-cove.sqlite'
    with SQLiteEventStore(path) as store:
        clock = TimeEngine(store)
        gateway = play_village_local.create_session(
            store, clock, player_needs_enabled=True, career_cove_market=True)
        try:
            state = store.verify(WORLD)
            assert len(state.npcs) == 25 and len(state.locations) == 22
            assert state.resources[COVE]['wild_food'] == (1 if paced else 4)
            assert state.resources[COVE]['regrowth_reserve'] == (3 if paced else 0)
            assert state.resources[COVE]['net'] == state.resources[COVE]['food'] == 0
            assert state.resources[PLAYER]['coin_copper'] == 0
            opening_cycle = state.environment_cycles[CYCLE]
            assert opening_cycle['next_due'] == (PERIOD if paced else None)
            serial = 0
            observations = []
            for hour in CHECKPOINTS:
                target = hour * HOUR
                while state.time < target:
                    before = state.time
                    seconds = min(900, target - before)
                    serial += 1
                    assert serial <= 1000
                    gateway.wait(seconds, command_id=f'cove-day-{serial}',
                                 expected_revision=state.revision)
                    state = store.load(WORLD)
                    assert before < state.time <= before + seconds
                    measure(state)
                    store.snapshot(WORLD)
                assert state.time == target
                row = measure(state)
                assert row['reserve'] + row['converted'] == (3 if paced else 0)
                if paced:
                    assert row['converted'] <= min(3, state.time // PERIOD)
                else:
                    assert row['converted'] == 0
                assert not any(t['buyer_id'] == PLAYER or t['seller_id'] == PLAYER
                               for t in state.market_trades.values())
                assert not any(j['npc_id'] == PLAYER for j in state.production_jobs.values())
                assert state.entities[PLAYER]['location_id'] == 'home'
                assert state.resources[PLAYER]['coin_copper'] == 0
                assert store.verify(WORLD).to_dict() == state.to_dict()
                observations.append(row)
                print('COVE_ECOLOGY_CHECKPOINT ' + json.dumps(
                    {'arm': 'paced' if paced else 'upfront', **row}, sort_keys=True), flush=True)
            final = observations[-1]
            if paced:
                # With capacity four and at most four total prey, each
                # scheduled lot has room; no missed conversion is needed.
                assert final['converted'] == 3 and final['reserve'] == 0
            else:
                assert final['converted'] == 0 and final['ticks'] == 0
            assert state.environment_cycles[CYCLE]['next_due'] is None
            assert store.db.execute('PRAGMA integrity_check').fetchone() == ('ok',)
            assert store.db.execute('PRAGMA foreign_key_check').fetchall() == []
            saved = tuple(store.db.execute(
                'SELECT seq, command_id, hash FROM events WHERE world_id=? ORDER BY seq', (WORLD,)))
            print('COVE_ECOLOGY_DAY ' + json.dumps({
                'arm': 'paced' if paced else 'upfront', 'waits': serial,
                'observations': observations, 'status': 'DIAGNOSTIC_ONLY',
            }, sort_keys=True), flush=True)
        finally:
            clock.close_session(WORLD)
    with SQLiteEventStore(path) as reopened:
        assert reopened.verify(WORLD).to_dict() == state.to_dict()
        assert tuple(reopened.db.execute(
            'SELECT seq, command_id, hash FROM events WHERE world_id=? ORDER BY seq', (WORLD,))) == saved
