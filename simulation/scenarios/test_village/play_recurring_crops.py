"""Ain Safa: a disposable playable eight-NPC water/crop/bread world.

From simulation/: PYTHONPATH=src python scenarios/test_village/play_recurring_crops.py
Opening31 copper is this independent world's finite genesis, never a transfer
from the26-NPC village. Water access is the explicit owner-approved well rule.
"""
from pathlib import Path
from tempfile import TemporaryDirectory

from carlos_sim import DomainEvent, SQLiteEventStore, TimeEngine, LivingWorldEngine, PlayerGateway

WORLD = 'ain-safa-recurring'
FIELD, WELL, BAKERY, HOME = 'rawda_field', 'ain_safa', 'tannur_safa', 'safa_courtyard'
FARMER, BAKER, PLAYER = 'amina', 'suhail', 'carlos'
BUYERS = ('dalia', 'kamel', 'sahar', 'faris', 'zainab', 'tariq')
COPPER = 31


def engine(db, clock, *, recurring=True):
    return LivingWorldEngine(db, clock, max_events_per_advance=5000,
        decision_cooldown=60, navigation_enabled=True, routines_enabled=True,
        survival_enabled=True, consumption_enabled=True, economic_enabled=True,
        agriculture_enabled=True, recurring_crops_enabled=recurring,
        multi_professional_markets_enabled=True, compound_procurement_enabled=True,
        grain_material_procurement_enabled=True, professional_full_life_enabled=True)


def create_session(db, clock, *, recurring=True, unlimited=True, water=0,
                   field_cash=6, bakery_cash=3, baker_cash=8, expenses=False):
    if type(recurring) is not bool or type(unlimited) is not bool or type(expenses) is not bool:
        raise ValueError('world options require trusted booleans')
    for amount in (water, field_cash, bakery_cash, baker_cash):
        if type(amount) is not int or not 0 <= amount <= 100:
            raise ValueError('opening stock must be a bounded integer')
    db.create_world(WORLD)
    events = []
    def add(kind, data, actor=None):
        events.append(DomainEvent(kind, actor, 'trusted isolated Ain Safa opening contract', 0, data))
    for loc, name in ((FIELD, 'حقل الروضة'), (WELL, 'بئر عين الصفا'),
                      (BAKERY, 'تنور الصفا'), (HOME, 'باحة الصفا')):
        add('LocationCreated', {'id': loc, 'name': name})
    for ident, a, b, seconds in (('well-field', WELL, FIELD, 10),
                                ('field-tannur', FIELD, BAKERY, 30),
                                ('tannur-court', BAKERY, HOME, 15)):
        add('RouteCreated', {'id': ident, 'a': a, 'b': b, 'seconds': seconds})
    names = {FARMER: 'أمينة', BAKER: 'سهيل', 'dalia': 'داليا', 'kamel': 'كامل',
             'sahar': 'سحر', 'faris': 'فارس', 'zainab': 'زينب', 'tariq': 'طارق', PLAYER: 'كارلوس'}
    for who in (FARMER, BAKER, *BUYERS, PLAYER):
        location = FIELD if who == FARMER else HOME if who == PLAYER else BAKERY
        add('EntityCreated', {'id': who, 'name': names[who],
            'controller': 'player' if who == PLAYER else 'npc', 'location_id': location})
        if who != PLAYER:
            add('NPCConfigured', {'npc_id': who,
                'role': 'farmer' if who == FARMER else 'baker' if who == BAKER else 'merchant',
                'needs': {'hunger': 0 if who in (FARMER, BAKER) else 70, 'fatigue': 0, 'safety': 0},
                'goals': {'earn': 0, 'explore': 0, 'survive': 50}})
    for who, place, start in ((FARMER, FIELD, 0), (BAKER, BAKERY, 900)):
        add('NPCRoutineConfigured', {'npc_id': who, 'home_id': HOME,
            'workplace_id': place, 'work_start': start, 'work_end': 20000})
    stocks = {FIELD: {'seed': 1, 'water': 0, 'crop_seeded': 0, 'crop_ready': 0,
                     'hoe': 1, 'sickle': 1, 'grain': 0, 'coin_copper': field_cash},
              WELL: {'water': water, 'well': 1},
              BAKERY: {'grain': 0, 'food': 0, 'oven': 1, 'coin_copper': bakery_cash}}
    for who in (FARMER, BAKER, *BUYERS, PLAYER):
        stocks[who] = {'coin_copper': 0 if who == FARMER else baker_cash if who == BAKER else 2,
                       'food': 2 if who in (FARMER, BAKER) else 0,
                       'labor_units': 0, 'investigation_attempts': 0}
    stocks[FARMER]['water'] = 0
    stocks[BAKER]['grain'] = 0
    for owner, resources in stocks.items():
        for resource, amount in resources.items():
            add('ResourceChanged', {'owner_id': owner, 'resource': resource,
                'previous': None, 'current': amount, 'source': 'initialization'})
    for site, who in ((FIELD, FARMER), (BAKERY, BAKER)):
        add('MarketStallConfigured', {'site_id': site, 'keeper_id': who})
    for ident, site, role, item, output, tool, quantity, duration in (
        ('amina-plant', FIELD, 'farmer', 'seed', 'crop_seeded', 'hoe', 1, 60),
        ('amina-harvest', FIELD, 'farmer', 'crop_ready', 'grain', 'sickle', 3, 60),
        ('suhail-bread', BAKERY, 'baker', 'grain', 'food', 'oven', 2, 90)):
        add('ProductionRecipeConfigured', {'id': ident, 'site_id': site, 'role': role,
            'input_resource': item, 'input_amount': 1, 'output_resource': output,
            'output_amount': quantity, 'tool_resource': tool,
            'duration_seconds': duration, 'wage_coin': 1})
    add('FarmPlotConfigured', {'site_id': FIELD, 'growth_seconds': 600, 'capacity': 1})
    if not unlimited:
        add('WaterSourceConfigured', {'site_id': WELL, 'capacity': max(1, water)})
    add('FarmWaterAccessConfigured', {'site_id': FIELD, 'worker_id': FARMER,
        'source_id': WELL, 'unlimited': unlimited})
    if expenses:
        from play_village_workshop_expenses_genesis import prepare_workshop_expenses_genesis
        prepare_workshop_expenses_genesis(events)
    db.append(WORLD, 'ain-safa-genesis', 0, events, bootstrap=True)
    clock.open_session(WORLD)
    return PlayerGateway(db, clock, world_id=WORLD, player_id=PLAYER,
                         engine=engine(db, clock, recurring=recurring))


def main():
    from play_village_local import execute, HELP
    import argparse
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--workshop-expenses', action='store_true')
    args = parser.parse_args()
    with TemporaryDirectory(prefix='carlos-ain-safa-') as folder:
        with SQLiteEventStore(Path(folder)/'world.sqlite') as db:
            clock = TimeEngine(db)
            gateway = create_session(db, clock, expenses=args.workshop_expenses)
            print('عين الصفا — عالم تجريبي مستقل؛ كارلوس يختار أفعاله.\n' + HELP)
            try:
                serial = 0
                while True:
                    try:
                        line = input('كارلوس> ')
                    except EOFError:
                        break
                    serial += 1
                    result = execute(gateway, line, serial)
                    if result == 'quit':
                        break
                    print(result)
            finally:
                clock.close_session(WORLD)


if __name__ == '__main__':
    main()
