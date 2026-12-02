"""Exercise the real board, market and bakery in installed Chrome."""
import json
from pathlib import Path
import subprocess
import sys
import time
import urllib.request

from playwright.sync_api import sync_playwright

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT/'artifacts'
ADDRESS = 'http://127.0.0.1:8774/'


def main():
    OUT.mkdir(exist_ok=True)
    server = subprocess.Popen([sys.executable,str(ROOT/'run.py'),'--no-browser','--port','8774'],
                              stdout=subprocess.DEVNULL)
    try:
        for _ in range(100):
            try:
                urllib.request.urlopen(ADDRESS,timeout=1).close()
                break
            except OSError:
                time.sleep(.1)
        else:
            raise RuntimeError('Local server did not start')
        with sync_playwright() as pw:
            browser = pw.chromium.launch(channel='chrome',headless=True)
            page = browser.new_page(viewport={'width':1440,'height':900})
            latest, errors = {}, []

            def capture(response):
                if response.status == 200 and response.url.rsplit('/',1)[-1] in ('scene','control'):
                    latest.update(response.json())

            page.on('response',capture)
            page.on('pageerror',lambda error:errors.append(str(error)))
            page.goto(ADDRESS)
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

            def clock(paused):
                if latest['simulation']['paused'] != paused:
                    page.locator('#clock-toggle').click()
                until(lambda s:s['simulation']['paused']==paused)

            def speed(multiplier):
                page.locator('#time-speed').select_option(str(multiplier))
                until(lambda s:s['simulation']['speed']==multiplier)

            def travel(destination):
                page.locator('[data-route="bakery-market"]').click()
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
            page.locator('#close-person').click() if page.locator('#person-dialog').is_visible() else None
            read_board()
            news('work').filter(has_text='فرصة عمل').wait_for()
            page.locator('#close-news').click()
            speed(60)
            quoted = until(lambda s:bool(s['economy']['offers']))
            first = quoted['economy']['offers'][0]
            clock(True)
            page.locator('#open-news').click()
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
            clock(False)
            travel('bakery')
            assert latest['news_board'] is None
            for _ in range(2):
                page.locator('#open-economy').click()
                page.locator('[data-economy-tab="work"]').click()
                page.locator('[data-recipe="carlos-baker-contract"]').click()
                until(lambda s:bool(s['economy']['activity']))
                until(lambda s:not s['economy']['activity'])
                page.locator('#close-economy').click()
            travel('market')
            read_board()
            news('work').filter(has=page.get_by_text('انتهت فرصة العمل في المخبز')).wait_for()
            news('production').get_by_text('أُضيف إلى مخزون الورشة 1 خبز.').wait_for()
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
        server.terminate()
        server.wait(timeout=10)


if __name__ == '__main__':
    main()
