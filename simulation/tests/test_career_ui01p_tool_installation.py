"""01P-A: genuine tool manufacture, local sale, assembly and crop growth."""
from __future__ import annotations

import itertools
import json

import pytest

from carlos_sim import DomainEvent, LivingWorldEngine, PlayerGateway, SQLiteEventStore, TimeEngine
from carlos_sim.store import InvalidEvent

WORLD = 'world01p-installed-hoe'
PLAYER = 'carlos'
FIELD = 'ridge_field'
SHOP = 'ridge_tools'
HOME = 'ridge_home'
MAKER = 'nader'
KIT = 'hoe_kit'
KIT_RECIPE = 'make-hoe-kit'
INSTALL_RECIPE = 'install-hoe'
PLANT_RECIPE = 'plant-with-hoe'
HARVEST_RECIPE = 'harvest-with-sickle'
TOTAL_COPPER = 6
GROWTH_SECONDS = 600


def seed(db):
    db.create_world(WORLD)
    events = []

    def add(kind, data):
        events.append(DomainEvent(kind, None, '01P-A bounded disposable fixture', 0, data))

    for site in (HOME, FIELD, SHOP):
        add('LocationCreated', {'id': site, 'name': site})
    add('RouteCreated', {'id': 'field-tools', 'a': FIELD, 'b': SHOP, 'seconds': 120})
    add('RouteCreated', {'id': 'home-field', 'a': HOME, 'b': FIELD, 'seconds': 60})
    add('EntityCreated', {'id': PLAYER, 'name': 'Carlos', 'controller': 'player', 'location_id': FIELD})
    add('EntityCreated', {'id': MAKER, 'name': 'Nader', 'controller': 'npc', 'location_id': SHOP})
    add('NPCConfigured', {'npc_id': MAKER, 'role': 'toolmaker',
        'needs': {'hunger': 10, 'fatigue': 0, 'safety': 0},
        'goals': {'earn': 40, 'explore': 10, 'survive': 30}})
    for owner, stocks in (
        (PLAYER, {'coin_copper': 2, KIT: 0}),
        (MAKER, {'coin_copper': 0, 'food': 2, 'labor_units': 0,
                 'investigation_attempts': 0, 'plank': 0, 'iron_fitting': 0}),
        (SHOP, {'coin_copper': 1, 'plank': 1, 'iron_fitting': 1,
                KIT: 0, 'workbench': 1}),
        (FIELD, {'coin_copper': 3, KIT: 0, 'hoe': 0, 'workbench': 1,
                 'seed': 1, 'water': 1, 'crop_seeded': 0, 'crop_ready': 0,
                 'sickle': 1, 'grain': 0}),
    ):
        for resource, quantity in stocks.items():
            add('ResourceChanged', {'owner_id': owner, 'resource': resource,
                'previous': None, 'current': quantity, 'source': 'initialization'})
    add('NPCRoutineConfigured', {'npc_id': MAKER, 'home_id': HOME, 'workplace_id': SHOP,
                                'work_start': 0, 'work_end': 20000})
    add('MarketStallConfigured', {'site_id': SHOP, 'keeper_id': MAKER})
    add('ProductionRecipeConfigured', {
        'id': KIT_RECIPE, 'site_id': SHOP, 'role': 'toolmaker',
        'inputs': [{'resource': 'plank', 'amount': 1}, {'resource': 'iron_fitting', 'amount': 1}],
        'output_resource': KIT, 'output_amount': 1, 'tool_resource': 'workbench',
        'duration_seconds': 90, 'wage_coin': 1,
    })
    for ident, item, output, tool, quantity in (
        (INSTALL_RECIPE, KIT, 'hoe', 'workbench', 1),
        (PLANT_RECIPE, 'seed', 'crop_seeded', 'hoe', 1),
        (HARVEST_RECIPE, 'crop_ready', 'grain', 'sickle', 3),
    ):
        add('ProductionRecipeConfigured', {
            'id': ident, 'site_id': FIELD, 'role': 'farmer',
            'input_resource': item, 'input_amount': 1,
            'output_resource': output, 'output_amount': quantity, 'tool_resource': tool,
            'duration_seconds': 60, 'wage_coin': 1, 'player_worker_id': PLAYER,
        })
    add('FarmPlotConfigured', {'site_id': FIELD, 'growth_seconds': GROWTH_SECONDS, 'capacity': 1})
    db.append(WORLD, 'bootstrap', 0, events, bootstrap=True)


