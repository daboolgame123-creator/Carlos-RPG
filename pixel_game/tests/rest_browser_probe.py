"""Actual UI duration, automatic speed, cancellation, pause and completion."""
import json
from pathlib import Path
import sys
from threading import Thread
import time
from playwright.sync_api import sync_playwright
from browser_clock import select_world_speed

ROOT=Path(__file__).resolve().parents[1]
sys.path.insert(0,str(ROOT))
from run import GameHTTPServer


def main():
    server=GameHTTPServer(('127.0.0.1',0))
    thread=Thread(target=server.serve_forever,daemon=True)
    thread.start()
    out=ROOT/'artifacts';out.mkdir(exist_ok=True)
    try:
        with sync_playwright() as pw:
            browser=pw.chromium.launch(channel='chrome',headless=True)
            page=browser.new_page(viewport={'width':1440,'height':900})
            errors=[];latest={};completed=[]
            page.on('pageerror',lambda error:errors.append(str(error)))
            def capture(response):
                if response.status==200 and any(response.url.endswith(p) for p in ('/api/scene','/api/control')):
                    data=response.json()
                    if data.get('format')=='carlos-pixel-read-v1':latest.update(data)
                    if response.request.method=='POST':completed.append((response.request.post_data_json,data))
            page.on('response',capture)
            def until(predicate,seconds=60):
                deadline=time.monotonic()+seconds
                while time.monotonic()<deadline:
                    page.wait_for_timeout(70)
                    if predicate():return
                raise AssertionError('Rest UI timed out: '+str(latest.get('economy',{}).get('rest')))
            page.goto(f'http://127.0.0.1:{server.server_port}/')
            page.wait_for_function("()=>typeof document.getElementById('new-game').onclick==='function'")
            page.evaluate("async()=>{const r=await fetch('/api/scene',{headers:{'X-Carlos-Read':document.querySelector('meta[name=carlos-read-token]').content}});if(!r.ok)throw Error('initial scene');return r.json()}")
            until(lambda:bool(latest))
            assert latest['time_seconds']==0 and latest['clock_origin_seconds']==21600
            assert latest['simulation']['speed']==60
            page.locator('#new-game').click();page.locator('#enter-village').click()
            until(lambda:bool(latest.get('economy',{}).get('equipment_configured')))
            assert '06:' in page.locator('#sim-time').inner_text()
            select_world_speed(page,'600')
            until(lambda:any(c.get('action')=='time' and d.get('simulation',{}).get('speed')==600 for c,d in completed))
            page.locator('#open-economy').click()
            page.locator('[data-field="rest-duration"]').select_option('7200')
            page.locator('[data-economy-action="rest"]').click()
            until(lambda:latest.get('economy',{}).get('rest') is not None)
            rest=latest['economy']['rest']
            assert rest['duration_seconds']==7200 and rest['previous_speed']==600
            assert latest['simulation']['speed']==3600 and not latest['simulation']['paused']
            assert page.locator('[data-economy-action="rest_cancel"]').is_visible()
            assert page.locator('#time-speed').is_disabled()
            page.screenshot(path=str(out/'world01-rest-active.png'))
            page.locator('[data-economy-action="rest_cancel"]').click()
            until(lambda:latest.get('economy',{}).get('rest') is None)
            assert latest['simulation']['speed']==600
            page.locator('[data-field="rest-duration"]').select_option('1800')
            page.locator('[data-economy-action="rest"]').click()
            until(lambda:latest.get('economy',{}).get('rest') is not None)
            start=latest['economy']['rest']['start'];due=latest['economy']['rest']['due']
            until(lambda:latest.get('economy',{}).get('rest') is None,120)
            assert latest['time_seconds']>=due and latest['simulation']['speed']==600
            page.screenshot(path=str(out/'world01-rest-complete.png'))
            page.locator('#close-economy').click()
            page.keyboard.press('Escape')
            until(lambda:page.locator('#pause').is_visible())
            page.locator('#resume').click()
            until(lambda:any(c.get('action')=='time' and c.get('paused') is False and c.get('speed')==600 for c,d in completed[-4:]))
            assert not errors,errors
            report={'clock_origin_seconds':21600,'initial_speed':60,'selected_duration':7200,
                'rest_speed':3600,'cancel_restored_speed':600,'completed_start':start,'completed_due':due,
                'completed_elapsed':due-start,'resume_preserved_speed':600,'page_errors':errors}
            page.set_viewport_size({'width':390,'height':844})
            page.locator('#open-economy').click()
            page.screenshot(path=str(out/'world01-rest-mobile.png'))
            (out/'world01-rest-browser.json').write_text(json.dumps(report,indent=2),encoding='utf8')
            print(json.dumps(report),flush=True)
            browser.close()
    finally:
        server.shutdown();thread.join(10);server.server_close()


if __name__=='__main__':main()
