"""Operator-only matched 24h diagnostic; explicitly outside default testpaths."""
from collections import Counter
import json
import os
from pathlib import Path

import pytest

from carlos_sim import SQLiteEventStore, TimeEngine
from carlos_sim.domain import canonical_hash
from play_physical_supply import WORLD, PLAYER
from play_village_local import create_session
from play_village_flax_genesis import FLAX_COPPER

HOUR = 3600
CHECKPOINTS = (0, 3, 6, 12, 18, 24)


def measure(state):
    jobs = [j for j in state.production_jobs.values() if j['status'] == 'completed']
    cash = {who: stock['coin_copper'] for who, stock in sorted(state.resources.items())
            if 'coin_copper' in stock}
    assert all(type(n) is int and n >= 0 for n in cash.values())
    assert sum(cash.values()) == FLAX_COPPER == 60
    output = Counter()
    for job in jobs:
        recipe = state.production_recipes[job['recipe_id']]
        output[recipe['output_resource']] += job['output_after'] - job['output_before']
    return {
        'hour': state.time // HOUR, 'time': state.time, 'revision': state.revision,
        'npc_count': len(state.npcs), 'location_count': len(state.locations),
        'hunger_100': sum(n['needs']['hunger'] == 100 for n in state.npcs.values()),
        'meals': len(state.consumptions), 'all_sales': len(state.market_trades),
        'sales_by_resource': dict(Counter(t['resource'] for t in state.market_trades.values())),
        'completed_jobs': len(jobs),
        'jobs_by_recipe': dict(Counter(j['recipe_id'] for j in jobs)),
        'production_output_by_resource': dict(output),
        'production_copper_wages': sum(j['work_wage']['amount'] for j in jobs if 'work_wage' in j),
        'arrived_trips': sum(t['status'] == 'arrived' for t in state.travels.values()),
        'copper_total': sum(cash.values()), 'copper_by_owner': cash,
        'stock_by_owner': {who: dict(stock) for who, stock in sorted(state.resources.items())},
        'people': {who: {
            'hunger': n['needs']['hunger'], 'fatigue': n['needs']['fatigue'],
            'location': state.entities[who]['location_id'],
            'meals': sum(m['npc_id'] == who for m in state.consumptions.values()),
        } for who, n in sorted(state.npcs.items())},
    }


def ledger(store):
    return tuple(store.db.execute(
        'SELECT seq, command_id, payload, hash FROM events WHERE world_id=? ORDER BY seq', (WORLD,)))


@pytest.mark.parametrize('profile', ['career_flax', 'career_bread_autonomy'])
def test_matched_twentyfour_hours(tmp_path, profile):
    path = tmp_path / (profile + '.sqlite')
    rows = []
    with SQLiteEventStore(path) as store:
        clock = TimeEngine(store)
        gateway = create_session(store, clock, player_needs_enabled=True, **{profile: True})
        try:
            state = store.verify(WORLD)
            assert len(state.npcs) == 26 and len(state.locations) == 23
            player_opening = dict(state.resources[PLAYER])
            player_location = state.entities[PLAYER]['location_id']
            serial = 0
            for hour in CHECKPOINTS:
                target = hour * HOUR
                while state.time < target:
                    before = state.time
                    seconds = min(900, target - before)
                    serial += 1
                    assert serial <= 1000, 'bounded diagnostic must make progress'
                    gateway.wait(seconds, command_id=f'matched-day-{serial}',
                                 expected_revision=state.revision)
                    state = store.load(WORLD)
                    assert before < state.time <= before + seconds
                    assert sum(v.get('coin_copper', 0) for v in state.resources.values()) == 60
                    store.snapshot(WORLD)
                assert state.time == target
                assert dict(state.resources[PLAYER]) == player_opening
                assert state.entities[PLAYER]['location_id'] == player_location
                assert not any(t['buyer_id'] == PLAYER or t['seller_id'] == PLAYER
                               for t in state.market_trades.values())
                assert not any(j['npc_id'] == PLAYER for j in state.production_jobs.values())
                assert store.verify(WORLD).to_dict() == state.to_dict()
                row = measure(state)
                assert row['npc_count'] == 26 and row['location_count'] == 23
                if rows:
                    for key in ('meals', 'all_sales', 'completed_jobs', 'arrived_trips',
                                'production_copper_wages'):
                        assert row[key] >= rows[-1][key], key
                rows.append(row)
                print('MATCHED_DAY_CHECKPOINT ' + json.dumps({
                    'profile': profile, **{k: row[k] for k in (
                        'hour', 'hunger_100', 'meals', 'all_sales', 'completed_jobs',
                        'production_copper_wages', 'arrived_trips', 'copper_total')}},
                    sort_keys=True), flush=True)
            assert store.db.execute('PRAGMA integrity_check').fetchone() == ('ok',)
            assert store.db.execute('PRAGMA foreign_key_check').fetchall() == []
            final = state.to_dict()
            saved = ledger(store)
            assert len(saved) == state.revision
            report = {
                'status': 'DIAGNOSTIC_ONLY / ECONOMIC_SUSTAINABILITY_UNPROVEN',
                'profile': profile, 'hours': 24, 'wait_commands': serial,
                'events': len(saved), 'state_hash': canonical_hash(final),
                'ledger_hash': canonical_hash(saved), 'checkpoints': rows,
                'final_state': final,
            }
        finally:
            clock.close_session(WORLD)
    with SQLiteEventStore(path) as reopened:
        assert reopened.verify(WORLD).to_dict() == final
        assert ledger(reopened) == saved
        assert reopened.db.execute('PRAGMA integrity_check').fetchone() == ('ok',)
    # Operator artifacts only; never expose this private world audit to players.
    if folder := os.environ.get('CARLOS_DAY_ARTIFACT_DIR'):
        destination = Path(folder)
        destination.mkdir(parents=True, exist_ok=True)
        (destination / (profile + '.json')).write_text(
            json.dumps(report, ensure_ascii=False, sort_keys=True, indent=2), encoding='utf-8')
    print('MATCHED_DAY_RESULT ' + json.dumps({
        k: v for k, v in report.items() if k not in ('checkpoints', 'final_state')}, sort_keys=True), flush=True)
