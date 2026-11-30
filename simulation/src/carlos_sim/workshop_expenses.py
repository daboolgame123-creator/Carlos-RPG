"""Signed input expenses: real purchase + local delivery, then funded repayment.

An unpaid expense is an actual delivered cost, never spendable credit. Receipt
attachments preserve quantity, custody and cash proofs without reusing wages.
"""
from .domain import DomainEvent, _thaw
from .market import MONEY, MAX_AMOUNT, MAX_PRICE, FORBIDDEN, _present, reserved_trade_units
from .production import recipe_inputs, MAX_BATCH


def known(n):
    return type(n) is int and 0 <= n <= MAX_AMOUNT


def valid_terms(recipe):
    terms = recipe.get('input_expenses')
    if (type(terms) is not dict or set(terms) != {'worker_ids', 'unit_price_limits'}
            or 'player_worker_id' in recipe):
        return False
    workers, limits = terms['worker_ids'], terms['unit_price_limits']
    if (type(workers) is not list or not 1 <= len(workers) <= MAX_BATCH
            or any(type(w) is not str or not w for w in workers)
            or workers != sorted(set(workers)) or type(limits) is not dict
            or set(limits) != {item for item, _ in recipe_inputs(recipe)}):
        return False
    return all(item != MONEY and item not in FORBIDDEN
               and type(price) is int and 1 <= price <= MAX_PRICE
               for item, price in limits.items())


def validate_contract(state, recipe):
    if not valid_terms(recipe):
        raise ValueError('invalid signed workshop expense terms')
    for who in recipe['input_expenses']['worker_ids']:
        if (who not in state['npcs'] or who in state['supply_circuits']
                or state['npcs'][who]['role'] != recipe['role']
                or state['npc_routines'].get(who, {}).get('workplace_id') != recipe['site_id']
                or not known(state['resources'].get(who, {}).get(MONEY))
                or not known(state['resources'].get(recipe['site_id'], {}).get(MONEY))):
            raise ValueError('expenses require an assigned NPC employee and separate real cash slots')


def configure_agreement(state, event, *, bootstrap):
    p = _thaw(event.data)
    if (not bootstrap or state['time'] != 0 or event.actor_id is not None
            or set(p) != {'recipe_id', 'worker_ids', 'unit_price_limits'}
            or type(p['recipe_id']) is not str):
        raise ValueError('expense agreement requires trusted time-zero signature')
    recipe = state['production_recipes'].get(p['recipe_id'])
    if recipe is None or 'input_expenses' in recipe:
        raise ValueError('expense agreement needs an existing unsigned NPC recipe')
    recipe['input_expenses'] = {'worker_ids': p['worker_ids'], 'unit_price_limits': p['unit_price_limits']}
    validate_contract(state, recipe)


def participates(recipe, who):
    terms = recipe.get('input_expenses')
    return terms is not None and who in terms['worker_ids']


def approved_price(recipe, who, item, price):
    return (not participates(recipe, who)
            or (item in recipe['input_expenses']['unit_price_limits']
                and price <= recipe['input_expenses']['unit_price_limits'][item]))


def delivered_quantity(receipt):
    return sum(d['quantity'] for d in receipt.get('workshop_expense', {}).get('deliveries', ()))


def covered_quantity(receipt):
    payments = receipt.get('workshop_expense', {}).get('payments', ())
    return payments[-1]['quantity_covered'] if payments else 0


def outstanding(receipt):
    return (delivered_quantity(receipt)-covered_quantity(receipt))*receipt['unit_price']


def eligible_receipt(recipe, who, trade):
    return (participates(recipe, who) and trade['buyer_id'] == who
            and trade['payment_resource'] == MONEY and trade['site_id'] != recipe['site_id']
            and trade['stock_owner_id'] != recipe['site_id']
            and trade['resource'] in recipe['input_expenses']['unit_price_limits']
            and approved_price(recipe, who, trade['resource'], trade['unit_price']))


