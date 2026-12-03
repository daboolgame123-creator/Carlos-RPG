"""Optional QA dependency: Playwright + installed Chrome; never a game dependency.

python pixel_game/tests/browser_probe.py
"""
from pathlib import Path
import subprocess
import sys
import time
import urllib.request

from playwright.sync_api import sync_playwright
from browser_clock import refresh_scene

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / 'artifacts'


def main():
    OUT.mkdir(exist_ok=True)
    server = subprocess.Popen([sys.executable, str(ROOT / 'run.py'), '--no-browser', '--port', '8766'], stdout=subprocess.PIPE)
    errors = []
    scene_requests=[]
    try:
        for _ in range(80):
            try:
                urllib.request.urlopen('http://127.0.0.1:8766/', timeout=1).close()
                break
            except OSError:
                time.sleep(.1)
        else:
            raise RuntimeError('Server did not start')
        with sync_playwright() as pw:
            browser = pw.chromium.launch(channel='chrome', headless=True)
            page = browser.new_page(viewport={'width':1440,'height':900}, device_scale_factor=1)
            page.on('pageerror', lambda error: errors.append(str(error)))
            page.on('request', lambda request: scene_requests.append(request.url) if '/api/scene' in request.url else None)
            page.goto('http://127.0.0.1:8766/')
            page.locator('#new-game').wait_for()
            page.wait_for_timeout(250)
            page.screenshot(path=str(OUT/'01-menu.png'))
            page.locator('#controls').click()
            assert page.locator('#help').evaluate('(e)=>e.open')
            page.locator('#close-help').click()
            page.locator('#new-game').click()
            assert page.locator('.class-card').count() == 4
            for class_id in ['ranger','mage','goblin','warrior']:
                button = page.locator(f'[data-class="{class_id}"] button')
                button.click()
                assert button.get_attribute('aria-pressed') == 'true'
            page.screenshot(path=str(OUT/'02-classes.png'))
            page.locator('#enter-village').click()
            page.wait_for_timeout(250)
            assert page.locator('#hud-class').inner_text() == 'المحارب'
            assert page.locator('#world').evaluate('(e)=>e===document.activeElement')
            page.locator('#bridge-status').filter(has_text='متصل').wait_for(state='attached')
            def engine_scene():
                return page.evaluate("async()=>{const token=document.querySelector('meta[name=carlos-read-token]').content;return (await fetch('/api/scene',{headers:{'X-Carlos-Read':token}})).json()}")
            baseline=engine_scene()
            assert {p['id'] for p in baseline['people']}=={'adel','salma','omar','layla'}
            assert page.locator('#sim-time').inner_text()=='اليوم 1 · 00:00:00'
            assert page.locator('#hud-health').inner_text()==f"صحة المحرك {baseline['player_hp']['current']} / {baseline['player_hp']['max']}"
            assert page.evaluate("async people=>{const {canStand}=await import('/core.mjs');return people.every(p=>canStand(p.x,p.y))}",baseline['people'])
            # Approach the nearest real resident, open real public information.
            page.keyboard.press('KeyE')
            assert not page.locator('#person-dialog').evaluate('(e)=>e.open'), 'Distant interaction must fail'
            page.keyboard.down('KeyD');page.wait_for_timeout(150);page.keyboard.up('KeyD')
            page.wait_for_timeout(80);page.keyboard.press('KeyE')
            page.locator('#person-name').wait_for(state='visible')
            person=next(p for p in baseline['people'] if p['name']==page.locator('#person-name').inner_text())
            assert page.locator('#person-profession').inner_text()==person['profession']
            assert page.locator('#person-activity').inner_text()==person['activity']
            page.screenshot(path=str(OUT/'05-person.png'))
            page.keyboard.press('Escape')
            assert not page.locator('#person-dialog').evaluate('(e)=>e.open')
            assert engine_scene()==baseline, 'Movement and E must not mutate engine'
            # Restart visual position only, then run original collision acceptance.
            page.keyboard.press('Escape');page.locator('#change-class').click()
            page.locator('#enter-village').click()
            page.locator('#bridge-status').filter(has_text='متصل').wait_for(state='attached')
            page.wait_for_timeout(100)
            # Use real keyboard events and compare the actual rendered world.
            def world_frame():
                return page.locator('#world').evaluate('(e)=>e.toDataURL()')
            before = world_frame()
            reads_before_moving=len(scene_requests)
            page.keyboard.down('ArrowUp');page.wait_for_timeout(2400)
            blocked = world_frame()
            page.wait_for_timeout(400)
            assert blocked == world_frame(), 'Well collision must stop motion'
            page.keyboard.up('ArrowUp')
            assert len(scene_requests)==reads_before_moving, 'No HTTP reads on frames or steps'
            assert before != blocked, 'Keyboard must visibly move the world'
            page.keyboard.press('Escape')
            assert page.locator('#pause').is_visible()
            page.keyboard.down('KeyD');page.wait_for_timeout(300);page.keyboard.up('KeyD')
            page.keyboard.press('Escape')
            page.wait_for_timeout(100)
            assert world_frame() == blocked, 'Paused input must not move player'
            page.keyboard.down('KeyD');page.wait_for_timeout(400);page.keyboard.up('KeyD')
            page.wait_for_timeout(100)
            assert world_frame() != blocked, 'WASD movement must work'
            page.evaluate("window.dispatchEvent(new Event('blur'))")
            assert page.locator('#pause').is_visible(), 'Focus loss must pause'
            page.locator('#resume').click();page.wait_for_timeout(100)
            page.screenshot(path=str(OUT/'03-village.png'))
            assert engine_scene()==baseline, 'Original movement, collisions and pause must remain read-only'
            page.route('**/api/scene',lambda route:route.abort())
            refresh_scene(page)
            page.locator('#bridge-status').filter(has_text='تعذرت').wait_for(state='attached')
            assert page.locator('#sim-time').inner_text()=='وقت المحاكاة غير متاح'
            assert page.locator('#inspect-person').is_hidden()
            page.unroute('**/api/scene')
            refresh_scene(page)
            page.locator('#bridge-status').filter(has_text='متصل').wait_for(state='attached')
            assert engine_scene()==baseline
            for size in [{'width':1024,'height':768},{'width':390,'height':844}]:
                page.set_viewport_size(size)
                page.keyboard.press('Escape');page.locator('#change-class').click()
                assert page.evaluate('document.documentElement.scrollWidth <= innerWidth')
                page.locator('[data-class="goblin"] button').click()
                page.locator('#enter-village').click()
                assert page.locator('#hud-class').inner_text() == 'الكوبلن'
            page.screenshot(path=str(OUT/'04-narrow.png'))
            assert not errors, errors
            browser.close()
        print('PASS: Chrome original flow + live engine identity/profession/activity/time parity, approach/E interaction, read-only state across movement/pause/refresh, disconnect/reconnect, 3 viewport sizes; no JS errors')
    finally:
        server.terminate()
        server.wait(timeout=10)


if __name__ == '__main__':
    main()
