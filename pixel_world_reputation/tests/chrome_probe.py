"""Exercise the isolated reputation model in installed Google Chrome."""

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

        def region(id):
            return page.locator(f'[data-region="{id}"]')

        def resident(id):
            return page.locator(f'[data-person="{id}"]')

        def scene(id):
            return page.locator(f'[data-action="{id}"]')

        def standing(id):
            return region(id).locator(".standing")

        def price():
            return int(page.locator("#price").inner_text())

        assert page.locator("html").get_attribute("dir") == "rtl"
        expect(page.locator(".region")).to_have_count(2)
        expect(page.locator(".person-tile")).to_have_count(3)
        expect(page.locator(".action")).to_have_count(4)
        assert page.locator("img").evaluate_all("(images) => images.every(i => i.complete && i.naturalWidth === 16)")
        assert price() == 4
        initial_speech = page.locator("#speech").inner_text()
        if output:
            page.screenshot(path=output / "desktop.png", full_page=True)

        scene("bread-stall").click()
        expect(scene("bread-stall")).to_be_disabled()
        expect(resident("salma")).to_contain_text("حذر")
        expect(resident("najib")).to_contain_text("ثقة")
        expect(page.locator('[data-meet="adel"]')).to_contain_text("بقيت")
        expect(page.locator('[data-meet="salma"]')).to_contain_text("خسرت")
        assert price() == 6 and page.locator("#speech").inner_text() != initial_speech
        page.locator('[data-meet="najib"]').click()
        assert price() == 7
        expect(page.locator("#work-offer")).to_contain_text("عربة السوق")
        if output:
            page.screenshot(path=output / "rivalry.png", full_page=True)

        region("saru").click()
        expect(page.locator(".report")).to_have_count(0)
        expect(resident("mariam")).to_contain_text("حياد")
        page.locator("#next-day").focus()
        page.keyboard.press("Enter")
        expect(resident("mariam")).to_contain_text("ثقة")
        expect(resident("rashid")).to_contain_text("حياد")
        expect(page.locator(".report").first).to_contain_text("حديث مسافر")
        page.locator("#next-day").click()
        expect(resident("rashid")).to_contain_text("حذر")
        expect(page.locator(".report").first).to_contain_text("شهادة ثانية")
        expect(standing("saru")).to_have_text("غير معروف على نطاق واسع")
        scene("inn-help").click()
        expect(resident("mariam")).to_contain_text("صداقة")
        expect(page.locator("#cooperation")).to_contain_text("مؤونة")
        assert price() == 4
        expect(standing("saru")).to_have_text("يذكرونك بالثقة")
        expect(standing("safa")).to_have_text("غير معروف على نطاق واسع")

        region("safa").click()
        scene("safa-gate").click()
        expect(resident("salma")).to_contain_text("عداء")
        expect(page.locator("#trade-offer")).to_contain_text("يمتنع")
        expect(page.locator('#wanted [data-posted="true"]')).to_contain_text("١٢ نحاسية")
        scene("iron-deal").click()
        resident("adel").click()
        expect(resident("adel")).to_contain_text("ثقة")
        expect(page.locator("#work-offer")).to_contain_text("تراجع الحارس")
        expect(standing("safa")).to_have_text("سمعة متباينة")
        region("saru").click()
        page.locator("#next-day").click()
        expect(page.locator("#wanted")).to_contain_text("تعميمها صادر هناك")
        expect(page.locator('#wanted [data-posted="false"]')).to_be_visible()
        page.locator("#next-day").click()
        expect(standing("saru")).to_have_text("سمعة متباينة")
        expect(page.locator('#wanted [data-posted="false"]')).to_be_visible()
        assert page.locator("#people img").evaluate_all("(images) => images.every(i => i.complete && i.naturalWidth === 16)")

        page.set_viewport_size({"width":390,"height":844})
        resident("zahra").click()
        expect(page.locator("#conversation")).to_be_focused()
        expect(page.locator("#reason")).to_contain_text("خبر المحضر")
        assert page.evaluate("document.documentElement.scrollWidth === innerWidth")
        if output:
            page.screenshot(path=output / "mobile.png", full_page=True)
        page.locator("#back").click()
        expect(resident("zahra")).to_be_focused()
        page.locator("#reset").click()
        expect(page.locator("#day")).to_have_text("اليوم ١")
        expect(page.locator(".report")).to_have_count(0)
        assert price() == 4
        page.reload(wait_until="networkidle")
        expect(resident("salma")).to_contain_text("حياد")
        assert not errors, errors
        assert not external, external
        version = browser.version
        browser.close()
    return {
        "chrome":version, "viewports":[[1440,900],[390,844]], "regions":2, "people":6,
        "divergent_rivalry":True, "dialogue_price_work_cooperation":True,
        "staged_news_and_independent_standing":True, "local_wanted_and_reward":True,
        "keyboard_progress_mobile_focus_reset":True, "page_errors":errors, "external_requests":external,
    }


if __name__ == "__main__":
    main()
