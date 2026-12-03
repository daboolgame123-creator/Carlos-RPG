"""Play the mine, local markets and smith service through the real Chrome UI."""
import json
from pathlib import Path
import sys
from threading import Thread
from threading import Event
import time
from concurrent.futures import Future
from http.server import HTTPServer
from queue import Empty, Queue

from playwright.sync_api import sync_playwright
from browser_clock import set_world_clock

ROOT=Path(__file__).resolve().parents[1]
OUT=Path(__file__).resolve().parents[2]/'engineering'/'evidence'
sys.path.insert(0,str(ROOT))
from run import GameHTTPServer
from engine_bridge import EngineReadSession, WORLD, PLAYER
from durability_fixture import battle_and_return


class ContentServer(GameHTTPServer):
    """Deterministic clock pulses, with movement serviced on the server thread."""
    def __init__(self):
        super().__init__(('127.0.0.1',0))
        self.pulses=Queue()
        self.ready=Event()

    def serve_forever(self,poll_interval=.5):
        self.bridge=EngineReadSession(economic_play=True,world_content=True)
        try:
            self.damage=battle_and_return(self.bridge)
            self.ready.set()
            HTTPServer.serve_forever(self,.1)
        finally:
            if self.bridge is not None:self.bridge.close();self.bridge=None

    def service_actions(self):
        if self.bridge is not None:
            self.bridge.locomotion.pump()
            self.bridge.combat.pump()
        try:seconds,done=self.pulses.get_nowait()
        except Empty:return
        try:done.set_result(self.bridge.advance(seconds))
        except Exception as exc:done.set_exception(exc)

    def step(self,seconds):
        done=Future();self.pulses.put((seconds,done));done.result(timeout=45)


