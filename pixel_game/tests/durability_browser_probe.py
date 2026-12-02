"""Chrome repairs genuine combat damage in an explicitly finite QA world.

The default village is unchanged. Genesis extension is test-only and declared;
all condition changes before Chrome come from actual engine travel and combat.
"""
from http.server import HTTPServer
import json
from pathlib import Path
import sys
from threading import Thread
import time
from playwright.sync_api import sync_playwright
ROOT=Path(__file__).resolve().parents[1];sys.path.insert(0,str(ROOT))
from run import GameHTTPServer
from engine_bridge import EngineReadSession, WORLD, PLAYER
from durability_fixture import seed_repair_fixture,battle_and_return


class FiniteRepairServer(GameHTTPServer):
    def serve_forever(self,poll_interval=.1):
        self.bridge=EngineReadSession(economic_play=True)
        try:
            seed_repair_fixture(self.bridge)
            self.before=battle_and_return(self.bridge)
            self.start_state=self.bridge.store.verify(WORLD).to_dict()
            HTTPServer.serve_forever(self,poll_interval)
            self.end_state=self.bridge.store.verify(WORLD).to_dict()
        finally:self.bridge.close();self.bridge=None


def main():
    out=ROOT/'artifacts';out.mkdir(exist_ok=True)
    server=FiniteRepairServer(('127.0.0.1',0));thread=Thread(target=server.serve_forever,daemon=True);thread.start()
    try:
        # Socket is listening during the real combat preflight. Wait explicitly
        # before navigation rather than timing out an unrelated asset request.
        deadline=time.monotonic()+90
        while not hasattr(server,'start_state'):
            if not thread.is_alive() or time.monotonic()>deadline:raise AssertionError('QA world failed to prepare')
            time.sleep(.05)
        with sync_playwright() as pw:
            browser=pw.chromium.launch(channel='chrome',headless=True)
            page=browser.new_page(viewport={'width':1440,'height':900});errors=[]
            page.on('pageerror',lambda e:errors.append(str(e)))
            origin=f'http://127.0.0.1:{server.server_port}'
            page.goto(origin)
            page.wait_for_function("()=>typeof document.getElementById('new-game').onclick==='function'")
            page.locator('#new-game').click();page.locator('#enter-village').click()
            page.locator('#open-equipment').click()
            page.wait_for_function("()=>document.querySelectorAll('#gear-bag button').length>=7")
            token=page.locator('meta[name="carlos-read-token"]').get_attribute('content')
            def authority():return page.request.get(origin+'/api/character',headers={'X-Carlos-Read':token}).json()
            def until(predicate):
                limit=time.monotonic()+20
                while time.monotonic()<limit:
                    if predicate():return
                    page.wait_for_timeout(80)
                page.screenshot(path=str(out/'08c-failure.png'));raise AssertionError('Repair UI did not acknowledge engine result')
            page.locator('[data-gear-item="practice-bow"]').click()
            until(lambda:page.locator('[data-repair-method="self"]').is_enabled())
            assert authority()['gear']['durability_enabled']
            page.screenshot(path=str(out/'08c-before-repair.png'))
            requests=[]
            def capture(request):
                if request.url.endswith('/api/control'):
                    body=request.post_data_json
                    if body.get('action')=='equipment_repair':requests.append(body)
            page.on('request',capture)
            # Both outcomes are valid and resource-consuming. No browser roll.
            page.locator('[data-repair-method="self"]').click()
            until(lambda:authority()['gear']['repair_receipt'] is not None)
            first=authority()['gear']['repair_receipt'];assert first['material_cost']==1 and first['fee']==0
            assert first['before']<1000 and first['after']>=first['before']
            page.locator('[data-gear-item="scout-vest"]').click()
            until(lambda:page.locator('[data-repair-method="smith"]').is_enabled())
            page.locator('[data-repair-method="smith"]').click()
            until(lambda:authority()['gear']['repair_receipt']['nonce']==2)
            result=authority();receipt=result['gear']['repair_receipt']
            assert receipt['success'] and receipt['after']==1000 and receipt['fee']==1
            # Exact HTTP retry and a hostile changed body share a durable ID.
            original=requests[-1]
            # Freeze autonomous world events before comparing whole revisions;
            # a running village may legitimately advance between HTTP reads.
            assert page.request.post(origin+'/api/control',headers={'X-Carlos-Read':token},
                data={'action':'time','command_id':'qa-freeze-retry','paused':True,'speed':60}).status==200
            revision=authority()['revision']
            assert page.request.post(origin+'/api/control',headers={'X-Carlos-Read':token},data=original).status==200
            assert authority()['revision']==revision
            assert page.request.post(origin+'/api/control',headers={'X-Carlos-Read':token},data={**original,'item':'practice-bow'}).status==409
            page.screenshot(path=str(out/'08c-after-repair.png'))
            page.set_viewport_size({'width':390,'height':844})
            page.locator('[data-gear-item="scout-vest"]').click()
            page.locator('#gear-condition').scroll_into_view_if_needed()
            assert page.locator('#equipment-dialog').evaluate('(e)=>e.scrollWidth<=e.clientWidth+1')
            page.screenshot(path=str(out/'08c-repair-mobile.png'))
            page.reload();page.wait_for_function("()=>typeof document.getElementById('new-game').onclick==='function'")
            page.locator('#new-game').click();page.locator('#enter-village').click()
            until(lambda:authority()['gear']['repair_receipt']['nonce']==2)
            assert authority()['progress']['inventory']==result['progress']['inventory']
            assert not errors,errors
            summary={'chrome':browser.version,'fixture':'explicit finite QA genesis; actual combat preflight',
                     'self_receipt':first,'smith_receipt':receipt,'http_retry_exact_once':True,
                     'changed_retry_rejected':True,'reload_kept_condition_and_ownership':True,'mobile_width':390,'page_errors':errors}
            (out/'08c-chrome.json').write_text(json.dumps(summary,indent=2),encoding='utf8')
            print(json.dumps(summary),flush=True);browser.close()
    finally:server.shutdown();thread.join(timeout=10);server.server_close()
    before,after=server.start_state,server.end_state
    money=lambda s:sum(r.get('coin_copper',0) or 0 for r in s['resources'].values())
    assert money(before)==money(after)
    assert after['resources'][PLAYER]['wood']==before['resources'][PLAYER]['wood']-1
    assert after['resources']['qa-smith']['iron_fitting']==before['resources']['qa-smith']['iron_fitting']-1


if __name__=='__main__':main()
