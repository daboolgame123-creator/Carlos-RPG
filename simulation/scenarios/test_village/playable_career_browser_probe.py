"""Exercise the actual optional career demo on fresh Chromium sessions.

Run after the legacy browser checks with the same browser executable, but a
new disposable world for each mode. No production-save or remote service.
"""
from __future__ import annotations

from contextlib import contextmanager
from pathlib import Path
import re
import subprocess
import sys

from playwright.sync_api import expect


@contextmanager
def _career_server(src, env):
    server = subprocess.Popen(
        [sys.executable, '-u', str(Path(src).with_name('play_village_browser.py')),
         '--no-browser', '--port', '0', '--career-demo'],
        cwd=Path(src).parents[2], env=env, text=True, encoding='utf-8',
        stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
    )
    try:
        startup = server.stdout.readline().strip()
        matched = re.fullmatch(r'Carlos browser: (http://127\.0\.0\.1:\d+/)', startup)
        assert matched, 'career browser did not start: ' + repr(startup)
        yield matched.group(1)
    finally:
        if server.poll() is None:
            server.terminate()
        _, stderr = server.communicate(timeout=15)
        if 'Traceback' in stderr:
            print('CAREER_SERVER_TRACEBACK', stderr[-2000:], file=sys.stderr)


def verify_career_demo(browser, src, env):
    for use_js in (True, False):
        with _career_server(src, env) as url:
            context = browser.new_context(
                java_script_enabled=use_js, viewport={'width': 390 if use_js else 1280, 'height': 844},
                is_mobile=use_js, has_touch=use_js, device_scale_factor=1,
            )
            try:
                page = context.new_page()
                page.goto(url)
                navs = []
                page.on('framenavigated', lambda frame: navs.append(frame.url) if frame == page.main_frame else None)

                def act(button):
                    with page.expect_response(lambda r: r.url == url + 'act' and r.request.method == 'POST') as receipt:
                        if use_js:
                            button.tap()
                        else:
                            with page.expect_navigation(wait_until='load'):
                                button.click()
                    assert receipt.value.status == (200 if use_js else 303)
                    if use_js:
                        assert receipt.value.headers.get('x-carlos-partial') == '1'
                    else:
                        assert receipt.value.headers.get('location') == '/'
                    assert page.url == url

                start = page.get_by_role('button', name='ابدأ العمل: خباز', exact=True)
                expect(start).to_have_count(0)
                act(page.get_by_role('button', name=re.compile('اذهب إلى السوق')))
                act(page.get_by_role('button', name=re.compile('أكمل الرحلة')))
                expect(start).to_have_count(0)
                act(page.get_by_role('button', name=re.compile('اذهب إلى المخبز')))
                act(page.get_by_role('button', name=re.compile('أكمل الرحلة')))
                expect(page.locator('#scene .location')).to_have_text('الموقع: المخبز (bakery)')
                expect(start).to_have_count(1)
                if use_js:
                    layout = page.evaluate('''() => ({scroll: document.documentElement.scrollWidth,
                                                       viewport: document.documentElement.clientWidth})''')
                    assert 0 < layout['scroll'] <= 391 and 0 < layout['viewport'] <= 391, layout
                act(start)
                expect(start).to_have_count(0)
                expect(page.locator('.result')).to_contain_text('بدأ كارلوس العمل')
                expect(page.locator('#scene')).to_contain_text('كارلوس يعمل')
                expect(page.locator('section.local-map li[data-route-id] button')).to_have_count(0)
                page.get_by_role('textbox', name='أمر كارلوس').fill('انتظر 89')
                act(page.get_by_role('button', name='تنفيذ الأمر', exact=True))
                expect(page.locator('.result')).to_contain_text('المتبقي: 1 ثانية')
                expect(page.locator('.result')).not_to_contain_text('استلم كارلوس أجرًا')
                act(page.get_by_role('button', name=re.compile('أكمل العمل')))
                expect(page.locator('.result')).to_contain_text('اكتمل عمل كارلوس')
                expect(page.locator('.result')).to_contain_text('استلم كارلوس أجرًا فعليًا: 2 نحاس')
                expect(start).to_have_count(1)
                if use_js:
                    assert navs == [], navs
            finally:
                context.close()
    print('CHROMIUM_REAL_CAREER01C_MOBILE_NATIVE_WORK_AND_WAGE_PASS', flush=True)
