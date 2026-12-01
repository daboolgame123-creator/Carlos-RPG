"""Optional QA dependency: Playwright + installed Chrome; never a game dependency.

python pixel_game/tests/browser_probe.py
"""
from pathlib import Path
import subprocess
import sys
import time
import urllib.request

from playwright.sync_api import sync_playwright

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / 'artifacts'


def main():
    OUT.mkdir(exist_ok=True)
    server = subprocess.Popen([sys.executable, str(ROOT / 'run.py'), '--no-browser', '--port', '8766'], stdout=subprocess.PIPE)
    errors = []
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
            # Use real keyboard events and compare the actual rendered world.
            def world_frame():
                return page.locator('#world').evaluate('(e)=>e.toDataURL()')
            before = world_frame()
            page.keyboard.down('ArrowUp');page.wait_for_timeout(2400)
            blocked = world_frame()
            page.wait_for_timeout(400)
            assert blocked == world_frame(), 'Well collision must stop motion'
            page.keyboard.up('ArrowUp')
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
        print('PASS: Chrome menu/help, 4 classes, village, keyboard movement, well collision, pause/resume, focus loss, 3 viewport sizes; no JS errors')
    finally:
        server.terminate()
        server.wait(timeout=10)


if __name__ == '__main__':
    main()
