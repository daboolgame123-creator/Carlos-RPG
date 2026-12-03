"""Additional UI-only checks in the SAME progression-probe world and Chrome page."""
import json
from browser_clock import select_world_speed, pause_game, click_route


class UnifiedChecks:
    def __init__(self, page, world, view, until, out):
        self.page, self.world, self.view = page, world, view
        self.until, self.out = until, out
        self.results = {'single_engine_session': True}

    def classes_and_board(self, selected):
        page = self.page
        tested = []
        kinds = [kind for kind in ('warrior', 'ranger', 'mage', 'goblin') if kind != selected]
        for kind in kinds + [selected]:
            pause_game(page)
            self.until(lambda: self.world['simulation']['paused'])
            page.locator('#change-class').click()
            page.locator(f'[data-class="{kind}"] button').click()
            page.locator('#enter-village').click()
            self.until(lambda: self.view['combat']['class_id'] == kind
                       and not self.world['simulation']['paused'])
            tested.append(kind)
        self.results['classes_selected'] = tested
        assert self.view['progress']['level'] == 1
        assert self.view['development']['points'] == 0
        page.locator('#sim-time').filter(has_text='ليل').wait_for()
        self.results['night_seconds'] = self.world['time_seconds']
        self.board()
        page.keyboard.press('KeyC')
        assert not page.locator('#character-dialog').is_visible()
        page.keyboard.press('Escape')
        page.locator('#news-dialog').wait_for(state='hidden')
        assert page.locator('body').get_attribute('data-screen') == 'village'
        self.results['news_modal_keeps_character_and_pause_keys_isolated'] = True
        print('unified: four classes, night, local board and modal controls passed', flush=True)

    def board(self):
        page = self.page
        page.locator('#world').focus()
        page.keyboard.down('KeyD')
        try:
            # Arrival responses precede the next rendered prompt. Wait for
            # the real avatar to approach, rather than trusting a stale button.
            page.wait_for_function("""()=>{
                const p=window.__avatar;
                return p&&Math.hypot(p.x-546,p.y-388)<32&&
                    !document.getElementById('open-news').hidden;
            }""", timeout=6000)
        finally:
            page.keyboard.up('KeyD')
        page.keyboard.press('KeyE')
        page.locator('#news-dialog').wait_for()
        assert self.world['location_id'] == 'market'
        assert isinstance(self.world['news_board'], list)
        page.screenshot(path=str(self.out / 'unified-board.png'))

    def workshop(self):
        page = self.page
        contract, = self.world['economy']['contracts']
        assert contract['inputs'][0]['required'] == 1
        assert contract['output'] == {'resource': 'food', 'quantity': 1,
                                      'in_stock': contract['output']['in_stock']}
        assert not contract['blockers']
        assert page.locator('.workshop-card').is_visible()
        page.locator('.workshop-card').get_by_text('الأجر المتفق عليه 2 نحاسية', exact=False).wait_for()
        page.screenshot(path=str(self.out / 'unified-workshop.png'))

    def market_and_news(self):
        page = self.page

        def travel(destination):
            click_route(page,'[data-route="bakery-market"]')
            self.until(lambda: self.world['location_id'] == destination
                       and not self.world['player_travel'] and not self.world['navigation']['pending'])

        def panel(tab):
            if not page.locator('#economy-dialog').is_visible():
                page.locator('#open-economy').click()
            page.locator(f'[data-economy-tab="{tab}"]').click()

        assert all(job['result'] == {'resource': 'food', 'quantity': 1}
                   and job['wage_paid'] == 2 for job in self.world['economy']['jobs'])
        travel('market')
        self.board()
        page.locator('[data-news-kind="production"]').get_by_text('أُضيف إلى مخزون الورشة 1 خبز.').wait_for()
        assert any(row['kind'] == 'work' and not row['active'] for row in self.world['news_board'])
        page.locator('[data-news-tab="active"]').click()
        assert page.locator('[data-news-kind="work"]').count() == 0
        page.locator('#close-news').click()
        self.until(lambda: bool(self.world['economy']['offers']))
        offer = next(row for row in self.world['economy']['offers'] if row['resource'] == 'food')
        panel('buy')
        form = page.locator('form[data-action="buy"]').filter(
            has=page.locator(f'input[value="{offer["offer_id"]}"]'))
        field = form.locator('[name="quantity"]')
        field.fill('1')
        field.evaluate('(node)=>{window.unifiedMarketDraft=node;}')
        for _ in range(2):
            page.wait_for_event('response', predicate=lambda r:r.url.endswith('/api/scene') and r.status == 200)
        assert field.evaluate('(node)=>node===window.unifiedMarketDraft')
        cash = self.world['economy']['balances']['coin_copper']
        food = self.world['economy']['balances'].get('food', 0)
        form.locator('[type="submit"]').click()
        self.until(lambda: self.world['economy']['balances']['coin_copper'] == cash - offer['unit_price']
                   and self.world['economy']['balances']['food'] == food + 1)
        panel('sell')
        page.locator('[name="resource"]').select_option('food')
        page.locator('[aria-label="كمية البيع"]').fill('1')
        page.locator('[aria-label="سعر البيع"]').fill('1')
        page.locator('form[data-action="sell"] [type="submit"]').click()
        self.until(lambda: any(row['status'] == 'open' for row in self.world['economy']['sales']))
        assert self.world['economy']['balances']['coin_copper'] == cash - offer['unit_price']
        page.locator('[data-economy-action="withdraw"]').click()
        self.until(lambda: all(row['status'] != 'open' for row in self.world['economy']['sales']))
        panel('bag')
        page.locator('[data-economy-action="eat"]').first.click()
        self.until(lambda: self.world['economy']['balances']['food'] == food)
        page.screenshot(path=str(self.out / 'unified-market.png'))
        page.locator('#close-economy').click()
        travel('bakery')
        assert self.world['news_board'] is None
        self.results.update(market_buy_sell_cancel_eat=True, stable_market_draft=True,
                            workshop_receipts_match_news=True, expired_work_removed=True,
                            news_hidden_outside_market=True,
                            baker_after_market=dict(self.view['development']['baker']))
        print('unified: workshop receipts, market, food and source-backed news passed', flush=True)

    def daylight_and_finish(self, expected):
        page = self.page
        assert self.view['development'] == expected
        self.until(lambda: not self.world['simulation']['paused'])
        select_world_speed(page,'3600')
        self.until(lambda: self.world['simulation']['speed'] == 3600
                   and not self.world['simulation']['paused'])
        self.until(lambda: 14400 <= self.world['time_seconds'] < 21600, seconds=300)
        page.locator('#sim-time').filter(has_text='فجر').wait_for()
        self.results['dawn_seconds'] = self.world['time_seconds']
        page.screenshot(path=str(self.out / 'unified-dawn.png'))
        self.until(lambda: 21600 <= self.world['time_seconds'] < 72000, seconds=300)
        page.locator('#sim-time').filter(has_text='نهار').wait_for()
        self.results['day_seconds'] = self.world['time_seconds']
        page.screenshot(path=str(self.out / 'unified-day.png'))
        page.keyboard.press('Escape')
        self.until(lambda: self.world['simulation']['paused'])
        assert self.view['development'] == expected
        self.results.update(development_survived_world_day=True,
                            combat_level=self.view['progress']['level'],
                            development=self.view['development'])
        (self.out / 'unified-session.json').write_text(
            json.dumps(self.results, ensure_ascii=False, indent=2), encoding='utf-8')
        print('unified: night/dawn/day passed without resetting the world or development', flush=True)
        return self.results