def deliver_expense(state, event, *, authorized):
    p = event.data
    if (not authorized or set(p) != {'recipe_id', 'trade_id', 'quantity'}
            or type(p['recipe_id']) is not str or type(p['trade_id']) is not str
            or type(p['quantity']) is not int or not 1 <= p['quantity'] <= MAX_BATCH):
        raise ValueError('expense delivery requires exact trusted purchase terms')
    recipe = state['production_recipes'].get(p['recipe_id'])
    trade = state['market_trades'].get(p['trade_id'])
    who = event.actor_id
    if recipe is None or trade is None or not eligible_receipt(recipe, who, trade):
        raise ValueError('expense delivery requires this employee\'s approved real purchase')
    claim = trade.get('workshop_expense')
    if claim is not None and claim['recipe_id'] != p['recipe_id']:
        raise ValueError('one purchase receipt cannot charge two workshops/recipes')
    if delivered_quantity(trade)+p['quantity'] > trade['quantity']:
        raise ValueError('purchase receipt already delivered or quantity exceeded')
    site, item, quantity = recipe['site_id'], trade['resource'], p['quantity']
    before_worker = state['resources'].get(who, {}).get(item)
    before_site = state['resources'].get(site, {}).get(item)
    from .workshop_transfers import deposit_workshop_material
    deposit_workshop_material(state, DomainEvent('WorkshopMaterialDeposited', who,
        event.cause, event.time, {'site_id': site, 'resource': item, 'quantity': quantity}), authorized=True)
    if claim is None:
        claim = trade['workshop_expense'] = {'recipe_id': p['recipe_id'], 'deliveries': [], 'payments': []}
    claim['deliveries'].append({'at': state['time'], 'quantity': quantity,
        'worker_before': before_worker, 'worker_after': state['resources'][who][item],
        'site_before': before_site, 'site_after': state['resources'][site][item]})


def available_cash(state, site):
    """Preserve actual outstanding/running wages and third-party cargo cash."""
    cash = state['resources'].get(site, {}).get(MONEY)
    if not known(cash):
        return 0
    wages = sum(state['production_recipes'][j['recipe_id']].get('wage_coin', 0)
                for j in state['production_jobs'].values()
                if j['site_id'] == site and 'work_wage' not in j)
    return max(0, cash-reserved_trade_units(state['supply_circuits'], site, MONEY)-wages)


def payable(state, trade):
    claim = trade.get('workshop_expense')
    if claim is None or outstanding(trade) < 1:
        return False
    recipe = state['production_recipes'][claim['recipe_id']]
    who, site = trade['buyer_id'], recipe['site_id']
    cash = state['resources'].get(who, {}).get(MONEY)
    return (_present(state, who, site) and known(cash)
            and cash+outstanding(trade) <= MAX_AMOUNT
            and available_cash(state, site) >= outstanding(trade))


def pay_expense(state, event, *, authorized):
    p = event.data
    if (not authorized or event.actor_id is not None
            or set(p) != {'trade_id', 'amount'} or type(p['trade_id']) is not str
            or type(p['amount']) is not int):
        raise ValueError('expense payout requires unimpersonated trusted exact receipt')
    trade = state['market_trades'].get(p['trade_id'])
    if trade is None or not payable(state, trade) or p['amount'] != outstanding(trade):
        raise ValueError('expense payout requires delivered unpaid cost and actual unreserved local cash')
    claim = trade['workshop_expense']
    site = state['production_recipes'][claim['recipe_id']]['site_id']
    who, amount = trade['buyer_id'], p['amount']
    payer, receiver = state['resources'][site][MONEY], state['resources'][who][MONEY]
    state['resources'][site][MONEY] -= amount
    state['resources'][who][MONEY] += amount
    claim['payments'].append({'at': state['time'], 'quantity_covered': delivered_quantity(trade),
        'amount': amount, 'site_before': payer, 'site_after': payer-amount,
        'worker_before': receiver, 'worker_after': receiver+amount})


