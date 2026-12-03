"""Installed Chrome and real SQLite travel; deterministic engine pulses, no teleports.

The server fixture only advances the existing engine on its owning thread, like
news_browser_probe. Browser actions select every destination and control camera.
"""
import json
from pathlib import Path
import sys
import time
from playwright.sync_api import sync_playwright,Error as PlaywrightError
from news_browser_probe import ProbeServer
from threading import Thread

ROOT=Path(__file__).resolve().parents[1]
OUT=ROOT/'artifacts'


def main():
    OUT.mkdir(exist_ok=True)
    server=ProbeServer();thread=Thread(target=server.serve_forever,daemon=True);thread.start()
    try:
        with sync_playwright() as pw:
            browser=pw.chromium.launch(channel='chrome',headless=True)
            page=browser.new_page(viewport={'width':1440,'height':900},has_touch=True)
            latest,errors,commands,world={},{},[],{}
            page.add_init_script("""(()=>{const f=CanvasRenderingContext2D.prototype.fillRect;
              CanvasRenderingContext2D.prototype.fillRect=function(x,y,w,h){
                if(this.canvas.id==='world'&&this.fillStyle==='#d5c484'&&w===18&&h===1)
                  window.__atlasAvatar={x:x+9,y:y-6};return f.call(this,x,y,w,h);};})()""")
            page.on('pageerror',lambda e:errors.update({str(e):True}))
            def capture(response):
                if response.status!=200 or response.url.rsplit('/',1)[-1] not in ('atlas','scene','control'):return
                try:data=response.json()
                except PlaywrightError as exc:
                    # Chrome discards bodies of reads in flight during reload.
                    if 'No resource with given identifier' in str(exc) or 'navigated away' in str(exc):return
                    raise
                if response.url.endswith('/api/atlas'):latest.update(data)
                else:world.update(data)
            page.on('response',capture)
            page.on('request',lambda r:commands.append(r.post_data_json) if r.url.endswith('/api/control') else None)
            page.goto(f'http://127.0.0.1:{server.server_port}/')
            page.wait_for_function("()=>typeof document.getElementById('new-game').onclick==='function'")
            page.locator('#new-game').click();page.locator('#enter-village').click()
            page.wait_for_function("()=>document.getElementById('world-clock-status').textContent.includes('جارٍ')")
            def until(predicate):
                end=time.monotonic()+30
                while time.monotonic()<end:
                    page.wait_for_timeout(70)
                    if predicate():return
                page.screenshot(path=str(OUT/'atlas-failure.png'))
                raise AssertionError('Atlas condition failed: '+json.dumps(latest,ensure_ascii=True))
            def opened():
                page.locator('#open-atlas').click()
                until(lambda:page.locator('#atlas-location').inner_text()!='' and not page.locator('#atlas-status').inner_text().startswith('جارٍ'))
            def discovered():return {p['id'] for p in latest['places'] if p['discovered']}
            def select(place):
                page.locator('#atlas-destination').select_option(place)
            def go(place):
                select(place);page.locator('#atlas-go').click()
                until(lambda:latest.get('target_id')==place and bool(latest.get('journey')))
            def walk_x(target):
                end=time.monotonic()+6
                while True:
                    delta=target-page.evaluate('window.__atlasAvatar.x')
                    # Server movement is recorded in 100 ms engine ticks, so
                    # exact fractional-pixel targets may fall between poses.
                    if abs(delta)<9:return
                    assert time.monotonic()<end,('Keyboard approach blocked',{
                        'avatar':page.evaluate('window.__atlasAvatar'),
                        'movement':world.get('movement_view'),'scene_navigation':world.get('navigation'),
                        'controller':server.bridge.locomotion.__dict__,'errors':list(errors)})
                    page.locator('#world').focus();key='KeyD' if delta>0 else 'KeyA'
                    page.keyboard.down(key);page.wait_for_timeout(min(100,max(20,(abs(delta)-1)/82*1000)));page.keyboard.up(key)
                    page.wait_for_timeout(50)
            until(lambda:bool(world.get('people')) and page.evaluate('Boolean(window.__atlasAvatar)'))
            assert any(p['x']==518 and p['y']==432 for p in world['people'])
            walk_x(500);until(lambda:page.locator('#inspect-person').is_enabled())
            information=page.locator('#inspect-person');label=information.inner_text();node=information.element_handle()
            for x in (492,500,492):
                walk_x(x)
                assert information.is_enabled() and information.inner_text()==label, {
                    'target_x':x,'pose':page.evaluate('window.__atlasAvatar'),
                    'initial_label':label,'label':information.inner_text(),'disabled':information.is_disabled(),
                    'location':world.get('location_id'),'navigation':world.get('navigation'),'people':world.get('people')}
                assert node.evaluate('(e)=>e.isConnected')
            walk_x(430);until(lambda:information.is_disabled())
            opened()
            assert discovered()=={'market'}
            assert {p['id'] for p in latest['places']}=={'market','bakery','home','iron_mine'}
            assert next(p for p in latest['places'] if p['id']=='iron_mine')['discovered'] is False
            assert not {'smithy','charcoal_kiln','lumberyard'} & {p['id'] for p in latest['places']}
            initial_revision=latest['revision'];page.wait_for_timeout(700)
            assert latest['revision']==initial_revision,'Map reads must not mutate the paused pulse fixture'
            assert latest['simulation']['speed']==60
            fog=lambda:page.evaluate("()=>document.getElementById('atlas-fog').getContext('2d').getImageData(135,188,1,1).data[3]")
            assert fog()>0
            page.locator('#atlas-zoom-in').click()
            until(lambda:float(page.locator('#atlas-viewport').get_attribute('data-zoom'))>1)
            viewport=page.locator('#atlas-viewport');box=viewport.bounding_box()
            page.mouse.move(box['x']+box['width']/2,box['y']+box['height']/2)
            page.mouse.wheel(0,-100)
            page.wait_for_timeout(100)
            before=viewport.get_attribute('data-pan')
            page.mouse.down();page.mouse.move(box['x']+box['width']/2+70,box['y']+box['height']/2+30,steps=5);page.mouse.up()
            until(lambda:viewport.get_attribute('data-pan')!=before)
            before=viewport.get_attribute('data-pan');viewport.focus();page.keyboard.press('ArrowLeft')
            until(lambda:viewport.get_attribute('data-pan')!=before)
            page.locator('#atlas-fit').click()
            until(lambda:float(viewport.get_attribute('data-zoom'))==1)
            page.screenshot(path=str(OUT/'atlas-initial.png'))
            go('bakery')
            trip=latest['journey'];assert trip['due']-trip['start']==40
            assert discovered()=={'market'}
            assert 'بانتظار تأكيد الوصول' in page.locator('#atlas-status').inner_text()
            page.keyboard.press('KeyM');assert page.locator('#atlas-dialog').is_hidden()
            until(lambda:page.locator('#area-transition').is_visible())
            assert page.locator('#travel-routes button').count()==3
            assert page.locator('#travel-routes button:disabled').count()==3
            until(lambda:page.locator('#inspect-person').is_visible() and page.locator('#inspect-person').is_disabled())
            assert 'بانتظار تأكيد الوصول' in page.locator('#inspect-person').inner_text()
            page.locator('#world').focus();page.keyboard.press('KeyM')
            server.step(39);until(lambda:latest['time_seconds']==39)
            assert discovered()=={'market'}
            marker=page.locator('[data-place="bakery"]');assert marker.get_attribute('data-discovered')=='false'
            server.step(1);until(lambda:'bakery' in discovered())
            assert fog()==0
            assert marker.get_attribute('data-discovered')=='true'
            select('home');quote=next(q for q in latest['quotes'] if q['destination']=='home')
            assert quote['seconds']==130 and quote['route_ids']==['bakery-market','home-market']
            go('home');server.step(85);until(lambda:latest['time_seconds']==125)
            # Close halfway through the second leg: the avatar must use that
            # leg's actual origin, not the original map-click position.
            page.keyboard.press('KeyM')
            until(lambda:world.get('time_seconds')==125 and world.get('player_travel',{}).get('origin')=='market')
            expected=page.evaluate("async s=>(await import('/navigation.mjs')).journeyPosition(s.player_travel,s.sites,s.time_seconds)",world)
            until(lambda:page.evaluate('p=>Math.hypot(window.__atlasAvatar.x-p.x,window.__atlasAvatar.y-p.y)<4',expected))
            page.keyboard.press('KeyM')
            server.step(44);until(lambda:latest['time_seconds']==169)
            assert 'home' not in discovered() and latest['journey']['due']==170
            server.step(1);until(lambda:'home' in discovered() and not latest.get('journey'))
            assert latest['location_id']=='home'
            page.screenshot(path=str(OUT/'atlas-arrived.png'))
            # A reload preserves session discoveries, not a separate save system.
            page.reload();page.wait_for_function("()=>typeof document.getElementById('new-game').onclick==='function'")
            page.locator('#new-game').click();page.locator('#enter-village').click();opened()
            assert {'market','bakery','home'}<=discovered()
            select('farm');go('farm');server.step(190)
            until(lambda:latest['location_id']=='farm' and not latest.get('journey'))
            select('glade')
            assert next(q for q in latest['quotes'] if q['destination']=='glade')['seconds']==20
            assert page.locator('#atlas-go').is_disabled()
            assert 'بوابة' in page.locator('#atlas-go').inner_text()
            # Narrow touch screen: same map and destination, no horizontal overflow.
            page.set_viewport_size({'width':390,'height':844});page.locator('#atlas-fit').click()
            page.locator('#atlas-zoom-in').click();page.wait_for_timeout(100)
            before=viewport.get_attribute('data-pan');box=viewport.bounding_box()
            cdp=page.context.new_cdp_session(page)
            x=box['x']+box['width']/2;y=box['y']+box['height']/2
            for kind,points in [('touchStart',[{'x':x,'y':y}]),('touchMove',[{'x':x+35,'y':y+15}]),('touchEnd',[])]:
                cdp.send('Input.dispatchTouchEvent',{'type':kind,'touchPoints':points})
            until(lambda:viewport.get_attribute('data-pan')!=before)
            assert page.evaluate("()=>document.getElementById('atlas-dialog').scrollWidth<=390")
            page.screenshot(path=str(OUT/'atlas-mobile.png'))
            page.keyboard.press('Escape');assert page.locator('#atlas-dialog').is_hidden()
            assert not errors,errors
            summary={'chrome':browser.version,'real_road_seconds':{'market_bakery':40,'bakery_home':130,'home_farm':190,'farm_glade':20},
                     'no_early_arrival':True,'confirmed_fog':True,'read_only_atlas':True,'session_reload_discovery':True,
                     'm_and_button':True,'zoom_wheel_drag_keys_touch':True,'mobile_width':390,
                     'arrival_options_visible_disabled':True,'existing_combat_gate_retained':True,
                     'keyboard_information_boundary_stable':True,
                     'second_leg_avatar_uses_confirmed_origin':True,
                     'map_commands':[c for c in commands if c['action']=='map_travel'],'page_errors':list(errors)}
            (OUT/'atlas-chrome.json').write_text(json.dumps(summary,indent=2),encoding='utf-8')
            print(json.dumps(summary,ensure_ascii=True));page.remove_listener('response',capture);browser.close()
    finally:
        server.shutdown();thread.join();server.server_close()


if __name__=='__main__':main()
