"""Verify the isolated trade prototype through installed Google Chrome."""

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
        expect(page.locator(".merchant")).to_have_count(2)
        expect(page.locator("#goods tr")).to_have_count(9)
        assert page.locator("img").evaluate_all("(images) => images.every(i => i.complete && i.naturalWidth > 0)")

        def pick(id, mode="buy"):
            page.locator(f'[data-{mode}="{id}"]').click()

        def shop(id):
            page.locator(f'[data-merchant="{id}"]').click()

        def stock(id):
            return page.locator(f'[data-buy="{id}"]').locator("xpath=../..").locator(".stock").inner_text()

        def balance():
            return int(page.locator("#wallet").inner_text())

        def price(selector):
            return int(page.locator(selector).inner_text().split()[0])

        confirm = page.locator("#confirm")
        quantity = page.locator("#quantity")
        assert balance() == 36
        assert price('[data-price="salma"] b') == 3 and price('[data-price="najib"] b') == 5
        expect(page.locator('[data-merchant="salma"]')).to_contain_text("خبّازة")
        expect(page.locator('[data-merchant="najib"]')).to_contain_text("تاجر أدوات")
        if output:
            page.screenshot(path=output / "desktop.png", full_page=True)

        for invalid in ["0", "1.5", "7"]:
            quantity.fill(invalid)
            expect(confirm).to_be_disabled()
        page.locator("#max").click()
        assert int(quantity.input_value()) == 6
        page.locator("#less").click()
        assert int(quantity.input_value()) == 5
        quantity.fill("٢")
        assert price("#total") == 6
        quantity.press("Enter")
        expect(page.locator("#feedback")).to_contain_text("اشتريت")
        assert balance() == 30 and int(stock("bread")) == 4
        pick("bread", "sell")
        shop("najib")
        assert price('[data-price="najib"] b') == 3 and price('[data-price="salma"] b') == 2
        page.locator("#more").click()
        assert int(quantity.input_value()) == 2
        confirm.click()
        expect(page.locator("#feedback")).to_contain_text("بعت")
        expect(page.locator('[data-sell="bread"]')).to_have_count(0)
        assert balance() == 36 and int(stock("bread")) == 5

        shop("salma")
        pick("iron")
        assert stock("iron") == "نافد"
        expect(page.locator("#reason")).to_contain_text("تأخرت دفعة المنجم")
        expect(confirm).to_be_disabled()
        shop("najib")
        expect(confirm).to_be_enabled()
        confirm.click()
        assert balance() == 29
        shop("salma")
        pick("iron", "sell")
        confirm.click()
        assert balance() == 34 and int(stock("iron")) == 1

        pick("sword")
        expect(page.locator("#preview")).to_be_visible()
        expect(page.locator("#preview")).to_contain_text("الضرر")
        expect(page.locator("#preview")).to_contain_text("المتانة")
        assert balance() == 34
        if output:
            page.screenshot(path=output / "equipment.png", full_page=True)
        confirm.click()
        assert balance() == 6 and stock("sword") == "نافد"
        expect(page.locator("#reason")).to_contain_text("بيعت آخر وحدات")
        expect(confirm).to_be_disabled()

        page.set_viewport_size({"width":390,"height":844})
        pick("vest")
        expect(page.locator("#details")).to_be_focused()
        expect(page.locator("#preview")).to_contain_text("الحماية")
        expect(page.locator("#limit")).to_contain_text("رصيدك لا يكفي")
        expect(confirm).to_be_disabled()
        assert page.evaluate("document.documentElement.scrollWidth === innerWidth")
        if output:
            page.screenshot(path=output / "mobile.png", full_page=True)
        page.locator("#back").click()
        expect(page.locator('[data-buy="vest"]')).to_be_focused()
        page.locator("#reset").click()
        assert balance() == 36 and int(stock("bread")) == 6
        expect(page.locator('[data-sell="sword"]')).to_have_count(0)
        page.reload(wait_until="networkidle")
        assert balance() == 36
        assert not errors, errors
        assert not external, external
        version = browser.version
        browser.close()
    return {
        "chrome":version, "viewports":[[1440,900],[390,844]], "products":9, "stores":2,
        "arabic_quantity_and_keyboard_buy":True, "quantity_sell_and_price_comparison":True,
        "shortage_reason_and_resale_restock":True, "weapon_armor_preview_and_affordability":True,
        "mobile_focus_return_reset_reload":True, "page_errors":errors, "external_requests":external,
    }


if __name__ == "__main__":
    main()
