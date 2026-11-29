"""02B: pay real staple-chain workers using goods from completed services.

Same 01Z population and opening resource allocation. A distinct opt-in
scenario, not a handout, a price change or a claim of long-term viability.
"""
from dataclasses import replace

from play_village_abundant_well_genesis import prepare_career_abundant_well_genesis
from play_village_aquifer_genesis import AQUIFER_COPPER
from play_village_economic_genesis import CASH

BAKER = 'basim'
MERCHANT = 'salma'
COURIER = 'huda'
BAKER_RECIPE = 'grain-to-bread'
FREIGHT_INTERVAL = 12 * 3600


def prepare_career_earned_provisions_genesis(events):
    result = list(events)
    prepare_career_abundant_well_genesis(result)
    cause = 'trusted opt-in 02B prospective earned food payroll'
    template = next(e for e in result if e.event_type == 'LocationCreated')
    i, = [i for i, e in enumerate(result) if e.event_type == 'ProductionRecipeConfigured'
          and e.data['id'] == BAKER_RECIPE]
    old = result[i]
    if (old.data['site_id'] != 'bakery' or old.data['role'] != 'baker'
            or old.data['input_resource'] != 'grain' or old.data['output_resource'] != 'food'
            or 'wage_coin' in old.data or 'wage_food' in old.data
            or 'player_worker_id' in old.data):
        raise ValueError('expected original unpaid NPC bakery recipe')
    result[i] = replace(old, cause=cause, data={**old.data, 'wage_food': 1})
    # Contracts do not credit stock at signing. Both require authenticated
    # real deliveries / real customer purchases before local settlement.
    result.append(replace(template, event_type='MarketStewardFoodContractSigned',
        cause=cause, data={'site_id': 'market', 'keeper_id': MERCHANT,
                          'sales_per_wage': 2}))
    result.append(replace(template, event_type='RecurringFreightWageSigned',
        cause=cause, data={'courier_id': COURIER, 'site_id': 'market',
                          'resource': 'food', 'interval_seconds': FREIGHT_INTERVAL}))
    if sum(e.data['current'] for e in result if e.event_type == 'ResourceChanged'
           and e.data['resource'] == CASH) != AQUIFER_COPPER:
        raise ValueError('earned provisions must not create money')
    events[:] = result
