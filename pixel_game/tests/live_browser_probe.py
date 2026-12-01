"""Actual Chrome PIXEL-03 acceptance; no engine test hooks or fake NPCs."""
from pathlib import Path
import subprocess
import sys
import time
import urllib.request
from playwright.sync_api import sync_playwright

ROOT=Path(__file__).resolve().parents[1]
OUT=ROOT/'artifacts'

def main():
    OUT.mkdir(exist_ok=True)
    server=subprocess.Popen([sys.executable,str(ROOT/'run.py'),'--no-browser','--port','8766'],stdout=subprocess.PIPE)
    try:
        for _ in range(100):
            try:
                urllib.request.urlopen('http://127.0.0.1:8766/',timeout=1).close();break
            except OSError:time.sleep(.1)
        else:raise RuntimeError('Local server did not start')
        with sync_playwright() as pw:
            browser=pw.chromium.launch(channel='chrome',headless=True)
            page=browser.new_page(viewport={'width':1440,'height':900})
            errors=[];requests=[]
            page.on('pageerror',lambda e:errors.append(str(e)))
            page.on('request',lambda r:requests.append((r.method,r.url)) if '/api/' in r.url else None)
            page.goto('http://127.0.0.1:8766/')
            page.wait_for_function("()=>typeof document.getElementById('new-game').onclick==='function'")
            page.locator('#new-game').wait_for();page.wait_for_timeout(200)
            page.screenshot(path=str(OUT/'03-menu.png'))
            page.locator('#controls').click();assert page.locator('#help').evaluate('(e)=>e.open')
            page.locator('#close-help').click();page.locator('#new-game').click()
            assert page.locator('.class-card').count()==4
            for c in ['goblin','mage','ranger','warrior']:
                button=page.locator(f'[data-class="{c}"] button');button.click();assert button.get_attribute('aria-pressed')=='true'
            page.screenshot(path=str(OUT/'03-classes.png'))
            page.locator('#enter-village').click()
            page.locator('#bridge-status').filter(has_text='متصل').wait_for()
            def scene():
                return page.evaluate("async()=>{const token=document.querySelector('meta[name=carlos-read-token]').content;return(await fetch('/api/scene',{headers:{'X-Carlos-Read':token}})).json()}")
            def until(predicate,seconds=30,interval=200):
                deadline=time.monotonic()+seconds
                while time.monotonic()<deadline:
                    view=scene()
                    if predicate(view):return view
                    page.wait_for_timeout(interval)
                raise AssertionError('Engine/UI condition did not become true')
            def pause_clock():
                if not scene()['simulation']['paused']:
                    page.locator('#clock-toggle').filter(has_text='إيقاف الزمن').click()
                page.locator('#bridge-status').filter(has_text='الزمن متوقف').wait_for()
                return until(lambda v:v['simulation']['paused'])
            def frame():return page.locator('#world').evaluate('(e)=>e.toDataURL()')
            pause_clock();baseline=scene()
            assert {p['id'] for p in baseline['people']}=={'adel','salma','omar','layla'}
            page.locator('#world').focus();page.keyboard.press('KeyE')
            assert not page.locator('#person-dialog').evaluate('(e)=>e.open')
            page.keyboard.down('KeyD');page.wait_for_timeout(160);page.keyboard.up('KeyD');page.wait_for_timeout(100)
            page.keyboard.press('KeyE');page.locator('#person-name').wait_for(state='visible')
            person=next(p for p in baseline['people'] if p['name']==page.locator('#person-name').inner_text())
            assert page.locator('#person-profession').inner_text()==person['profession']
            assert page.locator('#person-activity').inner_text()==person['activity']
            page.screenshot(path=str(OUT/'03-person-night.png'))
            page.keyboard.press('Escape');assert scene()['revision']==baseline['revision']
            # Original movement/collision acceptance, with a bounded polling rate.
            # The inn collision brings the river into view. Suppress ambient
            # water shimmer while comparing paused collision frames.
            page.emulate_media(reduced_motion='reduce');page.wait_for_timeout(100)
            request_start=len(requests)
            before=frame();page.keyboard.down('ArrowRight');page.wait_for_timeout(2200)
            blocked=frame();page.wait_for_timeout(350);assert frame()==blocked
            page.keyboard.up('ArrowRight');assert before!=blocked
            assert sum(method=='POST' for method,_ in requests[request_start:])==0
            assert len(requests)-request_start<=8,'Rendering must not request every frame'
            assert scene()['revision']==baseline['revision']
            # Return the camera away from the river before checking NPC pixels.
            page.keyboard.down('ArrowLeft');page.wait_for_timeout(1700);page.keyboard.up('ArrowLeft')
            page.emulate_media(reduced_motion='no-preference');page.wait_for_timeout(100);blocked=frame()
            # Real idle NPC arrival/departure: Huda's scheduled delivery round.
            page.locator('#time-speed').select_option('60')
            page.locator('#clock-toggle').filter(has_text='استئناف').click()
            moving=until(lambda v:any(m['actor_id']=='huda' for m in v['motions']))
            assert moving['time_seconds']>baseline['time_seconds']
            assert moving['location_id']=='market'
            assert all(m['origin']=='market' for m in moving['motions'])
            # Polling + interpolation deliberately lag the engine by one sample.
            # Observe actual canvas pixels across that bounded display window.
            deadline=time.monotonic()+3
            while time.monotonic()<deadline and frame()==blocked:
                page.wait_for_timeout(30)
            assert frame()!=blocked,'Actual scheduled NPC movement must change the rendered world'
            page.screenshot(path=str(OUT/'03-living-village.png'))
            pause_clock()
            # Explicit route still sends ONE adjacent trip. PIXEL-04's dedicated
            # gate suite walks through every actual named F gate in both ways.
            start=scene();page.locator('[data-route="home-market"]').click()
            travelling=until(lambda v:v['player_travel'] is not None)
            trip=travelling['player_travel'];assert trip['origin']=='market'
            assert travelling['location_id'] is None
            page.wait_for_timeout(350);assert scene()['time_seconds']==travelling['time_seconds']
            page.locator('#clock-toggle').filter(has_text='استئناف').click()
            arrived=until(lambda v:v['player_travel'] is None and v['location_id']==trip['destination'])
            page.locator('#engine-location').filter(has_text=arrived['location_name']).wait_for()
            assert arrived['time_seconds']>=trip['due']
            page.screenshot(path=str(OUT/'03-arrival.png'))
            page.keyboard.press('Escape');page.locator('#pause').wait_for(state='visible')
            stopped=until(lambda v:v['simulation']['paused'])
            page.wait_for_timeout(600);assert scene()['time_seconds']==stopped['time_seconds']
            page.locator('#resume').click();until(lambda v:not v['simulation']['paused'] and v['time_seconds']>stopped['time_seconds'])
            page.evaluate("window.dispatchEvent(new Event('blur'))")
            assert page.locator('#pause').is_visible();until(lambda v:v['simulation']['paused'])
            page.locator('#resume').click();pause_clock()
            # Let the genuine engine reach daylight; never inject a fake clock.
            if '--skip-daylight' not in sys.argv:
                page.locator('#time-speed').select_option('3600')
                page.locator('#clock-toggle').filter(has_text='استئناف').click()
                daytime=until(lambda v:v['time_seconds']>=28800,seconds=180,interval=1000)
                page.locator('#sim-time').filter(has_text='نهار').wait_for()
                page.screenshot(path=str(OUT/'03-daylight.png'))
                assert daytime['simulation']['error'] is None
                pause_clock()
            # Switching appearance after actual travel must retain the engine site.
            site_before=scene()['location_id']
            page.keyboard.press('Escape');page.locator('#change-class').click()
            page.locator('[data-class="goblin"] button').click();page.locator('#enter-village').click()
            page.locator('#hud-class').filter(has_text='الكوبلن').wait_for()
            until(lambda v:v['location_id']==site_before and not v['simulation']['paused'])
            pause_clock();page.locator('#world').focus();class_frame=frame()
            page.keyboard.down('KeyD');page.wait_for_timeout(200);page.keyboard.up('KeyD');page.wait_for_timeout(100)
            assert frame()!=class_frame,'Changed class must remain mobile at the actual engine site'
            # Failure clears current information; successful refresh recovers.
            page.route('**/api/scene',lambda r:r.abort());page.locator('#refresh-scene').click()
            page.locator('#bridge-status').filter(has_text='تعذرت').wait_for()
            assert page.locator('#inspect-person').is_hidden()
            page.unroute('**/api/scene');page.locator('#refresh-scene').click()
            page.locator('#bridge-status').filter(has_text='متصل').wait_for()
            for size in [{'width':1024,'height':768},{'width':390,'height':844}]:
                page.set_viewport_size(size);assert page.evaluate('document.documentElement.scrollWidth<=innerWidth')
            page.screenshot(path=str(OUT/'03-narrow.png'))
            assert not errors,errors
            browser.close()
        daylight_result='daylight skipped in targeted rerun' if '--skip-daylight' in sys.argv else 'actual daylight after8h'
        print('PASS Chrome PIXEL-03 regression: menus/classes, source information/E, collisions, <=2Hz reads, real idle Huda trip, route/engine travel and due arrival, speed, pause/resume/focus loss, '+daylight_result+', class switch after travel, reconnect, 3 viewports',flush=True)
    finally:
        server.terminate();server.wait(timeout=10)

if __name__=='__main__':main()
