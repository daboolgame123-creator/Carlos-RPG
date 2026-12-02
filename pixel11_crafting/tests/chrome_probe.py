"""Verify the crafting prototype through installed Google Chrome."""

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
        expect(page.locator(".recipe")).to_have_count(6)
        assert page.locator("img").evaluate_all("(images) => images.every(i => i.complete && i.naturalWidth > 0)")

        def pick(id):
            page.locator(f'[data-recipe="{id}"]').click()

        def stock(id):
            return int(page.locator(f'[data-stock="{id}"] b').inner_text())

        craft = page.locator("#craft")
        quality = page.locator("#quality")
        equipment = page.locator("#inventory button")
        expect(quality).to_have_text("عادية")
        assert int(page.locator("#item-stat").inner_text()) == 25
        if output:
            page.screenshot(path=output / "desktop.png", full_page=True)

        pick("mail")
        expect(craft).to_be_disabled()
        expect(page.locator("#hint")).to_contain_text("ارفع إتقان")
        page.locator("#practice").click(click_count=2)
        expect(craft).to_be_disabled()
        expect(page.locator("#hint")).to_contain_text("المواد الناقصة")
        assert int(page.locator('[data-material="kit"] td').last.inner_text()) == 1
        pick("sword")
        expect(quality).to_have_text("متينة")
        page.locator('input[value="refined"]').check()
        expect(quality).to_have_text("متقنة")
        expected_value = int(page.locator("#item-stat").inner_text())
        assert expected_value == 35
        craft.focus()
        page.keyboard.press("Enter")
        expect(page.locator("#activity")).to_be_visible()
        expect(craft).to_be_disabled()
        expect(equipment).to_have_count(1)
        assert [stock("refinedIron"),stock("iron"),stock("wood")] == [0,6,4]
        page.wait_for_function("() => { const value = document.querySelector('#progress').value; return value > 0 && value < 100 }")
        if output:
            page.screenshot(path=output / "progress.png", full_page=True)
        pick("spear")
        expect(craft).to_be_disabled()
        expect(page.locator("#job-name")).to_contain_text("سيف الحارس")
        expect(equipment).to_have_count(2, timeout=6500)
        expect(page.locator("#progress")).to_have_attribute("value", "100")
        expect(page.locator("#activity")).not_to_have_class("panel activity running")
        expect(equipment.last).to_contain_text("متقنة")
        expect(equipment.last).to_contain_text("سيف الحارس")
        expect(equipment.last).to_contain_text("الضرر ٣٥")

        equipment.last.click()
        expect(page.locator("#salvage")).to_be_visible()
        expect(page.locator("#recovered li")).to_have_count(1)
        expect(page.locator('[data-recovery="refinedIron"]')).to_contain_text("حديد منقّى")
        if output:
            page.screenshot(path=output / "salvage.png")
        page.keyboard.press("Escape")
        expect(page.locator("#salvage")).to_be_hidden()
        expect(equipment).to_have_count(2)
        assert stock("refinedIron") == 0
        equipment.last.click()
        page.locator("#confirm-salvage").click()
        expect(equipment).to_have_count(1)
        assert [stock("refinedIron"),stock("wood")] == [1,4]
        expect(page.locator("#feedback")).to_contain_text("تم التفكيك")
        equipment.first.click()
        page.locator("#confirm-salvage").click()
        expect(equipment).to_have_count(0)
        assert [stock("iron"),stock("wood")] == [7,5]

        page.locator("#reset").click()
        expect(page.locator("#activity")).to_be_hidden()
        expect(equipment).to_have_count(1)
        assert [stock("iron"),stock("refinedIron"),stock("wood")] == [6,3,5]
        page.set_viewport_size({"width":390,"height":844})
        pick("vest")
        expect(page.locator("#details")).to_be_focused()
        page.locator('input[value="refined"]').check()
        expect(craft).to_be_disabled()
        assert int(page.locator('[data-material="toughLeather"] td').last.inner_text()) == 1
        assert page.evaluate("document.documentElement.scrollWidth === innerWidth")
        if output:
            page.screenshot(path=output / "mobile.png", full_page=True)
        page.locator("#back").click()
        expect(page.locator('[data-recipe="vest"]')).to_be_focused()
        page.locator('input[value="standard"]').check()
        craft.click()
        expect(page.locator("#activity")).to_be_visible()
        assert page.locator("#activity").evaluate("(node) => node.getBoundingClientRect().top < innerHeight")
        page.locator("#reset").click()
        expect(page.locator("#activity")).to_be_hidden()
        page.wait_for_timeout(3100)
        expect(equipment).to_have_count(1)
        assert stock("leather") == 3
        page.reload(wait_until="networkidle")
        expect(quality).to_have_text("عادية")
        assert not errors, errors
        assert not external, external
        version = browser.version
        browser.close()
    return {
        "chrome":version, "viewports":[[1440,900],[390,844]], "recipes":6,
        "missing_stock_and_mastery":True, "material_and_mastery_quality":True,
        "keyboard_craft_progress_and_output":True, "partial_salvage_and_cancel":True,
        "mobile_focus_and_reset_during_craft":True, "page_errors":errors, "external_requests":external,
    }


if __name__ == "__main__":
    main()
