"""Real finite paid errands through a known intermediate empty market."""
import json

import pytest

from carlos_sim import DomainEvent, LivingWorldEngine, SQLiteEventStore, TimeEngine
from carlos_sim.store import InvalidEvent

WORLD = 'shopping-trip'


def event(kind, data, actor=None, at=0):
    return DomainEvent(kind, actor, 'finite itinerary regression fixture', at, data)


def seed(db, workers=1, *, fatigue=0, safety=0, personal_food=0):
    db.create_world(WORLD)
    ev = []
    for loc in ['market', 'aa-frontier', 'zz-destination'] + [place for i in range(workers) for place in (f'home-{i}', f'work-{i}')]:
        ev.append(event('LocationCreated', {'id': loc, 'name': loc}))
    for rid, a, b in [('market-frontier', 'market', 'aa-frontier'),
                       ('frontier-end', 'aa-frontier', 'zz-destination')] + [
                           (f'home-road-{i}', f'work-{i}', 'market') for i in range(workers)]:
        ev.append(event('RouteCreated', {'id': rid, 'a': a, 'b': b, 'seconds': 10}))
    stocks = {'market': {'food': 1, 'coin_copper': 0}, 'customer': {'food': 0, 'coin_copper': 2}}
    ev.extend([
        event('EntityCreated', {'id': 'seller', 'name': 'Seller', 'controller': 'npc', 'location_id': 'market'}),
        event('NPCConfigured', {'npc_id': 'seller', 'role': 'merchant',
              'needs': {'hunger': 0, 'fatigue': 0, 'safety': 0},
              'goals': {'earn': 0, 'explore': 0, 'survive': 0}}),
        event('EntityCreated', {'id': 'customer', 'name': 'Customer', 'controller': 'player', 'location_id': 'market'}),
        event('MarketStallConfigured', {'site_id': 'market', 'keeper_id': 'seller'}),
    ])
    for i in range(workers):
        who, home = f'worker-{i}', f'work-{i}'
        ev.extend([
            event('EntityCreated', {'id': who, 'name': who, 'controller': 'npc', 'location_id': home}),
            event('NPCConfigured', {'npc_id': who, 'role': 'artisan',
                  'needs': {'hunger': 70, 'fatigue': fatigue, 'safety': safety},
                  'goals': {'earn': 0, 'explore': 0, 'survive': 30}}),
            event('NPCRoutineConfigured', {'npc_id': who, 'home_id': f'home-{i}',
                  'workplace_id': home, 'work_start': 0, 'work_end': 80000}),
            event('ProductionRecipeConfigured', {'id': f'job-{i}', 'site_id': home, 'role': 'artisan',
                  'input_resource': 'raw', 'input_amount': 1, 'output_resource': 'goods',
                  'output_amount': 1, 'tool_resource': 'tool', 'duration_seconds': 1, 'wage_coin': 2}),
        ])
        stocks[home] = {'raw': 1, 'goods': 0, 'tool': 1, 'coin_copper': 2}
        stocks[who] = {'food': personal_food, 'coin_copper': 0, 'labor_units': 0, 'investigation_attempts': 0}
    for owner, stock in stocks.items():
        for resource, amount in stock.items():
            ev.append(event('ResourceChanged', {'owner_id': owner, 'resource': resource,
                'previous': None, 'current': amount, 'source': 'initialization'}))
    recipes = [e for e in ev if e.event_type == 'ProductionRecipeConfigured']
    ev = [e for e in ev if e.event_type != 'ProductionRecipeConfigured'] + recipes
    db.append(WORLD, 'bootstrap', 0, ev, bootstrap=True)
    clock = TimeEngine(db)
    clock.open_session(WORLD)
    # Genuine prior stocked quote and purchase, not a forged historical listing.
    db.append(WORLD, 'prior-sale', db.load(WORLD).revision, [
        event('MarketOfferPosted', {'id': 'old-food', 'seller_id': 'seller', 'stock_owner_id': 'market',
              'site_id': 'market', 'resource': 'food', 'quantity': 1,
              'payment_resource': 'coin_copper', 'unit_price': 2}, 'seller'),
        event('MarketTradeExecuted', {'id': 'sold-food', 'offer_id': 'old-food', 'buyer_id': 'customer',
              'quantity': 1, 'expected_unit_price': 2}, 'customer'),
    ], market_authorized=True)
    db.append(WORLD, 'local-surveys', db.load(WORLD).revision, [
        event('NPCNavigationSurveyed', {'npc_id': f'worker-{i}'}, f'worker-{i}') for i in range(workers)
    ], movement_authorized=True)
    engine = LivingWorldEngine(db, clock, max_events_per_advance=5000,
        navigation_enabled=True, routines_enabled=True, survival_enabled=True,
        consumption_enabled=True, economic_enabled=True, agriculture_enabled=True,
        multi_professional_markets_enabled=True, compound_procurement_enabled=True,
        professional_full_life_enabled=True, shopping_routes_enabled=True)
    return clock, engine


def advance(db, engine, target):
    s = db.load(WORLD)
    return engine.advance(WORLD, seconds=target-s.time, command_id=f'wait-{target}', expected_revision=s.revision).state


def test_eight_npcs_do_not_abandon_frontier_search_at_known_empty_market(tmp_path):
    with SQLiteEventStore(tmp_path/'eight.sqlite') as db:
        clock, engine = seed(db, workers=7)
        try:
            s = advance(db, engine, 41)
            assert len(s.npcs) == 8
            for i in range(7):
                who = f'worker-{i}'
                assert 'aa-frontier' in s.navigation[who]['visited']
                assert any(t['npc_id'] == who and t['origin'] == 'market'
                           and t['destination'] == 'aa-frontier' and t['start'] == 31
                           for t in s.travels.values())
            assert sum(v.get('coin_copper', 0) for v in s.resources.values()) == 16
            assert db.verify(WORLD).to_dict() == s.to_dict()
        finally:
            clock.close_session(WORLD)


