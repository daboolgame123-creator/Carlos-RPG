"""Real Chrome and real village: no prototype residents, attitudes or stock."""
from http.server import HTTPServer
import json
from pathlib import Path
import sys
from threading import Thread
import time
from playwright.sync_api import sync_playwright
from browser_clock import refresh_scene, click_route
ROOT=Path(__file__).resolve().parents[1];sys.path.insert(0,str(ROOT))
from run import GameHTTPServer
from engine_bridge import EngineReadSession,WORLD,PLAYER


class ReputationServer(GameHTTPServer):
    def serve_forever(self,poll_interval=.1):
        self.bridge=EngineReadSession(economic_play=True)
        try:
            self.bridge.advance(170) # Real delivery/quote; no resource injection.
            self.before=self.bridge.store.verify(WORLD).to_dict()
            HTTPServer.serve_forever(self,poll_interval)
            self.after=self.bridge.store.verify(WORLD).to_dict()
        finally:self.bridge.close();self.bridge=None


def main():
    out=ROOT/'artifacts';out.mkdir(exist_ok=True)
    server=ReputationServer(('127.0.0.1',0));thread=Thread(target=server.serve_forever,daemon=True);thread.start()
    try:
        deadline=time.monotonic()+90
        while not hasattr(server,'before'):
            if not thread.is_alive() or time.monotonic()>deadline:raise AssertionError('World preflight failed')
            time.sleep(.05)
        with sync_playwright() as pw:
            browser=pw.chromium.launch(channel='chrome',headless=True)
            page=browser.new_page(viewport={'width':1440,'height':900});errors=[];gifts=[]
            page.on('pageerror',lambda e:errors.append(str(e)))
            origin=f'http://127.0.0.1:{server.server_port}'
            page.goto(origin)
            page.wait_for_function("()=>typeof document.getElementById('new-game').onclick==='function'")
            token=page.locator('meta[name="carlos-read-token"]').get_attribute('content')
            headers={'X-Carlos-Read':token}
            def read(path='/api/relationships'):
                response=page.request.get(origin+path,headers=headers);assert response.status==200;return response.json()
            def command(action,cid,**data):
                response=page.request.post(origin+'/api/control',headers=headers,data=dict(action=action,command_id=cid,**data));assert response.status==200,response.text();return response.json()
            def until(predicate):
                limit=time.monotonic()+20
                while time.monotonic()<limit:
                    if predicate():return
                    page.wait_for_timeout(80)
                page.screenshot(path=str(out/'reputation-failure.png'));raise AssertionError('Reputation UI or engine result did not arrive')
            def start(cid):
                page.locator('#new-game').click();page.locator('#enter-village').click()
                until(lambda:read('/api/character')['gear'] is not None)
                command('time',cid,paused=True,speed=60)
                refresh_scene(page)
                until(lambda:'متوقف' in page.locator('#world-clock-status').inner_text())
            start('qa-freeze-start')
            # Buy actual delivered food through the existing market panel.
            page.locator('#open-economy').click();page.locator('[data-economy-tab="buy"]').click()
            quote=next(o for o in read('/api/scene')['economy']['offers'] if o['resource']=='food')
            row=page.locator('form[data-action="buy"]').filter(has=page.locator('input[value="'+quote['offer_id']+'"]'))
            row.locator('[name="quantity"]').fill('2');row.locator('button[type="submit"]').click()
            until(lambda:read('/api/scene')['economy']['balances'].get('food')==2)
            # A dialog's close event is queued by the browser. Deliver it after
            # the first real movement keydown to cover the CI ordering race:
            # closing the market must not erase input entered after it closed.
            page.evaluate('''()=>{
                const dialog=document.getElementById('economy-dialog');
                window.__heldEconomyClose=false;
                dialog.addEventListener('close',event=>{
                    event.stopImmediatePropagation();window.__heldEconomyClose=true;
                },{capture:true,once:true});
            }''')
            page.locator('#close-economy').click()
            page.wait_for_function('()=>window.__heldEconomyClose')
            assert page.locator('#inspect-person').is_disabled(), 'Distant Salma must not be interactable'
            page.evaluate('''()=>window.addEventListener('keydown',event=>{
                if(event.code!=='ArrowLeft')throw Error('Expected first movement key');
                document.getElementById('economy-dialog').dispatchEvent(new Event('close'));
            },{once:true})''')
            # Walk in the actual canvas to Salma; no JS avatar teleport.
            page.locator('#world').focus();page.keyboard.down('ArrowLeft')
            try:until(lambda:page.locator('#inspect-person').is_enabled() and 'سلمى' in page.locator('#inspect-person').inner_text())
            finally:page.keyboard.up('ArrowLeft')
            page.keyboard.press('KeyE');page.locator('#person-social').click()
            until(lambda:page.locator('#people-say').is_enabled())
            assert page.locator('#people-name').inner_text()=='سلمى'
            page.locator('#people-kind').select_option('offer_help');page.locator('#people-text').fill('هل تحتاجين إلى مساعدة؟')
            page.locator('#people-say').click()
            until(lambda:'رحّب' in page.locator('#people-response').inner_text())
            def capture(request):
                if request.url.endswith('/api/control') and request.post_data_json.get('action')=='social_gift':gifts.append(request.post_data_json)
            page.on('request',capture)
            page.locator('#people-resource').select_option('food');page.locator('#people-quantity').fill('1');page.locator('#people-give').click()
            until(lambda:any(r['type']=='gift' for r in read()['history']))
            assert read('/api/scene')['economy']['balances']['food']==1
            first=read();assert first['history'][0]['type']=='gift';assert len(gifts)==1
            # The exact HTTP identity cannot deduct another resource.
            response=page.request.post(origin+'/api/control',headers=headers,data=gifts[0]);assert response.status==200
            assert read()['revision']==first['revision']
            response=page.request.post(origin+'/api/control',headers=headers,data={**gifts[0],'quantity':2});assert response.status==409
            assert read()['revision']==first['revision']
            page.locator('#people-kind').select_option('greeting')
            page.locator('#people-text').fill('<img src=x onerror="window.reputationXSS=true">')
            page.locator('#people-say').click();until(lambda:'<img' in page.locator('#people-history').inner_text())
            assert page.locator('#people-history img').count()==0 and not page.evaluate('Boolean(window.reputationXSS)')
            page.locator('#people-food').click();until(lambda:any(r.get('question_site') for r in read()['history']))
            page.locator('#people-observe').click();until(lambda:any(r['type']=='sighting' for r in read()['history']))
            # Same physical site, legitimate player speech via engine API. The
            # other face is farther in the canvas, so UI action stays disabled.
            command('social_speak','qa-threat-adel',recipient_id='adel',kind='threat',text='ابتعد عن طريقي.')
            command('social_speak','qa-request-adel',recipient_id='adel',kind='request_help',text='هل تساعدني؟')
            until(lambda:any(p['id']=='adel' and p['response'] and p['response']['reaction']=='refused' for p in read()['people']))
            page.locator('[data-person="adel"]').click()
            until(lambda:'رفض' in page.locator('#people-response').inner_text())
            assert page.locator('#people-say').is_disabled()
            page.locator('[data-person="salma"]').click()
            until(lambda:'نظر' in page.locator('#people-response').inner_text())
            page.screenshot(path=str(out/'reputation-desktop.png'))
            page.set_viewport_size({'width':390,'height':844})
            assert page.locator('#reputation-dialog').evaluate('(e)=>e.scrollWidth<=e.clientWidth+1')
            page.locator('#people-name').scroll_into_view_if_needed();page.screenshot(path=str(out/'reputation-mobile.png'))
            remembered=read()['history']
            page.reload();page.wait_for_function("()=>typeof document.getElementById('new-game').onclick==='function'")
            start('qa-freeze-reload');page.locator('#open-reputation').click()
            until(lambda:page.locator('[data-person="salma"]').count()==1)
            reloaded=read();assert reloaded['history']==remembered
            assert read('/api/scene')['economy']['balances']['food']==1
            # A real pending road blocks interactions, then current local
            # information changes on confirmed arrival without losing memory.
            page.locator('#close-reputation').click();page.set_viewport_size({'width':1440,'height':900})
            click_route(page,'[data-route="bakery-market"]')
            until(lambda:read('/api/scene')['player_travel'] is not None)
            page.keyboard.press('KeyR');until(lambda:'الوصول' in page.locator('#people-presence').inner_text())
            assert page.locator('#people-say').is_disabled();assert not read()['can_interact']
            page.screenshot(path=str(out/'reputation-waiting-arrival.png'))
            command('time','qa-complete-road',paused=False,speed=60)
            until(lambda:read('/api/scene')['location_id']=='bakery' and read('/api/scene')['player_travel'] is None)
            until(lambda:any(p['id']=='basim' and p['local'] for p in read()['people']))
            page.locator('[data-person="salma"]').click()
            until(lambda:'لا معلومات حالية' in page.locator('#people-facts').inner_text())
            assert page.locator('#people-say').is_disabled()
            remote=next(p for p in read()['people'] if p['id']=='salma')
            assert remote['profession'] is None and remote['activity'] is None and remote['last_seen']['site_id']=='market'
            page.screenshot(path=str(out/'reputation-remote-memory.png'))
            page.keyboard.press('Escape')
            until(lambda:read('/api/scene')['simulation']['paused'])
            frozen=read('/api/scene')['time_seconds'];page.wait_for_timeout(700)
            assert read('/api/scene')['time_seconds']==frozen
            assert not page.locator('#pause').is_hidden()
            assert not errors,errors
            result={'chrome':browser.version,'world':'existing village; actual delivery at170; real paid food',
                    'nearby_UI_speech_gift_food_and_look':True,'different_observed_responses':True,
                    'late_market_close_preserves_new_movement':True,
                    'distant_before_real_approach_disabled':True,
                    'gift_exact_retry_and_changed_rejection':True,'history_survives_reload':True,
                    'remote_current_facts_hidden':True,'arrival_and_proximity_gates':True,
                    'player_HTML_rendered_as_text':True,'Esc_stops_world':True,'mobile_width':390,
                    'gift_receipt':next(r for r in first['history'] if r['type']=='gift'),'page_errors':errors}
            (out/'reputation-chrome.json').write_text(json.dumps(result,ensure_ascii=False,indent=2),encoding='utf8')
            print(json.dumps(result,ensure_ascii=True),flush=True);browser.close()
    finally:server.shutdown();thread.join(timeout=10);server.server_close()
    total=lambda state:sum(resources.get('coin_copper',0) for resources in state['resources'].values())
    assert total(server.before)==total(server.after)==12
    assert server.after['resources'][PLAYER]['food']==1


if __name__=='__main__':main()