def validate_receipt(state, trade):
    claim = trade['workshop_expense']
    if (type(claim) is not dict or set(claim) != {'recipe_id', 'deliveries', 'payments'}
            or type(claim['recipe_id']) is not str):
        raise ValueError('invalid expense receipt attachment')
    recipe = state['production_recipes'].get(claim['recipe_id'])
    if recipe is None or not eligible_receipt(recipe, trade['buyer_id'], trade):
        raise ValueError('expense receipt lacks an authorized purchase contract')
    deliveries, payments = claim['deliveries'], claim['payments']
    if (type(deliveries) is not list or not 1 <= len(deliveries) <= trade['quantity']
            or type(payments) is not list or len(payments) > len(deliveries)):
        raise ValueError('unbounded expense receipt history')
    prefix, total, last = {}, 0, trade['executed_at']
    balances = {'site_before','site_after','worker_before','worker_after'}
    for d in deliveries:
        if (type(d) is not dict or set(d) != balances | {'at','quantity'}
                or type(d['at']) is not int or not last <= d['at'] <= state['time']
                or type(d['quantity']) is not int or not 1 <= d['quantity'] <= MAX_BATCH
                or any(not known(d[k]) for k in balances)
                or d['worker_before']-d['worker_after'] != d['quantity']
                or d['site_after']-d['site_before'] != d['quantity']):
            raise ValueError('expense delivery must conserve actual physical inputs')
        total += d['quantity']; last = d['at']; prefix[total] = last
    if total > trade['quantity']:
        raise ValueError('expense deliveries exceed actual purchase')
    covered, last = 0, trade['executed_at']
    for p in payments:
        if (type(p) is not dict or set(p) != balances | {'at','amount','quantity_covered'}
                or type(p['at']) is not int or not last <= p['at'] <= state['time']
                or type(p['quantity_covered']) is not int or p['quantity_covered'] not in prefix
                or p['quantity_covered'] <= covered or p['at'] < prefix[p['quantity_covered']]
                or type(p['amount']) is not int
                or p['amount'] != (p['quantity_covered']-covered)*trade['unit_price']
                or any(not known(p[k]) for k in balances)
                or p['site_before']-p['site_after'] != p['amount']
                or p['worker_after']-p['worker_before'] != p['amount']):
            raise ValueError('expense cash receipt must repay delivered cost exactly once')
        covered, last = p['quantity_covered'], p['at']


def choose_delivery(state, who, site, item, amount):
    """Return (participates, proposal), so an unpaid expense isn't auto-donated."""
    recipes = [(rid, r) for rid, r in sorted(state.production_recipes.items())
               if r['site_id'] == site and participates(r, who)
               and item in r['input_expenses']['unit_price_limits']]
    for rid, recipe in recipes:
        for tid, trade in sorted(state.market_trades.items(), key=lambda p:(p[1]['executed_at'],p[0])):
            if (not eligible_receipt(recipe, who, trade) or trade['resource'] != item
                    or ('workshop_expense' in trade and trade['workshop_expense']['recipe_id'] != rid)):
                continue
            remaining = trade['quantity']-delivered_quantity(trade)
            if remaining > 0:
                return True, {'recipe_id': rid, 'trade_id': tid, 'quantity': min(amount,remaining)}
    return bool(recipes), None


def choose_payment(state):
    """Oldest payable delivery, recalculated after each atomic payment."""
    pending = sorted((t['workshop_expense']['deliveries'][0]['at'], tid)
                     for tid,t in state.market_trades.items()
                     if 'workshop_expense' in t and outstanding(t) > 0)
    if not pending:
        return None
    raw = state.to_dict()
    for _, tid in pending:
        trade = raw['market_trades'][tid]
        if payable(raw, trade):
            return {'trade_id': tid, 'amount': outstanding(trade)}
    return None
