"""Exercise the real board, market and bakery in installed Chrome."""
import json
from concurrent.futures import Future
from pathlib import Path
from queue import Empty, Queue
import sys
from threading import Thread
import time

from playwright.sync_api import sync_playwright
from browser_clock import click_route

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT/'artifacts'
sys.path.insert(0, str(ROOT))
from run import GameHTTPServer


class ProbeServer(GameHTTPServer):
    """Advance in bounded, deterministic pulses on the real server thread."""
    def __init__(self):
        super().__init__(('127.0.0.1',0))
        self.pulses = Queue()

    def service_actions(self):
        if self.bridge is not None:
            try:
                self.bridge.locomotion.pump()
            except Exception as error:
                self.bridge.locomotion.error=str(error)
                self.bridge.locomotion.suspend()
        try:
            seconds, done = self.pulses.get_nowait()
        except Empty:
            return
        try:
            done.set_result(self.bridge.advance(seconds))
        except Exception as error:
            done.set_exception(error)

    def step(self, seconds):
        done = Future()
        self.pulses.put((seconds,done))
        done.result(timeout=40)


def main():
    OUT.mkdir(exist_ok=True)
    server = ProbeServer()
    thread = Thread(target=server.serve_forever, daemon=True)
    thread.start()
    try:
        with sync_playwright() as pw:
            browser = pw.chromium.launch(channel='chrome',headless=True)
            page = browser.new_page(viewport={'width':1440,'height':900})
            latest, errors = {}, []

            def capture(response):
                if response.status == 200 and response.url.rsplit('/',1)[-1] in ('scene','control'):
                    latest.update(response.json())

            page.on('response',capture)
            page.on('pageerror',lambda error:errors.append(str(error)))
            page.goto(f'http://127.0.0.1:{server.server_port}/')
            page.wait_for_function("()=>typeof document.getElementById('new-game').onclick==='function'")
            page.locator('#new-game').click()
            page.locator('#enter-village').click()

            def until(predicate, timeout=55):
                deadline = time.monotonic()+timeout
                while time.monotonic() < deadline:
                    page.wait_for_timeout(100)
                    if predicate(latest):
                        return latest.copy()
                raise AssertionError(f'Condition timed out at engine time {latest.get("time_seconds")}')

            def travel(destination):
                click_route(page,'[data-route="bakery-market"]')
                trip = until(lambda s:bool(s.get('player_travel')))['player_travel']
                assert trip['destination']==destination
                server.step(trip['due']-trip['start'])
                until(lambda s:s['location_id']==destination and not s['player_travel'])

            def read_board():
                prompt = page.locator('#open-news')
                page.locator('#world').focus()
                page.keyboard.down('KeyD')
                try:
                    prompt.wait_for(timeout=6000)
                finally:
                    page.keyboard.up('KeyD')
                page.keyboard.press('KeyE')
                page.locator('#news-dialog').wait_for()

            def news(kind):
                return page.locator(f'[data-news-kind="{kind}"]')

            until(lambda s:s.get('location_id')=='market' and not s['simulation']['paused'])
            assert page.locator('#open-news').is_hidden()
            page.keyboard.press('KeyE')
            assert page.locator('#news-dialog').is_hidden()
            if page.locator('#person-dialog').is_visible():
                page.locator('#close-person').click()
            read_board()
            news('work').filter(has_text='فرصة عمل').wait_for()
            assert news('available').count()==0
            server.step(170)
            quoted = until(lambda s:bool(s['economy']['offers']))
            first = quoted['economy']['offers'][0]
            news('available').wait_for()
            page.screenshot(path=str(OUT/'news-board.png'))
            page.locator('#close-news').click()
            page.locator('#open-economy').click()
            page.locator('[data-economy-tab="buy"]').click()
            form = page.locator('form[data-action="buy"]').filter(
                has=page.locator(f'input[value="{first["offer_id"]}"]'))
            form.locator('[data-market-step="max"]').click()
            form.locator('[type="submit"]').click()
            until(lambda s:not s['economy']['offers'])
            page.locator('#close-economy').click()
            page.locator('#open-news').click()
            depleted = news('depleted')
            assert depleted.get_by_text('بيعت كل وحدات العرض.').is_visible()
            depleted.evaluate('(node)=>{window.stockNotice=node;}')
            page.wait_for_event('response',predicate=lambda r:r.url.endswith('/api/scene') and r.status==200)
            assert depleted.count()==1 and depleted.evaluate('(node)=>node===window.stockNotice')
            page.screenshot(path=str(OUT/'news-depleted.png'))
            page.locator('#close-news').click()
            travel('bakery')
            assert latest['news_board'] is None
            for _ in range(2):
                page.locator('#open-economy').click()
                page.locator('[data-economy-tab="work"]').click()
                page.locator('[data-recipe="carlos-baker-contract"]').click()
                doing = until(lambda s:bool(s['economy']['activity']))
                server.step(doing['economy']['activity']['remaining_seconds'])
                until(lambda s:not s['economy']['activity'])
                page.locator('#close-economy').click()
            travel('market')
            read_board()
            news('work').filter(has=page.get_by_text('انتهت فرصة العمل في المخبز')).wait_for()
            news('production').get_by_text('أُضيف إلى مخزون الورشة 1 خبز.').wait_for()
            news('depleted').wait_for()
            server.step(90)
            stock = until(lambda s:any(row['kind']=='restocked' for row in s['news_board'] or []))
            replacement = stock['economy']['offers'][0]
            quote = news('price')
            quote.get_by_text(f'سعر الوحدة في العرض الجديد {replacement["unit_price"]} نحاسية، وكان {first["unit_price"]}.').wait_for()
            assert news('restocked').count()==1 and news('depleted').count()==0
            page.locator('[data-news-tab="active"]').click()
            assert news('work').count()==0 and news('production').count()==0
            news('restocked').wait_for()
            page.locator('[data-news-tab="all"]').click()
            page.set_viewport_size({'width':390,'height':844})
            assert page.locator('#news-letters').evaluate('(node)=>node.scrollWidth<=node.clientWidth')
            assert page.locator('#news-dialog').evaluate('(node)=>node.getBoundingClientRect().width<=innerWidth')
            page.screenshot(path=str(OUT/'news-mobile.png'))
            assert not errors,errors
            output={'chrome':browser.version,'initial_price':first['unit_price'],
                    'restocked_price':replacement['unit_price'],'observed_at':stock['time_seconds'],
                    'expired_work_removed':True,'stable_depletion_notice':True,'page_errors':errors}
            (OUT/'news-chrome.json').write_text(json.dumps(output,ensure_ascii=False,indent=2),encoding='utf-8')
            print(json.dumps(output,ensure_ascii=False),flush=True)
            browser.close()
    finally:
        server.shutdown()
        thread.join(timeout=10)
        server.server_close()


if __name__ == '__main__':
    main()