def rows(db):
    return tuple(db.db.execute(
        'SELECT seq, command_id, payload, hash FROM events WHERE world_id=? ORDER BY seq',
        (WORLD,)))


@pytest.mark.parametrize('full_life', [False, True], ids=['economy', 'full-life'])
def test_tool_sale_physical_installation_enables_farming(tmp_path, full_life):
    path = tmp_path / 'tool-install.sqlite'
    with SQLiteEventStore(path) as db:
        seed(db)
        clock = TimeEngine(db)
        clock.open_session(WORLD)
        gateway = PlayerGateway(db, clock, world_id=WORLD, player_id=PLAYER,
            engine=LivingWorldEngine(db, clock, max_events_per_advance=5000,
                economic_enabled=True, agriculture_enabled=True,
                economy_only_enabled=not full_life, navigation_enabled=True, routines_enabled=True,
                multi_professional_markets_enabled=True, compound_procurement_enabled=True,
                consumption_enabled=full_life, survival_enabled=full_life, supply_enabled=full_life,
                professional_full_life_enabled=full_life))
        sequence = itertools.count()

        def read():
            s = db.load(WORLD)
            assert sum(v.get('coin_copper', 0) for v in s.resources.values()) == TOTAL_COPPER
            return s

        def call(method, *args):
            result = method(*args, command_id='action-' + str(next(sequence)), expected_revision=read().revision)
            return result, read()

        def refuse(method, *args):
            before = rows(db)
            with pytest.raises((InvalidEvent, ValueError, PermissionError)):
                call(method, *args)
            assert rows(db) == before

        def work(recipe, output_amount):
            before = read()
            _, started = call(gateway.work, recipe)
            job_id, = [k for k, j in started.production_jobs.items()
                        if k not in before.production_jobs and j['npc_id'] == PLAYER]
            _, early = call(gateway.wait, 59)
            assert early.production_jobs[job_id]['status'] == 'running'
            assert 'work_wage' not in early.production_jobs[job_id]
            assert early.resources[PLAYER]['coin_copper'] == before.resources[PLAYER]['coin_copper']
            _, done = call(gateway.wait, 1)
            job = done.production_jobs[job_id]
            assert job['status'] == 'completed'
            assert job['output_after'] - job['output_before'] == output_amount
            assert job['work_wage']['amount'] == 1
            assert done.resources[PLAYER]['coin_copper'] == before.resources[PLAYER]['coin_copper'] + 1
            return done, job

        try:
            opening = db.verify(WORLD)
            assert opening.resources[FIELD]['hoe'] == opening.resources[SHOP][KIT] == 0
            assert not opening.market_offers
            refuse(gateway.work, PLANT_RECIPE)
            refuse(gateway.work, INSTALL_RECIPE)
            refuse(gateway.deposit_material, INSTALL_RECIPE, KIT, 1)
            call(gateway.move, 'field-tools')
            assert gateway.inspect().status == 'traveling'
            _, early = call(gateway.wait, 89)
            assert early.resources[SHOP][KIT] == 0
            assert not gateway.offers().details['offers']
            _, produced = call(gateway.wait, 31)
            assert produced.entities[PLAYER]['location_id'] == SHOP
            maker_job, = [j for j in produced.production_jobs.values() if j['npc_id'] == MAKER]
            assert maker_job['recipe_id'] == KIT_RECIPE and maker_job['status'] == 'completed'
            assert maker_job['output_after'] - maker_job['output_before'] == 1
            assert maker_job['work_wage']['amount'] == 1
            assert produced.resources[SHOP]['plank'] == produced.resources[SHOP]['iron_fitting'] == 0
            assert produced.resources[SHOP][KIT] == 1
            quote, = [o for o in gateway.offers().details['offers'] if o['resource'] == KIT]
            assert quote['seller_id'] == MAKER and quote['unit_price'] == 2
            refuse(gateway.buy, quote['offer_id'], 2, 2)
            _, bought = call(gateway.buy, quote['offer_id'], 1, 2)
            assert bought.resources[PLAYER][KIT] == 1
            assert bought.resources[SHOP][KIT] == 0
            assert bought.resources[PLAYER]['coin_copper'] == 0
            assert bought.resources[SHOP]['coin_copper'] == 2
            refuse(gateway.deposit_material, INSTALL_RECIPE, KIT, 1)
            call(gateway.move, 'field-tools')
            refuse(gateway.deposit_material, INSTALL_RECIPE, KIT, 1)
            _, returned = call(gateway.wait, 120)
            assert returned.entities[PLAYER]['location_id'] == FIELD
            assert returned.resources[FIELD]['hoe'] == returned.resources[FIELD][KIT] == 0
            refuse(gateway.work, PLANT_RECIPE)
            refuse(gateway.deposit_material, INSTALL_RECIPE, KIT, 2)
            _, deposited = call(gateway.deposit_material, INSTALL_RECIPE, KIT, 1)
            assert deposited.resources[PLAYER][KIT] == 0
            assert deposited.resources[FIELD][KIT] == 1
            assert deposited.resources[FIELD]['hoe'] == 0
            refuse(gateway.work, PLANT_RECIPE)
            installed, install_job = work(INSTALL_RECIPE, 1)
            assert installed.resources[FIELD]['hoe'] == 1
            assert installed.resources[FIELD][KIT] == 0
            refuse(gateway.work, INSTALL_RECIPE)
            refuse(gateway.deposit_material, PLANT_RECIPE, 'hoe', 1)
            planted, plant_job = work(PLANT_RECIPE, 1)
            assert planted.resources[FIELD]['hoe'] == 1
            assert planted.resources[FIELD]['water'] == 0
            assert planted.farm_plots[FIELD]['status'] == 'growing'
            refuse(gateway.work, HARVEST_RECIPE)
            _, mature = call(gateway.wait, GROWTH_SECONDS)
            assert mature.farm_plots[FIELD]['matured'] == 1
            assert mature.resources[FIELD]['crop_ready'] == 1
            final, harvest_job = work(HARVEST_RECIPE, 3)
            assert final.resources[FIELD]['grain'] == 3
            assert final.resources[FIELD]['hoe'] == 1
            assert final.resources[FIELD]['coin_copper'] == 0
            assert final.resources[PLAYER]['coin_copper'] == 3
            assert install_job['finished_at'] <= plant_job['started_at'] < harvest_job['started_at']
            assert len(final.market_trades) == 1
            trade, = final.market_trades.values()
            assert (trade['buyer_id'], trade['seller_id'], trade['resource'], trade['quantity'],
                    trade['total_paid']) == (PLAYER, MAKER, KIT, 1, 2)
            assert maker_job['finished_at'] <= trade['executed_at'] < install_job['started_at']
            saved = rows(db)
            events = [json.loads(row[2]) for row in saved]
            deposits = [e for e in events if e['event_type'] == 'WorkshopMaterialDeposited']
            assert len(deposits) == 1 and deposits[0]['data'] == {'site_id': FIELD, 'resource': KIT, 'quantity': 1}
            assert db.verify(WORLD).to_dict() == final.to_dict()
            db.snapshot(WORLD)
            assert db.db.execute('PRAGMA integrity_check').fetchone() == ('ok',)
        finally:
            clock.close_session(WORLD)
    with SQLiteEventStore(path) as reopened:
        assert reopened.verify(WORLD).to_dict() == final.to_dict()
        assert rows(reopened) == saved
