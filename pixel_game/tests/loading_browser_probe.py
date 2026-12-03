"""Delayed, rejected and real journeys: no false progress or stuck indicator."""
import json
from pathlib import Path
import sys
from threading import Thread
import time
from playwright.sync_api import sync_playwright
from performance_browser_probe import ProbeServer

ROOT=Path(__file__).resolve().parents[1];OUT=ROOT/'artifacts'


def main():
    OUT.mkdir(exist_ok=True)
    server=ProbeServer(('127.0.0.1',0));server.operations=[]
    thread=Thread(target=server.serve_forever,daemon=True);thread.start()
    try:
        limit=time.monotonic()+60
        while not getattr(server,'ready',False):
            assert thread.is_alive() and time.monotonic()<limit
            time.sleep(.05)
        with sync_playwright() as pw:
            browser=pw.chromium.launch(channel='chrome',headless=True)
            page=browser.new_page(viewport={'width':1440,'height':900});view={};errors=[];held=[]
            page.on('pageerror',lambda e:errors.append(str(e)))
            def capture(r):
                if r.status==200 and any(r.url.endswith(p) for p in ('/api/scene','/api/control','/api/combat/input')):
                    data=r.json()
                    if 'combat_view' in data:view.update(data['combat_view'])
                    elif 'combat' in data:view.update(data)
            page.on('response',capture)
            page.add_init_script('''(()=>{const fill=CanvasRenderingContext2D.prototype.fillRect;
              CanvasRenderingContext2D.prototype.fillRect=function(x,y,w,h){
                if(this.canvas.id==='world'&&this.fillStyle==='#d5c484'&&w===18&&h===1)window.__avatar={x:x+9,y:y-6};return fill.call(this,x,y,w,h)};
            })()''')
            origin=f'http://127.0.0.1:{server.server_port}';page.goto(origin)
            page.wait_for_function("()=>typeof document.getElementById('new-game').onclick==='function'")
            page.locator('#new-game').click();page.locator('#enter-village').click()
            def until(test,seconds=35):
                deadline=time.monotonic()+seconds
                while time.monotonic()<deadline:
                    if test():return
                    page.wait_for_timeout(80)
                raise AssertionError('Loading UI condition did not arrive: '+json.dumps({
                    'combat':view.get('combat'),'location':view.get('location_id'),
                    'world_time':view.get('world_time'),'traveling':view.get('traveling'),
                    'transition':view.get('transition'),'simulation':view.get('simulation'),
                    'bridge_error':server.bridge.error,'combat_error':server.bridge.combat.error,
                    'locomotion_error':server.bridge.locomotion.error},ensure_ascii=False))
            until(lambda:bool(view.get('gear')))
            def axis(key,axis,target,positive):
                page.locator('#world').focus();page.keyboard.down(key)
                try:until(lambda:(page.evaluate('window.__avatar')[axis]>=target if positive else page.evaluate('window.__avatar')[axis]<=target),15)
                finally:page.keyboard.up(key)
            axis('KeyD','x',800,True);axis('KeyW','y',320,False);axis('KeyD','x',925,True)
            def intercept(route):
                if route.request.post_data_json.get('action')=='combat_enter':held.append(route)
                else:route.continue_()
            page.route('**/api/control',intercept)
            # Explicit rejection ends both indicators and leaves the world at farm.
            page.locator('#enter-combat').click();until(lambda:len(held)==1)
            assert page.locator('#area-transition').is_visible()
            page.wait_for_timeout(350);assert page.locator('#local-busy').is_visible()
            assert 'تأكيد بدء' in page.locator('#transition-status').inner_text()
            assert view['location_id']=='farm' and not view['traveling']
            assert '%' not in page.locator('#area-transition').inner_text()
            page.screenshot(path=str(OUT/'performance-transition-request.png'))
            page.set_viewport_size({'width':390,'height':844})
            assert page.evaluate('document.documentElement.scrollWidth<=innerWidth')
            page.screenshot(path=str(OUT/'performance-transition-mobile.png'))
            page.set_viewport_size({'width':1440,'height':900})
            held.pop().fulfill(status=409,content_type='application/json',body='{}')
            until(lambda:page.locator('#area-transition').is_hidden() and page.locator('#local-busy').is_hidden())
            assert view['location_id']=='farm' and not view['traveling']
            # Then the same actual gate starts its existing twenty-second road.
            page.locator('#enter-combat').click();until(lambda:len(held)==1);held.pop().continue_()
            until(lambda:bool(view.get('transition')))
            assert view['transition']['due']-view['transition']['start']==20
            assert view['combat']['status']=='village'
            assert page.locator('#area-transition').is_visible()
            page.keyboard.press('Escape');until(lambda:view['simulation']['paused'] and view['combat']['paused'])
            until(lambda:'متوقف' in page.locator('#transition-status').inner_text())
            before=view['world_time'];text=page.locator('#transition-status').inner_text();page.wait_for_timeout(700)
            assert view['world_time']==before and page.locator('#transition-status').inner_text()==text
            assert page.locator('#pause').is_visible()
            page.screenshot(path=str(OUT/'performance-transition-paused.png'))
            page.locator('#resume').click()
            # ``status == active`` remains true during a combat pause; wait for
            # the authoritative acknowledgments from both clocks before leave.
            until(lambda:view['combat']['status']=='active' and view['location_id']=='glade'
                  and not view['simulation']['paused'] and not view['combat']['paused']
                  and not view['traveling'])
            until(lambda:page.locator('#area-transition').is_hidden())
            assert not view['traveling']
            page.locator('#combat-return').click()
            until(lambda:view['combat']['status']=='returning' and view['traveling'])
            assert page.locator('#area-transition').is_visible()
            until(lambda:view['combat']['status']=='village' and view['location_id']=='farm'
                  and not view['traveling'])
            until(lambda:page.locator('#area-transition').is_hidden() and page.locator('#local-busy').is_hidden())
            assert not errors,errors
            result={'chrome':browser.version,'slow_request_indicator':True,'no_percentage_or_pretend_arrival':True,
                    'rejected_request_cleans_both_indicators':True,'actual_road_seconds':20,'Esc_freezes_actual_road':True,
                    'pause_controls_visible_above_transition':True,'arrival_and_return_confirmed':True,
                    'mobile_width':390,'page_errors':errors}
            (OUT/'performance-loading-chrome.json').write_text(json.dumps(result,indent=2),encoding='utf8')
            print(json.dumps(result),flush=True);browser.close()
    finally:server.shutdown();thread.join(timeout=15);server.server_close()


if __name__=='__main__':main()
