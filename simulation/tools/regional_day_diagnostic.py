"""Operator-only 24h regional economy diagnostic; never inject world events.

Run against an exact external checkout selected by the workflow. The only
player command is wait. All outputs are observations of canonical state.
No acceptance threshold is imposed on hunger, prosperity or survival.
"""
from __future__ import annotations

import argparse
from collections import Counter
import json
from pathlib import Path
from tempfile import TemporaryDirectory
from time import perf_counter

from carlos_sim import SQLiteEventStore, TimeEngine
from carlos_sim.economic_diagnostics import audit_npc_economy
from play_physical_supply import WORLD, PLAYER
from play_village_local import create_session
from play_village_ar import SETTLEMENT_LABELS, NPC_NAMES, LOCATION_NAMES

HOUR = 3600
PROFILES = {
    'cove-payroll': ('career_cove_payroll', 26, 22, 60),
    'flax': ('career_flax', 28, 23, 62),
    'crop-cycle': ('career_crop_cycle', 28, 23, 62),
    'aquifer': ('career_aquifer', 29, 23, 64),
    'abundant-well': ('career_abundant_well', 29, 23, 64),
    'food-access': ('career_food_access', 29, 23, 64),
    'bounded-food-access': ('career_bounded_food_access', 29, 23, 64),
    'earned-provisions': ('career_earned_provisions', 29, 23, 64),
    'daily-needs': ('career_daily_needs', 29, 23, 64),
    'daily-livelihoods': ('career_daily_livelihoods', 29, 23, 64),
}
RAW_STOCKS = ('standing_timber', 'iron_ore_reserve', 'wood', 'charcoal',
              'iron_ore', 'iron_fitting', 'plank', 'grain', 'seed',
              'water', 'groundwater_reserve', 'fish_stock', 'standing_flax', 'flax', 'rope',
              'net_kit', 'net', 'hoe_kit', 'hoe', 'food')


