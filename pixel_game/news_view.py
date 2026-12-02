"""Small bulletin projection from authorized public market reads and own work."""
from collections import OrderedDict

from workshop_view import local_contracts

BOARD_SITE = 'market'
_POSTED_RECIPE = 'carlos-baker-contract'
_LIMIT = 12


def _posted_work(state, player):
    # This board publicizes only the direct, signed player contract selected
    # for the village. Nothing about the workshop's private ledger leaves it.
    recipe = state.production_recipes.get(_POSTED_RECIPE)
    if not recipe or recipe.get('player_worker_id') != player or recipe['site_id'] != 'bakery':
        return None
    term = {'recipe_id': _POSTED_RECIPE, 'wage_coin': recipe['wage_coin']}
    contract, = local_contracts(state, [term])
    return {
        'site_id': recipe['site_id'], 'active': not contract['blockers'],
        'wage': recipe['wage_coin'], 'duration': recipe['duration_seconds'],
        'resource': recipe['output_resource'], 'quantity': recipe['output_amount'],
    }


class MarketBoard:
    """Bounded session-local projection of confirmed facts, with no ledger scan."""
    def __init__(self):
        self.listings = OrderedDict()
        self.notices = OrderedDict()
        self.revision = None
        self.current = ()

    def _put(self, key, observed_at, fields):
        previous = self.notices.get(key)
        if previous and all(previous[field] == value for field, value in fields.items()):
            return
        self.notices[key] = {'id': key, 'at': observed_at, **fields}
        self.notices.move_to_end(key)
        if len(self.notices) > _LIMIT * 3:
            self.notices.popitem(last=False)

    def read(self, state, economy, people, player):
        if self.revision == state.revision:
            return self.current
        self.revision = state.revision
        now = state.time
        names = {person['id']: person['name'] for person in people}
        quotes = {}
        for quote in economy['offers']:
            seller, resource = quote['seller_id'], quote['resource']
            if seller not in names or quote['payment_resource'] != 'coin_copper':
                continue
            key = (seller, resource)
            if key not in quotes or quote['unit_price'] < quotes[key]['unit_price']:
                quotes[key] = quote
        empty = {(row['seller_id'], row['resource']): row['reason']
                 for row in economy['unavailable_offers'] if row['seller_id'] in names}
        visible = set()
        for (seller, resource) in sorted(quotes.keys() | empty.keys()):
            key = f'{seller}:{resource}'
            stock_key, price_key = f'stock:{key}', f'price:{key}'
            visible.add(stock_key)
            old = self.listings.get(key)
            common = {'site_id': BOARD_SITE, 'resource': resource, 'seller': names[seller]}
            quote = quotes.get((seller, resource))
            if quote:
                price = quote['unit_price']
                # Preserve the wording and date when only quantity fluctuates.
                stock = ('restocked' if old and old['stock'] == 'depleted' else
                         old['stock'] if old else 'available')
                self._put(stock_key, now, {**common, 'kind': stock})
                if old and old['price'] is not None and old['price'] != price:
                    self._put(price_key, now, {**common, 'kind': 'price',
                                              'before': old['price'], 'price': price})
                if price_key in self.notices:
                    visible.add(price_key)
            else:
                price = old['price'] if old else None
                stock = 'depleted'
                self._put(stock_key, now, {**common, 'kind': stock,
                                         'reason': empty[seller, resource]})
                self.notices.pop(price_key, None)
            self.listings[key] = {'stock': stock, 'price': price}
            self.listings.move_to_end(key)
            if len(self.listings) > _LIMIT * 3:
                self.listings.popitem(last=False)

        work = _posted_work(state, player)
        if work is not None and (work['active'] or 'work' in self.notices):
            self._put('work', now, {'kind': 'work', **work})
            visible.add('work')
        completed = [job for job in economy['jobs'] if job['result'] is not None]
        if completed:
            job = max(completed, key=lambda row: row['due'])
            self._put('production', job['due'], {
                'kind': 'production', 'site_id': job['site_id'],
                'job_id': job['job_id'], **job['result'],
            })
            visible.add('production')
        self.current = tuple(row for key, row in reversed(self.notices.items()) if key in visible)[:_LIMIT]
        return self.current
