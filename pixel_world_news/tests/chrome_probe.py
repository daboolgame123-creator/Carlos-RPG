"""Exercise the world news board in installed Google Chrome."""

import argparse
from functools import partial
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
import json
from pathlib import Path
from threading import Thread

from playwright.sync_api import expect, sync_playwright

ROOT = Path(__file__).resolve().parents[1]


class QuietHandler(SimpleHTTPRequestHandler):
    def log_message(self, format, *args):
        pass


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--screenshots", type=Path)
    output = parser.parse_args().screenshots
    if output:
        output.mkdir(parents=True, exist_ok=True)
    with ThreadingHTTPServer(("127.0.0.1", 0), partial(QuietHandler, directory=ROOT)) as server:
        thread = Thread(target=server.serve_forever, daemon=True)
        thread.start()
        try:
            print(json.dumps(probe(f"http://127.0.0.1:{server.server_port}/", output), indent=2))
        finally:
            server.shutdown()
            thread.join()


def probe(url, output):
    errors, external = [], []
    with sync_playwright() as pw:
        browser = pw.chromium.launch(channel="chrome", headless=True)
        page = browser.new_page(viewport={"width":1440,"height":900})
        page.on("pageerror", lambda error: errors.append(str(error)))
        page.on("console", lambda message: errors.append(message.text) if message.type == "error" else None)
        page.on("request", lambda request: external.append(request.url) if not request.url.startswith(url) else None)
        page.goto(url, wait_until="networkidle")
        assert page.locator("html").get_attribute("dir") == "rtl"

        def letter(id):
            return page.locator(f'[data-notice="{id}"]')

        def linked(id):
            page.locator(f'[data-related="{id}"]').click()

        cards = page.locator(".letter")
        detail = page.locator("#notice-title")
        next_day = page.locator("#next-day")
        expect(cards).to_have_count(4)
        expect(detail).to_have_text("ذئاب عند ممرّ الحجارة")
        assert page.locator("img").evaluate_all("(images) => images.every(i => i.complete && i.naturalWidth === 16)")
        expect(letter("iron-price")).to_have_count(0)
        expect(page.locator('[data-related="iron-price"]')).to_have_count(0)
        if output:
            page.screenshot(path=output / "desktop.png", full_page=True)

        page.select_option("#region","south")
        page.select_option("#type","bounty")
        expect(cards).to_have_count(0)
        expect(page.locator("#empty")).to_be_visible()
        page.select_option("#region","road")
        page.select_option("#type","danger")
        expect(cards).to_have_count(1)
        expect(letter("wolves")).to_be_visible()
        next_day.focus()
        page.keyboard.press("Enter")
        expect(page.locator("#day")).to_contain_text("اليوم ٢")
        expect(cards).to_have_count(1)
        linked("iron-price")
        expect(detail).to_have_text("الحديد يقلّ وسعره يرتفع")
        expect(page.locator("#region")).to_have_value("all")
        expect(page.locator("#type")).to_have_value("all")
        expect(cards).to_have_count(8)
        expect(page.locator(".facts")).to_contain_text("٧ إلى ١٠")
        linked("iron-order")
        expect(page.locator(".opportunity")).to_have_attribute("data-open", "true")
        expect(page.locator(".facts")).to_contain_text("٢٤ نحاسية")
        next_day.click()
        expect(cards).to_have_count(10)
        expect(detail).to_have_text("ورشة عادل تغلق مؤقتًا")
        expect(letter("smith-work")).to_have_count(0)
        linked("iron-order")
        expect(page.locator(".opportunity")).to_have_attribute("data-open", "false")
        expect(letter("iron-order")).to_contain_text("إعلان سابق")
        expect(page.locator(".facts")).to_contain_text("٢٤ نحاسية")
        page.select_option("#region","south")
        page.select_option("#type","trade")
        expect(cards).to_have_count(1)
        expect(detail).to_have_text("العربات تشتري مؤونة للدرب")
        next_day.click()
        expect(next_day).to_be_disabled()
        expect(page.locator(".opportunity")).to_have_attribute("data-open", "false")
        linked("smith-reopens")
        expect(detail).to_have_text("تفتح الورشة من جديد")
        expect(cards).to_have_count(13)
        linked("smith-work")
        expect(detail).to_have_text("فرصة عمل في فرز الحديد")
        expect(page.locator(".opportunity")).to_contain_text("قابل عادل")
        if output:
            page.screenshot(path=output / "day-four.png", full_page=True)

        page.set_viewport_size({"width":390,"height":844})
        page.select_option("#region","road")
        page.select_option("#type","bounty")
        expect(cards).to_have_count(1)
        letter("wolf-bounty").click()
        expect(page.locator("#details")).to_be_focused()
        expect(page.locator(".facts")).to_contain_text("١٢ نحاسية")
        assert page.evaluate("document.documentElement.scrollWidth === innerWidth")
        if output:
            page.screenshot(path=output / "mobile.png", full_page=True)
        page.locator("#back").click()
        expect(letter("wolf-bounty")).to_be_focused()
        page.locator("#reset").click()
        expect(cards).to_have_count(4)
        expect(page.locator("#type")).to_have_value("all")
        expect(page.locator("#day")).to_contain_text("اليوم ١")
        page.reload(wait_until="networkidle")
        expect(detail).to_have_text("ذئاب عند ممرّ الحجارة")
        assert not errors, errors
        assert not external, external
        version = browser.version
        browser.close()
    return {
        "chrome":version, "viewports":[[1440,900],[390,844]], "notices_by_day":[4,8,10,13],
        "combined_filters_and_empty_state":True, "linked_events_and_expiry":True,
        "keyboard_time_advance":True, "mobile_focus_and_reset":True,
        "page_errors":errors, "external_requests":external,
    }


if __name__ == "__main__":
    main()