def measurements(state):
    audit = audit_npc_economy(state)
    jobs = [j for j in state.production_jobs.values() if j['status'] == 'completed']
    wage_jobs = [j for j in jobs if 'work_wage' in j]
    sales = list(state.market_trades.values())
    earned_food = Counter()
    food_wages_by_kind = Counter()
    for job in jobs:
        if 'food_wage' in job:
            wage = job['food_wage']
            earned_food[wage['worker_id']] += wage['amount']
            food_wages_by_kind['production'] += wage['amount']
    for trade in sales:
        if 'steward_food_wage' in trade:
            wage = trade['steward_food_wage']
            earned_food[wage['worker_id']] += wage['amount']
            food_wages_by_kind['steward'] += wage['amount']
    for who, circuit in state.supply_circuits.items():
        for receipt in circuit.get('food_payroll', {}).get('receipts', ()):
            if receipt['payment'] is not None:
                amount = receipt['payment']['worker_after'] - receipt['payment']['worker_before']
                earned_food[who] += amount
                food_wages_by_kind['freight'] += amount
    arrived = [t for t in state.travels.values() if t['status'] == 'arrived']
    cross = [t for t in arrived
             if SETTLEMENT_LABELS.get(t['origin']) is not None
             and SETTLEMENT_LABELS.get(t['destination']) is not None
             and SETTLEMENT_LABELS[t['origin']] != SETTLEMENT_LABELS[t['destination']]]
    meals = [m for m in state.consumptions.values() if m['npc_id'] in state.npcs]
    hunger = audit['npc_hunger']
    assert all(type(h) is int and 0 <= h <= 100 for h in hunger.values())
    paid = Counter()
    for job in wage_jobs:
        paid[job['work_wage']['worker_id']] += job['work_wage']['amount']
    meal_by_npc = Counter()
    for meal in meals:
        meal_by_npc[meal['npc_id']] += meal['quantity']
    residents = []
    for who, npc in sorted(state.npcs.items()):
        bag = state.resources.get(who, {})
        residents.append({
            'npc_id': who, 'name_ar': NPC_NAMES.get(who, who), 'role': npc['role'],
            'location': state.entities[who]['location_id'],
            'hunger': npc['needs']['hunger'], 'fatigue': npc['needs']['fatigue'],
            'food': bag.get('food'), 'copper': bag.get('coin_copper'),
            'earned_copper_from_production': paid[who], 'eaten_units': meal_by_npc[who],
            'earned_food_wages': earned_food[who],
        })
    sites = {site: {'name_ar': LOCATION_NAMES.get(site, site),
                    'village': SETTLEMENT_LABELS.get(site),
                    **{item: state.resources.get(site, {}).get(item)
                       for item in ('food', 'coin_copper', 'grain', 'water', 'fish_stock',
                                    'standing_flax', 'flax', 'rope', 'net_kit')}}
             for site in sorted(state.locations)}
    return {
        'hour': state.time // HOUR, 'time': state.time, 'revision': state.revision,
        'npc_count': len(state.npcs), 'site_count': len(state.locations),
        'npc_metabolism_policy': dict(state.metabolism_policy),
        'hunger70': sum(h >= 70 for h in hunger.values()),
        'hunger100': sum(h == 100 for h in hunger.values()),
        'hunger_average': round(sum(hunger.values()) / len(hunger), 2),
        'fatigue70': sum(n['needs']['fatigue'] >= 70 for n in state.npcs.values()),
        'npc_cash_zero': sum(x['copper'] == 0 for x in residents),
        'npc_cash_unknown': sum(x['copper'] is None for x in residents),
        'npc_food_zero': sum(x['food'] == 0 for x in residents),
        'npc_food_unknown': sum(x['food'] is None for x in residents),
        'copper_known_total': audit['copper_known_total'],
        'copper_unknown_owners': list(audit['copper_unknown_owners']),
        'copper_scope_complete': audit['copper_scope_complete'],
        'stock_known': {item: audit['stock_known_by_resource'].get(item, 0) for item in RAW_STOCKS},
        'stock_unknown_entries': audit['stock_unknown_entries'],
        'player_food_known': state.resources.get(PLAYER, {}).get('food'),
        'site_food_known': sum(b.get('food') or 0 for b in sites.values()),
        'npc_food_known': sum(x['food'] or 0 for x in residents),
        'escrow_food': sum(p['remaining'] for p in state.courier_provisions.values()),
        'farm_plots': {site: dict(plot) for site, plot in sorted(state.farm_plots.items())},
        'well_water': state.resources.get('well', {}).get('water'),
        'well_groundwater': state.resources.get('well', {}).get('groundwater_reserve'),
        'well_cash': state.resources.get('well', {}).get('coin_copper'),
        'grain_purchase_receipts': sum(len(c.get('grain_purchase', {}).get('receipts', ()))
                                       for c in state.supply_circuits.values()),
        'settled_grain_receipts': sum(r['received_at'] is not None
                                      for c in state.supply_circuits.values()
                                      for r in c.get('grain_purchase', {}).get('receipts', ())),
        'jobs_completed': len(jobs),
        'jobs_running': sum(j['status'] == 'running' for j in state.production_jobs.values()),
        'jobs_by_recipe': dict(sorted(Counter(j['recipe_id'] for j in jobs).items())),
        'wage_receipts': len(wage_jobs), 'wage_copper': sum(paid.values()),
        'earned_food_units': sum(earned_food.values()),
        'food_wages_by_worker': dict(sorted(earned_food.items())),
        'food_wages_by_kind': dict(sorted(food_wages_by_kind.items())),
        'people_with_production_wages': len(paid),
        'trades': len(sales), 'food_sales': sum(t['resource'] == 'food' for t in sales),
        'food_buyers': sorted({t['buyer_id'] for t in sales if t['resource'] == 'food'}),
        'food_sales_by_site': dict(sorted(Counter(t['site_id'] for t in sales
                                               if t['resource'] == 'food').items())),
        'paid_food_shoppers': sorted({t['buyer_id'] for t in sales if t['resource'] == 'food'
            and any(j['work_wage']['worker_id'] == t['buyer_id']
                    and j['work_wage']['paid_at'] <= t['executed_at'] for j in wage_jobs)}),
        'trade_copper_volume': sum(t['total_paid'] for t in sales
                                   if t['payment_resource'] == 'coin_copper'),
        'trades_by_resource': audit['trades_by_resource'],
        'trips_arrived': len(arrived), 'cross_village_arrivals': len(cross),
        'trips_by_npc': dict(sorted(Counter(t['npc_id'] for t in arrived).items())),
        'meals': len(meals), 'eaten_units': sum(meal_by_npc.values()),
        'people_who_ate': len(meal_by_npc),
        'open_food_offers': sum(o['status'] == 'open' and o['resource'] == 'food'
                                for o in state.market_offers.values()),
        'last_completed_job_at': max((j['finished_at'] for j in jobs), default=None),
        'last_trade_at': max((t['executed_at'] for t in sales), default=None),
        'last_meal_at': max((m['consumed_at'] for m in meals), default=None),
        'player_location': state.entities[PLAYER]['location_id'],
        'player_needs': dict(state.player_needs.get(PLAYER, {})),
        'residents': residents, 'sites': sites,
    }


