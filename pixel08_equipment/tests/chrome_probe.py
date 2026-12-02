"""Exercise the standalone prototype in installed Google Chrome."""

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
    parser.add_argument("--screenshots", type=Path, help="Optional screenshot directory")
    output = parser.parse_args().screenshots
    if output:
        output.mkdir(parents=True, exist_ok=True)
    handler = partial(QuietHandler, directory=ROOT)
    with ThreadingHTTPServer(("127.0.0.1", 0), handler) as server:
        url = f"http://127.0.0.1:{server.server_port}"
        thread = Thread(target=server.serve_forever, daemon=True)
        thread.start()
        try:
            result = probe(url, output)
            print(json.dumps(result, indent=2))
        finally:
            server.shutdown()
            thread.join()


def probe(url, output):
    errors, external = [], []
    with sync_playwright() as pw:
        browser = pw.chromium.launch(channel="chrome", headless=True)
        page = browser.new_page(viewport={"width":1440, "height":900})
        page.on("pageerror", lambda error: errors.append(str(error)))
        page.on("console", lambda message: errors.append(message.text) if message.type == "error" else None)
        page.on("request", lambda request: external.append(request.url) if not request.url.startswith(url + "/") else None)
        page.add_init_script("Math.random = () => 0.75")
        page.goto(url, wait_until="networkidle")
        expect(page.locator("#bag .item")).to_have_count(10)
        assert page.locator("html").get_attribute("dir") == "rtl"
        assert page.locator("img").evaluate_all("(images) => images.every(i => i.complete && i.naturalWidth === 24)")
        if output:
            page.screenshot(path=output / "desktop.png", full_page=True)

        def choose(id):
            page.locator(f'[data-item="{id}"]').click()

        def value(id, expected):
            assert page.locator("#" + id).inner_text() in (str(expected), str(expected).translate(
                str.maketrans("0123456789", "٠١٢٣٤٥٦٧٨٩")
            ))

        # Replace the weapon using keyboard, then remove it.
        page.locator("#equip").focus()
        page.keyboard.press("Enter")
        expect(page.locator('[data-item="iron-sword"]')).to_contain_text("مجهّز")
        expect(page.locator('[data-slot="weapon"]')).to_contain_text("سيف الحارس")
        page.locator("#equip").click()
        expect(page.locator('[data-slot="weapon"]')).to_be_disabled()
        expect(page.locator("#comparison caption")).to_contain_text("فارغة")
        choose("ash-bow")
        damage = page.locator("#comparison tbody tr").first.locator("td").nth(1)
        warrior_damage = damage.inner_text()
        page.select_option("#class", "ranger")
        assert damage.inner_text() != warrior_damage

        # Confirm failure at the Warrior threshold, then success as Goblin.
        page.select_option("#class", "warrior")
        choose("watch-spear")
        page.locator("#open-repair").click()
        expect(page.locator("#repair-dialog")).to_be_visible()
        page.locator("#repair-self").click()
        expect(page.locator("#repair-status")).to_contain_text("لم ينجح")
        expect(page.locator("#durability progress")).to_have_attribute("value", "39")
        value("materials", 4)
        page.keyboard.press("Escape")
        expect(page.locator("#repair-dialog")).to_be_hidden()
        expect(page.locator("#open-repair")).to_be_focused()
        page.select_option("#class", "goblin")
        page.locator("#open-repair").click()
        if output:
            page.screenshot(path=output / "repair.png")
        page.locator("#repair-self").click()
        expect(page.locator("#repair-status")).to_contain_text("تم الإصلاح")
        expect(page.locator("#durability progress")).to_have_attribute("value", "81")
        value("materials", 2)
        page.keyboard.press("Escape")

        # Broken stock stays in the bag and is restored at the smith.
        choose("amethyst-staff")
        expect(page.locator("#equip")).to_be_disabled()
        page.locator("#open-repair").click()
        page.locator("#repair-smith").click()
        expect(page.locator("#durability progress")).to_have_attribute("value", "100")
        expect(page.locator("#repair-smith")).to_be_disabled()
        value("copper", 6)
        page.keyboard.press("Escape")
        page.locator("#equip").click()
        expect(page.locator('[data-slot="weapon"]')).to_contain_text("عصا الجمشت")
        page.locator('[data-filter="armor"]').click()
        expect(page.locator("#bag .item")).to_have_count(3)
        choose("gate-plate")
        expect(page.locator("#comparison tbody tr")).to_have_count(3)
        page.locator("#open-repair").click()
        expect(page.locator("#smith-quote")).to_contain_text("النحاس غير كافٍ")
        expect(page.locator("#repair-smith")).to_be_disabled()
        page.locator("#repair-self").click()
        value("materials", 0)
        expect(page.locator("#repair-self")).to_be_disabled()
        page.keyboard.press("Escape")
        page.locator("#equip").click()
        expect(page.locator('[data-slot="armor"]')).to_contain_text("صفيحة الحصن")

        page.locator("#reset").click()
        expect(page.locator("#bag .item")).to_have_count(10)
        value("copper", 18)
        value("materials", 6)
        page.set_viewport_size({"width":390,"height":844})
        choose("ring-mail")
        expect(page.locator("#item-title")).to_have_text("درع الحلقات")
        expect(page.locator("#details")).to_be_focused()
        assert page.evaluate("document.documentElement.scrollWidth === innerWidth")
        page.locator("#open-repair").click()
        expect(page.locator("#repair-self")).to_be_visible()
        expect(page.locator("#repair-smith")).to_be_visible()
        page.keyboard.press("Escape")
        if output:
            page.screenshot(path=output / "mobile.png", full_page=True)
        page.reload(wait_until="networkidle")
        expect(page.locator("#item-title")).to_have_text("سيف الحارس")
        assert not errors, errors
        assert not external, external
        version = browser.version
        browser.close()
    return {
        "chrome":version, "viewports":[[1440,900],[390,844]], "catalog_items":10,
        "keyboard_equip_remove":True, "class_comparison":True, "armor_filter_comparison":True,
        "self_repair_fail_and_success":True, "broken_smith_repair_and_equip":True,
        "insufficient_resources_disabled":True, "reset_and_reload":True,
        "page_errors":errors, "external_requests":external,
    }


if __name__ == "__main__":
    main()
