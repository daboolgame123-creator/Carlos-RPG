"""Before/after evidence: held time response must not stop local movement."""
from pathlib import Path
import json
import subprocess
import sys
import time
import urllib.request
from playwright.sync_api import sync_playwright

ROOT=Path(__file__).resolve().parents[1]
def main():
    process=subprocess.Popen([sys.executable,str(ROOT/'run.py'),'--no-browser','--port','8766'],stdout=subprocess.PIPE)
    held=[]
    try:
        for _ in range(100):
            try:urllib.request.urlopen('http://127.0.0.1:8766/',timeout=1).close();break
            except OSError:time.sleep(.1)
        with sync_playwright() as pw:
            browser=pw.chromium.launch(channel='chrome',headless=True)
            page=browser.new_page(viewport={'width':1440,'height':900})
            errors=[];page.on('pageerror',lambda e:errors.append(str(e)))
            page.goto('http://127.0.0.1:8766/')
            page.wait_for_function("()=>typeof document.getElementById('new-game').onclick==='function'")
            page.locator('#new-game').click();page.locator('#selection').wait_for(state='visible')
            page.locator('#enter-village').click()
            page.locator('#clock-toggle').filter(has_text='إيقاف الزمن').wait_for()
            page.locator('#clock-toggle').click();page.locator('#bridge-status').filter(has_text='الزمن متوقف').wait_for()
            page.route('**/api/control',lambda route:held.append(route))
            page.locator('#time-speed').select_option('60')
            for _ in range(40):
                if held:break
                page.wait_for_timeout(25)
            assert held,'Time request must be held for this diagnostic'
            page.locator('#world').focus();page.wait_for_timeout(100)
            page.evaluate('()=>{window.__probeFrames=[];let last=performance.now();function tick(n){window.__probeFrames.push(n-last);last=n;requestAnimationFrame(tick)}requestAnimationFrame(tick)}')
            before=page.locator('#world').evaluate('(e)=>e.toDataURL()')
            page.keyboard.down('KeyD');page.wait_for_timeout(320);page.keyboard.up('KeyD');page.wait_for_timeout(60)
            after=page.locator('#world').evaluate('(e)=>e.toDataURL()')
            data={'moved_while_control_pending':before!=after,
                  'raf_frames':page.evaluate('window.__probeFrames.length'),
                  'max_raf_gap_ms':round(page.evaluate('Math.max(...window.__probeFrames)'),2)}
            if '--expect-moving' in sys.argv:assert data['moved_while_control_pending'],data
            assert not errors,errors
            out=ROOT/'artifacts';out.mkdir(exist_ok=True)
            (out/('movement-after.json' if '--expect-moving' in sys.argv else 'movement-before.json')).write_text(json.dumps(data,indent=2),encoding='utf-8')
            print(json.dumps(data),flush=True)
            for route in held:route.abort()
            browser.close()
    finally:
        process.terminate();process.wait(timeout=10)

if __name__=='__main__':main()