def run(profile, source_sha, out):
    flag, npcs, sites, cash = PROFILES[profile]
    report = {
        'profile': profile, 'source_sha': source_sha,
        'status': 'RUNNING', 'target_seconds': 24 * HOUR,
        'scope': 'operator-only; independent world; player waits at home',
        'checkpoints': [],
    }
    out.parent.mkdir(parents=True, exist_ok=True)
    def save():
        out.write_text(json.dumps(report, ensure_ascii=False, indent=2), encoding='utf-8')
    def record(state, hour):
        assert state.time == hour * HOUR
        data = measurements(state)
        assert data['npc_count'] == npcs and data['site_count'] == sites
        assert data['copper_known_total'] == cash, data
        assert data['player_location'] == 'home'
        if hour:
            assert data['copper_unknown_owners'] == report['checkpoints'][0]['copper_unknown_owners']
        report['checkpoints'].append(data)
        save()
        compact = {k: data[k] for k in (
            'hour', 'revision', 'hunger70', 'hunger100', 'hunger_average',
            'npc_cash_zero', 'copper_known_total', 'jobs_completed', 'wage_receipts',
            'wage_copper', 'earned_food_units', 'trades', 'food_sales', 'trips_arrived',
            'cross_village_arrivals', 'meals', 'people_who_ate',
            'site_food_known', 'npc_food_known', 'escrow_food', 'open_food_offers',
            'well_water', 'well_groundwater', 'well_cash', 'settled_grain_receipts')}
        compact['harvests'] = data['jobs_by_recipe'].get('finite-harvest', 0)
        compact['pumps'] = data['jobs_by_recipe'].get('finite-aquifer-to-well', 0)
        print('REGIONAL_DAY_CHECKPOINT ' + json.dumps(compact, sort_keys=True), flush=True)

    started = perf_counter()
    try:
        with TemporaryDirectory(prefix='carlos-regional-day-') as folder:
            database = Path(folder) / 'day.sqlite'
            with SQLiteEventStore(database) as store:
                clock = TimeEngine(store)
                gateway = create_session(store, clock, player_needs_enabled=True, **{flag: True})
                try:
                    state = store.verify(WORLD)
                    player_before = dict(state.resources[PLAYER])
                    record(state, 0)
                    serial = 0
                    for hour in range(1, 25):
                        target = hour * HOUR
                        while state.time < target:
                            serial += 1
                            assert serial <= 4096, 'bounded wait count exceeded'
                            before = (state.time, state.revision)
                            gateway.wait(target - state.time, command_id=f'day-{serial}',
                                         expected_revision=state.revision)
                            state = store.load(WORLD)
                            assert before < (state.time, state.revision)
                            assert before[0] <= state.time <= target
                            store.snapshot(WORLD)
                        record(state, hour)
                    assert dict(state.resources[PLAYER]) == player_before
                    assert not any(t['buyer_id'] == PLAYER or t['seller_id'] == PLAYER
                                   for t in state.market_trades.values())
                    assert not any(j['npc_id'] == PLAYER for j in state.production_jobs.values())
                    assert not any(t['npc_id'] == PLAYER for t in state.travels.values())
                    assert not any(m['npc_id'] == PLAYER for m in state.consumptions.values())
                    assert store.verify(WORLD).to_dict() == state.to_dict()
                    assert store.db.execute('PRAGMA integrity_check').fetchone() == ('ok',)
                    assert store.db.execute('PRAGMA foreign_key_check').fetchall() == []
                    verified = state.to_dict()
                    store.snapshot(WORLD)
                finally:
                    clock.close_session(WORLD)
            with SQLiteEventStore(database) as reopened:
                assert reopened.verify(WORLD).to_dict() == verified
                assert reopened.db.execute('PRAGMA integrity_check').fetchone() == ('ok',)
        first, final = report['checkpoints'][0], report['checkpoints'][-1]
        print('REGIONAL_DAY_FINAL_LOCAL_ACCESS ' + json.dumps({
            'residents': final['residents'],
            'food_sites': {site: values for site, values in final['sites'].items()
                           if values.get('food') is not None and values['food'] > 0},
            'farms': final['farm_plots'],
            'food_buyers': final['food_buyers'],
            'paid_food_shoppers': final['paid_food_shoppers'],
            'food_sales_by_site': final['food_sales_by_site'],
            'food_wages_by_worker': final['food_wages_by_worker'],
        }, ensure_ascii=False, sort_keys=True), flush=True)
        halfway = report['checkpoints'][12]
        report['status'] = 'DAY_24_COMPLETED_REPLAY_VERIFIED'
        report['engine_integrity_pass'] = True
        report['elapsed_wall_seconds'] = round(perf_counter()-started, 2)
        report['economy_observation'] = {
            'scope': 'descriptive, not a sustainability acceptance gate',
            'hunger100_initial': first['hunger100'],
            'hunger100_final': final['hunger100'],
            'second_half_activity': {k: final[k] - halfway[k] for k in
                                     ('jobs_completed', 'trades', 'food_sales', 'meals',
                                      'trips_arrived', 'wage_copper', 'earned_food_units')},
            'final_food': final['stock_known']['food'],
            'last_completed_job_at': final['last_completed_job_at'],
            'last_trade_at': final['last_trade_at'], 'last_meal_at': final['last_meal_at'],
            'known_money_constant': all(x['copper_known_total'] == cash for x in report['checkpoints']),
            'money_scope_complete': final['copper_scope_complete'],
        }
        save()
        print('REGIONAL_DAY_RESULT ' + json.dumps({
            'profile': profile, 'source_sha': source_sha, 'status': report['status'],
            'wall_seconds': report['elapsed_wall_seconds'],
            'observation': report['economy_observation'],
            'final': {k: v for k, v in final.items() if k not in ('residents', 'sites')},
        }, sort_keys=True), flush=True)
    except Exception as error:
        report['status'] = 'DIAGNOSTIC_INTERRUPTED'
        report['error'] = f'{type(error).__name__}: {error}'
        save()
        raise


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--profile', choices=sorted(PROFILES), required=True)
    parser.add_argument('--source-sha', required=True)
    parser.add_argument('--out', type=Path, required=True)
    args = parser.parse_args()
    run(args.profile, args.source_sha, args.out)