def main():
    OUT.mkdir(parents=True,exist_ok=True)
    server=ContentServer();thread=Thread(target=server.serve_forever,daemon=True);thread.start()
    try:
        if not server.ready.wait(90) or not thread.is_alive():raise AssertionError('Finite mine world did not prepare')
        with sync_playwright() as pw:
            browser=pw.chromium.launch(channel='chrome',headless=True)
            page=browser.new_page(viewport={'width':1440,'height':900})
            latest={};errors=[];requests=[]
            page.on('pageerror',lambda error:errors.append(str(error)))
            def capture(response):
                if response.status==200 and response.url.rsplit('/',1)[-1] in ('scene','control'):
                    latest.update(response.json())
            page.on('response',capture)
            page.on('request',lambda request:requests.append(request.post_data_json)
                    if request.url.endswith('/api/control') else None)
            page.goto(f'http://127.0.0.1:{server.server_port}/')
            page.wait_for_function("()=>typeof document.getElementById('new-game').onclick==='function'")
            page.locator('#new-game').click();page.locator('[data-class="warrior"] button').click()
            page.locator('#enter-village').click()

            def until(predicate,timeout=40):
                end=time.monotonic()+timeout
                while time.monotonic()<end:
                    page.wait_for_timeout(80)
                    if predicate(latest):return latest.copy()
                raise AssertionError('World-content UI timed out: '+json.dumps({
                    'location':latest.get('location_id'),'time':latest.get('time_seconds'),
                    'travel':latest.get('player_travel'),'economy':latest.get('economy'),
                    'requests':requests[-5:]},ensure_ascii=True))

            def pause():
                until(lambda state:bool(state.get('simulation')))
                if not latest['simulation']['paused']:
                    set_world_clock(page,True)
                until(lambda state:state['simulation']['paused'])

            def travel(route,destination,seconds):
                page.locator('#settings-dialog').evaluate('(d)=>d.open') if page.locator('#settings-dialog').evaluate('(d)=>d.open') else page.locator('#open-settings').click()
                details=page.locator('#settings-dialog > .settings-panel > .settings-details')
                if not details.evaluate('(e)=>e.open'):details.locator(':scope > summary').click()
                button=page.locator(f'[data-route="{route}"]')
                button.wait_for(state='visible',timeout=10000);button.click()
                trip=until(lambda s:s.get('player_travel'))['player_travel']
                assert trip['destination']==destination and trip['due']-trip['start']==seconds,trip
                if page.locator('#settings-dialog').evaluate('(d)=>d.open'):page.locator('#close-settings').click()
                server.step(seconds)
                until(lambda s:s['location_id']==destination and not s.get('player_travel'))

            def site(service_actions,site_id):
                assert latest['location_id']==site_id and not latest.get('player_travel')
                page.locator('#interact-site').wait_for(state='visible')
                page.locator('#world').focus();page.keyboard.press('KeyE')
                page.locator('#site-dialog').wait_for(state='visible')
                for action in service_actions:
                    assert page.locator(f'[data-site-service="{action}"]').is_enabled(),(site_id,action)
                page.screenshot(path=str(OUT/f'PIXEL_WORLD_01B_SITE_{site_id.upper()}.png'))

            until(lambda state:state.get('location_id')=='market' and bool(state.get('economy',{}).get('equipment_configured')))
            assert latest['clock_origin_seconds']==21600 and latest['simulation']['speed']==60
            token=page.locator('meta[name="carlos-read-token"]').get_attribute('content')
            def character():
                response=page.request.get(f'http://127.0.0.1:{server.server_port}/api/character',
                    headers={'X-Carlos-Read':token})
                assert response.ok
                return response.json()
            damaged={item['id']:item['condition'] for item in server.damage['gear']['items']
                     if item.get('condition',1000)<1000}
            assert damaged,server.damage['gear']
            pause()
            travel('market-mine','iron_mine',90)
            site(['work','buy','sell'],'iron_mine')
            page.locator('[data-site-service="work"]').click()
            page.locator('[data-recipe="carlos-world01-mining"]').wait_for(state='visible')
            before_coin=latest['economy']['balances']['coin_copper']
            page.locator('[data-recipe="carlos-world01-mining"]').click()
            running=until(lambda s:s['economy'].get('activity'))['economy']['activity']
            assert running['kind']=='working'
            server.step(running['remaining_seconds'])
            completed=until(lambda s:not s['economy'].get('activity'))
            assert completed['economy']['balances']['coin_copper']>before_coin
            jobs=completed['economy']['jobs']
            assert any(job['recipe_id']=='carlos-world01-mining' and job['wage_paid']==1 for job in jobs),jobs
            page.locator('#close-economy').click()
            page.locator('#world').focus();page.keyboard.press('KeyE');page.locator('#site-dialog').wait_for()
            page.locator('[data-site-service="buy"]').click()
            until(lambda s:any(o['resource']=='iron_ore' for o in s['economy']['offers']))
            ore=next(o for o in latest['economy']['offers'] if o['resource']=='iron_ore')
            quote=page.locator(f'[data-quote="{ore["offer_id"]}"]')
            spend_before=latest['economy']['balances']['coin_copper']
            owned_before=latest['economy']['balances'].get('iron_ore',0)
            quote.locator('[type="submit"]').click()
            bought=until(lambda s:s['economy']['balances'].get('iron_ore',0)>owned_before)
            assert bought['economy']['balances']['coin_copper']<spend_before
            page.screenshot(path=str(OUT/'PIXEL_WORLD_01B_MINE_PURCHASE.png'))
            page.locator('#close-economy').click()

            travel('mine-smithy','smithy',120)
            site(['work','buy','repair'],'smithy')
            page.locator('[data-site-service="repair"]').click()
            page.locator('#equipment-dialog').wait_for(state='visible')
            item_id=next(ident for ident in damaged if ident in ('practice-bow','scout-vest'))
            page.locator(f'[data-gear-item="{item_id}"]').click()
            repair=page.locator('[data-repair-method="smith"]')
            repair.wait_for(state='visible')
            end=time.monotonic()+20
            while time.monotonic()<end and repair.is_disabled():page.wait_for_timeout(100)
            assert repair.is_enabled(),'Nearby smith service must offer engine-authorized repair'
            condition_before=next(row['condition'] for row in latest['combat_view']['gear']['items'] if row['id']==item_id)
            receipt_before=page.locator('#gear-repair-receipt').inner_text()
            repair.click()
            end=time.monotonic()+20
            while time.monotonic()<end:
                repaired=character()['gear']['repair_receipt']
                if repaired is not None:break
                page.wait_for_timeout(150)
            assert repaired and repaired['success'] and repaired['after']==1000,repaired
            receipt=page.locator('#gear-repair-receipt').inner_text()
            page.screenshot(path=str(OUT/'PIXEL_WORLD_01B_MINE_SMITH_REPAIR.png'))
            assert condition_before<1000 and repaired['item']==item_id and receipt and receipt!=receipt_before
            page.locator('#close-equipment').click()

            # Visit the remaining newly added work sites through their actual roads.
            travel('smithy-kiln','charcoal_kiln',40);site(['buy','sell'],'charcoal_kiln')
            page.locator('#close-site').click()
            travel('kiln-lumberyard','lumberyard',35);site(['work','buy'],'lumberyard')
            assert not errors,errors
            outcome={'chrome':browser.version,'origin_seconds':21600,'default_speed':60,
                'sites':['iron_mine','smithy','charcoal_kiln','lumberyard'],
                'routes_seconds':{'market-mine':90,'mine-smithy':120,'smithy-kiln':40,'kiln-lumberyard':35},
                'mining_wage_increased_balance':True,'bought_mined_iron_ore':True,
                'repair_item':item_id,'repair_before':condition_before,'repair_receipt':repaired,
                'world_time':latest['time_seconds'],'page_errors':errors}
            (OUT/'PIXEL_WORLD_01B_WORLD_CONTENT.json').write_text(json.dumps(outcome,ensure_ascii=False,indent=2),encoding='utf-8')
            print(json.dumps(outcome,ensure_ascii=False),flush=True)
            browser.close()
    finally:
        server.shutdown();thread.join(timeout=10);server.server_close()


if __name__=='__main__':main()
