"""Real Chromium smoke test for the exact 02F regional play candidate.

Only uses the local HTTP UI and normal player commands; no operator state,
test-only resource allocation, hidden location queries, or game overrides.
Both progressive enhancement and native forms exercise the same world type.
"""
from __future__ import annotations

from contextlib import contextmanager
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys

from playwright.sync_api import expect, sync_playwright


@contextmanager
def regional_server():
    script = Path(__file__).with_name('play_village_browser.py')
    simulation = script.parents[2]
    env = dict(os.environ)
    env['PYTHONPATH'] = os.pathsep.join([str(simulation / 'src'), str(script.parent)])
    env['PYTHONIOENCODING'] = 'utf-8'
    server = subprocess.Popen(
        [sys.executable, '-u', str(script), '--no-browser', '--port', '0',
         '--career-daily-livelihoods'],
        cwd=simulation, env=env, text=True, encoding='utf-8',
        stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    try:
        startup = server.stdout.readline().strip()
        matched = re.fullmatch(r'Carlos browser: (http://127\.0\.0\.1:\d+/)', startup)
        assert matched, 'regional browser startup: ' + repr(startup)
        yield matched.group(1)
    finally:
        if server.poll() is None:
            server.terminate()
        _, stderr = server.communicate(timeout=15)
        if 'Traceback' in stderr:
            raise AssertionError('regional server traceback: ' + stderr[-4000:])


def exercise(browser, use_js):
    with regional_server() as url:
        ctx = browser.new_context(java_script_enabled=use_js,
            viewport={'width': 390 if use_js else 1280, 'height': 844},
            is_mobile=use_js, has_touch=use_js, device_scale_factor=1)
        try:
            page = ctx.new_page()
            page.set_default_timeout(45000)
            page.goto(url, wait_until='load')
            navs = []
            page.on('framenavigated', lambda f: navs.append(f.url) if f == page.main_frame else None)
            errors = []
            page.on('pageerror', lambda e: errors.append(str(e)))
            scene = page.locator('#scene')
            loc = scene.locator('.location')
            wallet = page.locator('.balances .balance').filter(has_text=re.compile(r'^نحاس:'))
            route = lambda rid: scene.locator(f'li[data-route-id="{rid}"] button')
            work = page.get_by_role('button', name='ابدأ العمل: نجار', exact=True)

            def coins():
                text = wallet.inner_text()
                match = re.fullmatch(r'نحاس:\s*(\d+)', text.strip())
                assert match, text
                return int(match.group(1))

            def act(button):
                expect(button).to_have_count(1)
                with page.expect_response(lambda r: r.url == url + 'act'
                                          and r.request.method == 'POST',
                                          timeout=45000) as receipt:
                    if use_js:
                        button.tap()
                    else:
                        with page.expect_navigation(wait_until='load', timeout=45000):
                            button.click()
                response = receipt.value
                assert response.status == (200 if use_js else 303), response.status
                if use_js:
                    assert response.headers.get('x-carlos-partial') == '1'
                else:
                    assert response.headers.get('location') == '/'
                assert page.url == url
                expect(page.locator('.result')).not_to_contain_text('رُفض الأمر')

            def wait(seconds):
                page.get_by_role('textbox', name='أمر كارلوس').fill(f'انتظر {seconds}')
                act(page.get_by_role('button', name='تنفيذ الأمر', exact=True))

            def travel(rid, seconds, destination, elapsed):
                act(route(rid))
                expect(scene).to_contain_text('سيتحدد الوصول بعد مرور الزمن')
                expect(scene.locator('li[data-route-id] button')).to_have_count(0)
                wait(seconds - 1)
                expect(scene).to_contain_text(f'الزمن: {elapsed+seconds-1} ثانية')
                expect(scene).to_contain_text('سيتحدد الوصول بعد مرور الزمن')
                act(page.get_by_role('button', name=re.compile('أكمل الرحلة')))
                expect(loc).to_have_text(destination)
                expect(scene).to_contain_text(f'الزمن: {elapsed+seconds} ثانية')

            expect(page.locator('html')).to_have_attribute('lang', 'ar')
            expect(page.locator('html')).to_have_attribute('dir', 'rtl')
            expect(loc).to_have_text('الموقع: المنزل (home)')
            expect(scene).to_contain_text('قرية السهل')
            expect(scene).not_to_contain_text('قرية التل')
            expect(route('carpentry-ridge')).to_have_count(0)
            assert 'ridge_market' not in page.content()
            expect(work).to_have_count(0)
            initial = coins()

            travel('home-carpentry', 120, 'الموقع: ورشة النجارة (carpentry)', 0)
            expect(scene).to_contain_text('طريق القوافل')
            expect(work).to_have_count(1)
            act(work)
            expect(scene).to_contain_text('كارلوس يعمل')
            expect(work).to_have_count(0)
            expect(scene.locator('li[data-route-id] button')).to_have_count(0)
            wait(119)
            expect(scene).to_contain_text('الزمن: 239 ثانية')
            expect(page.locator('.result')).to_contain_text('المتبقي: 1 ثانية')
            expect(page.locator('.result')).not_to_contain_text('استلم كارلوس أجرًا')
            assert coins() == initial
            act(page.get_by_role('button', name=re.compile('أكمل العمل')))
            expect(page.locator('.result')).to_contain_text('استلم كارلوس أجرًا فعليًا: 2 نحاس')
            expect(scene).to_contain_text('الزمن: 240 ثانية')
            assert coins() == initial + 2

            travel('carpentry-ridge', 900, 'الموقع: ورشة الصناديق (ridge_workshop)', 240)
            expect(scene).to_contain_text('قرية التل')
            travel('ridge-workshop-market', 30, 'الموقع: سوق السراج (ridge_market)', 1140)
            expect(scene).to_contain_text('قرية التل')
            assert coins() == initial + 2
            if use_js:
                assert not navs, navs
                layout = page.evaluate('''() => ({
                    scroll: document.documentElement.scrollWidth,
                    viewport: document.documentElement.clientWidth
                })''')
                assert 0 < layout['scroll'] <= 391 and 0 < layout['viewport'] <= 391, layout
            else:
                assert navs, 'native form path did not navigate'
            assert not errors, errors
            print('REGIONAL_CHROMIUM_PASS', 'mobile-js' if use_js else 'desktop-native',
                  'time=1170', 'earned_copper=2', flush=True)
        finally:
            ctx.close()


def main():
    with sync_playwright() as playwright:
        managed = Path(playwright.chromium.executable_path)
        chrome = ((str(managed) if managed.is_file() else None)
                  or shutil.which('google-chrome') or shutil.which('chromium')
                  or shutil.which('chromium-browser'))
        assert chrome, 'CI Chrome executable not found'
        browser = playwright.chromium.launch(headless=True, executable_path=chrome)
        try:
            for use_js in (True, False):
                exercise(browser, use_js)
        finally:
            browser.close()


if __name__ == '__main__':
    main()
