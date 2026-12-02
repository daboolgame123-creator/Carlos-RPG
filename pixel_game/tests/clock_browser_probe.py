"""Real Chrome: a delayed old scene must not undo a newer clock selection."""
import json
from pathlib import Path
import sys
from threading import Thread
import time

from playwright.sync_api import sync_playwright

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / 'artifacts'
sys.path.insert(0, str(ROOT))
from run import GameHTTPServer


def main():
    OUT.mkdir(exist_ok=True)
    server = GameHTTPServer(('127.0.0.1', 0))
    thread = Thread(target=server.serve_forever, daemon=True)
    thread.start()
    try:
        with sync_playwright() as pw:
            browser = pw.chromium.launch(channel='chrome', headless=True)
            page = browser.new_page(viewport={'width': 1440, 'height': 900})
            latest, held, errors, commands = {}, {}, [], []

            def capture(response):
                if response.status == 200 and any(response.url.endswith(path)
                        for path in ('/api/scene', '/api/control')):
                    latest.update(response.json())

            def until(predicate):
                end = time.monotonic() + 30
                while time.monotonic() < end:
                    page.wait_for_timeout(50)
                    if predicate():
                        return
                raise AssertionError('Clock condition timed out: ' + str(latest.get('simulation')))

            page.on('response', capture)
            page.on('pageerror', lambda error: errors.append(str(error)))
            page.goto(f'http://127.0.0.1:{server.server_port}/')
            page.wait_for_function("()=>typeof document.getElementById('new-game').onclick==='function'")
            page.locator('#new-game').click()
            page.locator('#enter-village').click()
            until(lambda: (latest.get('combat_view', {}).get('combat') or {}).get('class_id') == 'warrior'
                  and not latest['simulation']['paused'])
            page.locator('#time-speed').select_option('60')
            until(lambda: latest['simulation']['speed'] == 60)

            def scene_route(route):
                if 'scene' not in held:
                    held['scene'] = (route, route.fetch())
                else:
                    route.continue_()

            def control_route(route):
                payload = route.request.post_data_json
                if payload.get('action') == 'time':
                    commands.append({key: payload[key] for key in ('paused', 'speed')})
                if payload.get('action') == 'time' and payload['speed'] == 3600 and 'control' not in held:
                    held['control'] = (route, route.fetch())
                else:
                    route.continue_()

            page.route('**/api/scene', scene_route)
            page.route('**/api/control', control_route)
            # The real 500ms poll may start before a manual click. Waiting for
            # that request avoids clicking a refresh button disabled by our own
            # held response. All stale-response/acknowledgement checks remain.
            until(lambda: 'scene' in held)
            assert page.locator('#refresh-scene').is_disabled()
            assert held['scene'][1].json()['simulation']['speed'] == 60
            page.locator('#time-speed').select_option('3600')
            until(lambda: 'control' in held)
            assert held['control'][1].json()['simulation']['speed'] == 3600
            held['scene'][0].fulfill(response=held['scene'][1])
            page.wait_for_function("()=>!document.getElementById('refresh-scene').disabled")
            assert page.locator('#time-speed').input_value() == '3600', 'Old scene overwrote the pending 3600 selection'
            held['control'][0].fulfill(response=held['control'][1])
            until(lambda: latest['simulation']['speed'] == 3600)
            page.unroute('**/api/scene', scene_route)
            page.unroute('**/api/control', control_route)
            until(lambda: page.locator('#time-speed').input_value() == '3600')

            token = page.locator('meta[name="carlos-read-token"]').get_attribute('content')
            def authoritative():
                response = page.request.get(f'http://127.0.0.1:{server.server_port}/api/character',
                                            headers={'X-Carlos-Read': token})
                assert response.status == 200
                return response.json()

            page.locator('#world').focus()
            page.keyboard.press('Escape')
            until(lambda: latest['simulation']['paused'])
            stopped = authoritative()
            page.wait_for_timeout(500)
            still = authoritative()
            assert stopped['world_time'] == still['world_time']
            assert stopped['combat']['clock'] == still['combat']['clock']
            assert still['simulation']['speed'] == 3600
            page.locator('#resume').click()
            until(lambda: not latest['simulation']['paused'])
            for _ in range(3):
                page.locator('#refresh-scene').click()
                page.wait_for_event('response', predicate=lambda r:r.url.endswith('/api/scene') and r.status == 200)
                assert page.locator('#time-speed').input_value() == '3600'
                assert authoritative()['simulation']['speed'] == 3600

            blocked, queued = {}, []
            def queue_route(route):
                payload = route.request.post_data_json
                if payload.get('action') != 'time':
                    route.continue_();return
                queued.append({key: payload[key] for key in ('paused', 'speed')})
                if not blocked:
                    blocked['first'] = (route, route.fetch())
                else:
                    route.continue_()

            page.route('**/api/control', queue_route)
            page.locator('#time-speed').select_option('600')
            until(lambda: bool(blocked))
            page.locator('#time-speed').select_option('3600')
            page.locator('#world').focus();page.keyboard.press('Escape')
            page.locator('#resume').click()
            assert page.locator('#time-speed').input_value() == '3600'
            blocked['first'][0].fulfill(response=blocked['first'][1])
            until(lambda: len(queued) == 4 and latest['simulation']['speed'] == 3600
                  and not latest['simulation']['paused'])
            assert queued == [{'paused': False, 'speed': 600}, {'paused': False, 'speed': 3600},
                              {'paused': True, 'speed': 3600}, {'paused': False, 'speed': 3600}]
            page.unroute('**/api/control', queue_route)

            rejected = []
            def reject_route(route):
                if route.request.post_data_json.get('action') == 'time':
                    rejected.append(True)
                    route.fulfill(status=400, content_type='application/json', body='{}')
                else:
                    route.continue_()
            page.route('**/api/control', reject_route)
            page.locator('#time-speed').select_option('600')
            until(lambda: bool(rejected) and page.locator('#time-speed').input_value() == '3600')
            assert authoritative()['simulation']['speed'] == 3600
            page.unroute('**/api/control', reject_route)
            assert not errors, errors
            summary = {'chrome': browser.version, 'old_scene_speed': 60,
                       'pending_selection_preserved': True, 'acknowledged_speed': 3600,
                       'esc_freezes_both_clocks': True, 'refreshes_keep_3600': 3,
                       'queued_commands': queued, 'rejected_speed_reconciled': True,
                       'commands': commands, 'page_errors': errors}
            (OUT / 'clock-chrome.json').write_text(json.dumps(summary, indent=2), encoding='utf-8')
            print(json.dumps(summary), flush=True)
            browser.close()
    finally:
        server.shutdown()
        thread.join(timeout=10)
        server.server_close()


if __name__ == '__main__':
    main()
