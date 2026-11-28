"""CAREER-UI-01F: reconstructed optional time-zero economy candidate.

This is not the unavailable original prep ZIP. No runtime allocations, rule
changes, autonomous NPC overrides or default-profile changes. The candidate
must be integrated and tested before it can be advertised as playable.
"""
from dataclasses import replace

from play_village_career_genesis import (
    CAREER_RECIPE, prepare_career_bakery_genesis,
)

CASH = 'coin_copper'
BUYERS = ('adel', 'omar', 'layla')
OPENING_COPPER = 12
GRAIN_PRICE = 1
COURIER_PERIOD = 1800


def prepare_career_economy_genesis(events):
    """Apply only to fresh playable village genesis; preserve 01C separately.

    Start from 01C's proven validation on a copy. Keep twelve opening
    copper and two ovens, with a finite six-grain opening warehouse. Existing market price
    and engine rules are unchanged. Each player job converts one grain to
    two food and earns two copper. The 1800-second courier period is the
    bounded 01D/E experimental setting, not a production balance decision.
    """
    result = list(events)
    prepare_career_bakery_genesis(result)
    cause = 'trusted opt-in 01F opening allocation'

    def unique(kind, predicate):
        matches = [i for i, e in enumerate(result)
                   if e.event_type == kind and predicate(e.data)]
        if len(matches) != 1:
            raise ValueError('unexpected 01F genesis shape')
        return matches[0]

    def stock(owner, resource, expected, amount):
        i = unique('ResourceChanged', lambda d:
                   d['owner_id'] == owner and d['resource'] == resource)
        e = result[i]
        d = e.data
        if (d['previous'] is not None or d['current'] != expected
                or d['source'] != 'initialization'):
            raise ValueError('unexpected 01F opening stock')
        result[i] = replace(e, cause=cause, data={**d, 'current': amount})
        return e

    def add_cash(template, owner, amount):
        if any(e.event_type == 'ResourceChanged'
               and e.data['owner_id'] == owner
               and e.data['resource'] == CASH for e in result):
            raise ValueError('unexpected pre-existing 01F wallet')
        # Match 01E: initialize all currency owners before signing.
        circuit_index = unique('SupplyCircuitConfigured', lambda d: d['courier_id'] == 'huda')
        result.insert(circuit_index, replace(template, cause=cause, data={
            'owner_id': owner, 'resource': CASH, 'previous': None,
            'current': amount, 'source': 'initialization',
        }))

    cash = stock('carlos', CASH, 6, 4)
    stock('bakery', CASH, 4, 2)
    stock('adel', CASH, 2, 2)
    stock('bakery', 'grain', 4, 5)
    stock('farm', 'grain', 0, 1)
    stock('bakery', 'oven', 2, 2)
    stock('bakery', 'food', 0, 0)
    for owner, amount in (('omar', 2), ('layla', 2), ('farm', 0), ('huda', 0)):
        add_cash(cash, owner, amount)

    # Use the standard playable opening (two personal loaves each and two
    # market loaves) as the checked input. The economic trial explicitly
    # removes only the opening food that would mask demand or sale provenance.
    stock('market', 'food', 2, 0)
    for buyer in BUYERS:
        stock(buyer, 'food', 2, 0)
        i = unique('NPCConfigured', lambda d: d['npc_id'] == buyer)
        e = result[i]
        result[i] = replace(e, cause=cause, data={
            **e.data, 'needs': {**e.data['needs'], 'hunger': 80},
        })

    recipe_i = unique('ProductionRecipeConfigured', lambda d: d['id'] == CAREER_RECIPE)
    e = result[recipe_i]
    if e.data['input_amount'] != 1 or e.data['output_amount'] != 1 or e.data['wage_coin'] != 2:
        raise ValueError('unexpected 01F player recipe')
    result[recipe_i] = replace(e, cause=cause, data={**e.data, 'output_amount': 2})

    # 01C appends its bakery wallet after the original supply circuit.
    # The cash-return reducer validates every depot *at circuit creation*,
    # so relocate that existing initialization (never duplicate the balance).
    bakery_cash_i = unique('ResourceChanged', lambda d:
                           d['owner_id'] == 'bakery' and d['resource'] == CASH)
    circuit_i = unique('SupplyCircuitConfigured', lambda d: d['courier_id'] == 'huda')
    if bakery_cash_i > circuit_i:
        bakery_cash = result.pop(bakery_cash_i)
        result.insert(circuit_i, bakery_cash)
    circuit_i = unique('SupplyCircuitConfigured', lambda d: d['courier_id'] == 'huda')
    for owner in ('farm', 'bakery', 'market', 'huda'):
        wallet_i = unique('ResourceChanged', lambda d:
                          d['owner_id'] == owner and d['resource'] == CASH)
        if wallet_i >= circuit_i:
            raise ValueError('cash depots must be initialized before the courier circuit')
    circuit = result[circuit_i]
    if any(e.event_type == 'GrainPurchaseSigned' for e in result):
        raise ValueError('unexpected opening grain purchase')
    result[circuit_i] = replace(circuit, cause=cause, data={
        **circuit.data, 'period_seconds': COURIER_PERIOD,
    })
    result.insert(circuit_i + 1, replace(circuit, event_type='GrainPurchaseSigned',
        cause=cause, data={'courier_id': 'huda', 'unit_price': GRAIN_PRICE}))

    if sum(e.data['current'] for e in result
           if e.event_type == 'ResourceChanged' and e.data['resource'] == CASH) != OPENING_COPPER:
        raise ValueError('01F opening copper must remain conserved')
    events[:] = result