def test_recorded_goal_survives_snapshot_reopen_and_completes_real_return(tmp_path):
    path = tmp_path/'resume.sqlite'
    with SQLiteEventStore(path) as db:
        clock, engine = seed(db)
        s = advance(db, engine, 31)
        # At the intermediate known market the next physical leg is already
        # scheduled, while the persisted goal remains the farther frontier.
        assert s.navigation['worker-0']['target'] == 'aa-frontier'
        assert s.entities['worker-0']['location_id'] == 'market'
        assert any(t['status'] == 'traveling' and t['destination'] == 'aa-frontier'
                   for t in s.travels.values())
        db.snapshot(WORLD)
        saved = s.to_dict()
        clock.close_session(WORLD)
    with SQLiteEventStore(path) as db:
        assert db.verify(WORLD).to_dict() == saved
        clock = TimeEngine(db)
        clock.open_session(WORLD)
        engine = LivingWorldEngine(db, clock, max_events_per_advance=5000,
            navigation_enabled=True, routines_enabled=True, survival_enabled=True,
            consumption_enabled=True, economic_enabled=True, agriculture_enabled=True,
            multi_professional_markets_enabled=True, compound_procurement_enabled=True,
            professional_full_life_enabled=True, shopping_routes_enabled=True)
        s = advance(db, engine, 61)
        assert 'aa-frontier' in s.navigation['worker-0']['visited']
        # The genuine failed visit's multi-leg return reached the work anchor;
        # a fresh search is allowed instead of being stolen by that old visit.
        assert any(t['npc_id'] == 'worker-0' and t['destination'] == 'work-0'
                   and t['arrived_at'] == 61 for t in s.travels.values())
        assert s.navigation['worker-0']['target'] == 'zz-destination'
        final = advance(db, engine, 180)
        assert 'zz-destination' in final.navigation['worker-0']['visited']
        assert final.navigation['worker-0']['target'] is None
        assert final.entities['worker-0']['location_id'] == 'work-0'
        assert len([t for t in final.travels.values() if t['npc_id'] == 'worker-0']) == 12
        assert db.verify(WORLD).to_dict() == final.to_dict()
        assert db.db.execute('PRAGMA integrity_check').fetchone() == ('ok',)
        clock.close_session(WORLD)


@pytest.mark.parametrize('variant', ['wrong-location', 'wrong-target', 'untrusted', 'traveling'])
def test_target_completion_cannot_be_forged_or_change_resources(tmp_path, variant):
    with SQLiteEventStore(tmp_path/'denied.sqlite') as db:
        clock, engine = seed(db)
        db.append(WORLD, 'target', db.load(WORLD).revision, [event(
            'NPCNavigationTargetSet', {'npc_id': 'worker-0', 'target': 'market'}, 'worker-0')],
            movement_authorized=True)
        if variant == 'traveling':
            advance(db, engine, 1)
        before = db.load(WORLD).to_dict()
        completion = event('NPCNavigationTargetReached', {
            'npc_id': 'worker-0', 'target': 'work-0' if variant == 'wrong-target' else 'market'}, 'worker-0', at=before['time'])
        with pytest.raises(InvalidEvent):
            db.append(WORLD, 'forged-completion', before['revision'], [completion],
                      movement_authorized=variant != 'untrusted')
        assert db.verify(WORLD).to_dict() == before
        clock.close_session(WORLD)


@pytest.mark.parametrize('setup', [{'fatigue': 75}, {'safety': 75}, {'personal_food': 1}])
def test_recorded_destination_pauses_for_rest_danger_or_owned_food(tmp_path, setup):
    from carlos_sim.market_navigation import continue_known_market_target
    with SQLiteEventStore(tmp_path/'pause.sqlite') as db:
        clock, _ = seed(db, **setup)
        db.append(WORLD, 'target', db.load(WORLD).revision, [event(
            'NPCNavigationTargetSet', {'npc_id': 'worker-0', 'target': 'market'}, 'worker-0')],
            movement_authorized=True)
        before = db.load(WORLD)
        assert continue_known_market_target(before, 'worker-0') is None
        assert db.verify(WORLD).to_dict() == before.to_dict()
        assert before.navigation['worker-0']['target'] == 'market'
        clock.close_session(WORLD)


def test_actual_rest_pauses_and_then_resumes_recorded_destination(tmp_path):
    from carlos_sim.actions import DURATIONS
    with SQLiteEventStore(tmp_path/'actual-rest.sqlite') as db:
        clock, engine = seed(db, fatigue=75)
        db.append(WORLD, 'target', db.load(WORLD).revision, [event(
            'NPCNavigationTargetSet', {'npc_id': 'worker-0', 'target': 'market'}, 'worker-0')],
            movement_authorized=True)
        paused = advance(db, engine, 1)
        assert paused.navigation['worker-0']['target'] == 'market'
        assert paused.entities['worker-0']['location_id'] == 'work-0'
        assert any(a['npc_id'] == 'worker-0' and a['action'] == 'rest'
                   and a['status'] == 'running' for a in paused.actions.values())
        final = advance(db, engine, DURATIONS['rest'] + 40)
        reached = [json.loads(row[0]) for row in db.db.execute(
            "SELECT payload FROM events WHERE json_extract(payload,'$.event_type')='NPCNavigationTargetReached'")]
        assert any(e['actor_id'] == 'worker-0' and e['data']['target'] == 'market'
                   and e['time'] >= DURATIONS['rest'] + 10 for e in reached)
        assert db.verify(WORLD).to_dict() == final.to_dict()
        clock.close_session(WORLD)
