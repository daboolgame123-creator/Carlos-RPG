"""Actual Chrome dock, shortcuts, single-dialog, settings and mobile acceptance."""
import json
from pathlib import Path
import subprocess
import sys
import time
import urllib.request

from playwright.sync_api import sync_playwright

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / 'engineering' / 'evidence'


def main():
    OUT.mkdir(exist_ok=True)
    server = subprocess.Popen([sys.executable, str(ROOT / 'pixel_game/run.py'),
                               '--no-browser', '--port', '8873'],
                              stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    errors = []
    try:
        for _ in range(100):
            try:
                urllib.request.urlopen('http://127.0.0.1:8873/', timeout=1).close()
                break
            except OSError:
                time.sleep(.1)
        else:
            raise RuntimeError('HUD acceptance server did not start')
        with sync_playwright() as pw:
            browser = pw.chromium.launch(channel='chrome', headless=True)
            page = browser.new_page(viewport={'width': 1440, 'height': 900}, device_scale_factor=1)
            page.on('pageerror', lambda error: errors.append(str(error)))
            page.goto('http://127.0.0.1:8873/')
            page.locator('#new-game').click()
            page.locator('#enter-village').click()
            page.locator('#bridge-status').filter(has_text='متصل').wait_for(state='attached', timeout=30000)
            page.wait_for_function("()=>document.querySelector('#hud-xp-row').hidden===false")
            assert page.locator('.hud-dock button').count() == 7
            assert page.locator('.hud-dock svg').count() == 7, 'Character updates must preserve its pixel icon'
            assert page.locator('.read-controls').is_hidden(), 'Technical controls belong inside settings'
            page.locator('#open-economy').hover()
            page.wait_for_function("()=>getComputedStyle(document.querySelector('#open-economy .dock-tooltip')).opacity==='1'")
            assert 'B' in page.locator('#open-economy .dock-tooltip').inner_text()
            page.mouse.move(720, 400)
            # Approach Adel through genuine canvas input before editing speech.
            page.locator('#world').focus()
            page.keyboard.down('KeyD')
            try:
                page.wait_for_function("()=>!document.querySelector('#inspect-person').hidden&&!document.querySelector('#inspect-person').disabled", timeout=2000)
            finally:
                page.keyboard.up('KeyD')
            page.locator('#open-equipment').click()
            page.locator('#equipment-dialog').wait_for(state='visible')
            page.keyboard.press('KeyC')
            page.locator('#character-dialog').wait_for(state='visible')
            assert page.locator('dialog[open]').count() == 1
            assert page.locator('#character-dialog').bounding_box()['width'] <= 770
            page.keyboard.press('KeyK')
            page.locator('#skills-dialog').wait_for(state='visible')
            assert page.locator('dialog[open]').count() == 1
            page.keyboard.press('KeyM')
            page.locator('#atlas-dialog').wait_for(state='visible')
            assert page.locator('dialog[open]').count() == 1
            page.keyboard.press('KeyR')
            page.locator('#reputation-dialog').wait_for(state='visible')
            assert page.locator('dialog[open]').count() == 1
            # Editing a real speech field retains the current panel.
            if page.locator('#people-list [data-person="adel"]').count():
                page.locator('#people-list [data-person="adel"]').click()
            page.wait_for_function("()=>!document.querySelector('#people-text').disabled")
            page.locator('#people-text').focus()
            page.keyboard.type('brikcm')
            assert page.locator('#reputation-dialog').evaluate('(dialog)=>dialog.open')
            assert page.locator('dialog[open]').count() == 1
            page.locator('#close-reputation').click()
            page.locator('#open-economy').click()
            page.locator('#economy-dialog').wait_for(state='visible')
            assert page.locator('dialog[open]').count() == 1
            page.locator('#close-economy').click()
            page.locator('#open-settings').click()
            page.locator('#settings-dialog').wait_for(state='visible')
            assert page.locator('#time-speed').is_visible()
            assert page.locator('#refresh-scene').is_visible()
            assert page.locator('#bridge-status').is_hidden(), 'Details stay collapsed on first open'
            page.screenshot(path=str(OUT / 'PIXEL_WORLD_01B_SETTINGS.png'))
            page.locator('#pause-button').click()
            page.locator('#pause').wait_for(state='visible')
            assert page.locator('dialog[open]').count() == 0
            page.locator('#resume').click()
            page.locator('#open-settings').click()
            page.keyboard.press('Escape')
            assert page.locator('dialog[open]').count() == 0
            assert page.locator('body').get_attribute('data-screen') == 'village'
            page.mouse.move(720, 400)
            page.screenshot(path=str(OUT / 'PIXEL_WORLD_01B_HUD_DESKTOP.png'))
            desktop = page.locator('.hud-dock').bounding_box()
            page.set_viewport_size({'width': 390, 'height': 844})
            page.wait_for_function("()=>Math.abs(document.querySelector('#world').width/document.querySelector('#world').height-innerWidth/innerHeight)<.003")
            page.wait_for_timeout(350)
            logical=page.locator('#world').evaluate('(canvas)=>({width:canvas.width,height:canvas.height})')
            dock = page.locator('.hud-dock').bounding_box()
            assert dock['x'] >= 0 and dock['x'] + dock['width'] <= 390
            assert dock['y'] + dock['height'] <= 844
            for button in page.locator('.hud-dock button').all():
                box = button.bounding_box()
                assert box['width'] >= 42 and box['height'] >= 42
            page.screenshot(path=str(OUT / 'PIXEL_WORLD_01B_HUD_MOBILE.png'))
            page.locator('#open-settings').click()
            box = page.locator('#settings-dialog').bounding_box()
            assert 0 <= box['x'] and box['x'] + box['width'] <= 390
            assert box['height'] < 844 * .85
            page.keyboard.press('Escape')
            page.locator('#open-equipment').click()
            page.locator('#equipment-dialog').wait_for(state='visible')
            page.screenshot(path=str(OUT / 'PIXEL_WORLD_01B_EQUIPMENT_MOBILE.png'))
            assert page.locator('dialog[open]').count() == 1
            assert not errors, errors
            evidence = {'desktop': {'width': 1440, 'height': 900, 'dock': desktop},
                        'mobile': {'width': 390, 'height': 844, 'dock': dock, 'logical_canvas':logical},
                        'dock_buttons': 7, 'panel_shortcut_switches': 4,
                        'single_dialog': True, 'speech_typing_preserved': True,
                        'settings_escape_preserves_play': True, 'page_errors': errors}
            (OUT / 'PIXEL_WORLD_01B_HUD_ACCEPTANCE.json').write_text(
                json.dumps(evidence, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
            print(json.dumps(evidence))
            browser.close()
    finally:
        server.terminate()
        try:
            server.wait(timeout=10)
        except subprocess.TimeoutExpired:
            server.kill()
            server.wait(timeout=10)


if __name__ == '__main__':
    main()
