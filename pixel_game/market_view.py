"""Local market presentation and rejection codes for the pixel adapter."""


class MarketCommandError(ValueError):
    def __init__(self, code, status=409, *, message=None):
        super().__init__(message or code)
        self.code = code
        self.status = status


def unavailable_offers(state, site, people, quotes):
    """Only public local listings, grouped by visible seller and commodity."""
    from carlos_sim.market import MONEY, _seller_present

    visible = {person['id'] for person in people}
    if not visible:
        return []
    offered = {(quote['seller_id'], quote['resource']) for quote in quotes
               if quote['payment_resource'] == MONEY}
    latest = {}
    for offer in state.market_offers.values():
        key = offer['seller_id'], offer['resource']
        if (offer['site_id'] != site or key[0] not in visible
                or key in offered or offer['payment_resource'] != MONEY):
            continue
        previous = latest.get(key)
        if previous is None or offer['posted_at'] >= previous['posted_at']:
            latest[key] = offer
    if not latest:
        return []

    raw = state.to_dict()
    present = {seller for seller, _ in latest if _seller_present(raw, seller, site)}
    result = []
    for (seller, resource), offer in sorted(latest.items()):
        if seller not in present:
            continue
        stock = state.resources.get(offer['stock_owner_id'], {}).get(resource)
        if offer['status'] == 'filled':
            reason = 'sold_out'
        elif offer['status'] == 'open' and type(stock) is int and stock == 0:
            reason = 'stock_empty'
        else:
            continue
        result.append({'seller_id':seller, 'resource':resource, 'reason':reason})
    return result


def rejection_code(state, player, command):
    """Explain an existing rejection without disclosing nonlocal seller data."""
    from carlos_sim.market import FORBIDDEN, MONEY, _seller_present, player_listing_stock, reserved_trade_units
    from carlos_sim.movement import player_travel_signal
    from carlos_sim.player_foraging import player_forage_signal
    from carlos_sim.player_needs import player_rest_signal
    from carlos_sim.production import is_producing

    if player_travel_signal(state, player) is not None:
        return 'not_local'
    raw = state.to_dict()
    if (player_forage_signal(state, player) is not None
            or player_rest_signal(state, player) is not None
            or is_producing(raw, player)):
        return 'busy'
    action = command['action']
    if action == 'withdraw':
        return 'cannot_withdraw'
    balances = state.resources.get(player, {})
    if action == 'sell':
        resource = command['resource']
        if resource == MONEY or resource in FORBIDDEN:
            return 'not_sellable'
        stock = player_listing_stock(state, player).get(resource)
        if stock is None or stock['available'] < command['quantity']:
            return 'insufficient_owned'
        return 'rejected'

    offer = state.market_offers.get(command['offer_id'])
    site = state.entities[player]['location_id']
    if (offer is None or offer['site_id'] != site or offer['seller_id'] == player
            or offer['payment_resource'] != MONEY
            or not _seller_present(raw, offer['seller_id'], site)):
        return 'offer_unavailable'
    if offer['status'] == 'filled':
        return 'sold_out'
    if offer['status'] != 'open':
        return 'offer_unavailable'
    if command['unit_price'] != offer['unit_price']:
        return 'price_changed'
    owner, resource = offer['stock_owner_id'], offer['resource']
    circuits = state.supply_circuits
    stock = state.resources.get(owner, {}).get(resource)
    if (type(stock) is int and stock - reserved_trade_units(circuits, owner, resource) < command['quantity']
            or offer['remaining'] < command['quantity']):
        return 'insufficient_stock'
    coins = balances.get(MONEY)
    if (type(coins) is int and coins - reserved_trade_units(circuits, player, MONEY)
            < command['quantity'] * offer['unit_price']):
        return 'insufficient_copper'
    return 'rejected'
