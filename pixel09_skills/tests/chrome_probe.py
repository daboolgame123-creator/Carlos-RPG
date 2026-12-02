"""Exercise PIXEL-09A in installed Google Chrome."""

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
    handler = partial(QuietHandler, directory=ROOT)
    with ThreadingHTTPServer(("127.0.0.1", 0), handler) as server:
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
        expect(page.locator(".node")).to_have_count(15)
        expect(page.locator(".edge")).to_have_count(12)
        assert page.locator("html").get_attribute("dir") == "rtl"
        assert page.locator(".node img").evaluate_all("(images) => images.every(i => i.complete && i.naturalWidth === 16)")
        assert page.locator(".edge > :first-child").evaluate_all("(segments) => segments.every(s => s.offsetHeight > 0)")

        def node(id):
            return page.locator(f'[data-skill="{id}"]')

        def points():
            return int(page.locator("#points").inner_text())

        def learn(id):
            node(id).click()
            expect(page.locator("#acquire")).to_be_enabled()
            page.locator("#acquire").click()
            expect(node(id)).to_have_attribute("data-state", "acquired")

        assert points() == 7
        expect(node("arms")).to_have_attribute("data-state", "acquired")
        expect(node("combo")).to_have_attribute("data-state", "available")
        expect(node("rune")).to_have_attribute("data-state", "locked")
        if output:
            page.screenshot(path=output / "desktop.png", full_page=True)
        node("rune").click()
        expect(page.locator('#requirements [data-met="false"]')).to_have_count(2)
        expect(page.locator("#acquire")).to_be_disabled()

        node("combo").focus()
        page.keyboard.press("Enter")
        page.locator("#acquire").focus()
        page.keyboard.press("Enter")
        expect(node("combo")).to_have_class("node just-acquired")
        expect(page.locator('[data-from="arms"][data-to="combo"]')).to_have_attribute("data-state", "acquired")
        expect(page.locator("#feedback")).to_contain_text("اكتسبت")
        assert points() == 5
        node("rune").click()
        expect(page.locator('#requirements [data-met="false"]')).to_have_count(1)
        page.locator('[data-practice="craft"]').click()
        expect(node("rune")).to_have_attribute("data-state", "locked")
        page.locator('[data-practice="combat"]').click(click_count=2)
        expect(node("rune")).to_have_attribute("data-state", "available")
        assert points() == 5
        learn("rune")
        learn("tools")
        learn("forge")
        assert points() == 0
        expect(node("dodge")).to_have_attribute("data-state", "locked")
        node("dodge").click()
        expect(page.locator('#requirements [data-met="false"]')).to_contain_text("الكلفة")

        page.locator("#reset").click()
        expect(node("rune")).to_have_attribute("data-state", "locked")
        assert points() == 7
        learn("tools")
        learn("forge")
        page.locator('[data-practice="craft"]').click(click_count=2)
        learn("repair")
        assert points() == 3
        expect(page.locator("#benefit")).to_contain_text("المتانة")
        if output:
            page.screenshot(path=output / "craft.png", full_page=True)

        page.set_viewport_size({"width":390,"height":844})
        page.emulate_media(reduced_motion="reduce")
        expect(page.locator('[data-branch="craft"]')).to_be_visible()
        expect(page.locator('[data-branch="combat"]')).to_be_hidden()
        page.locator('[data-branch-nav="survival"]').click()
        expect(page.locator('[data-branch="survival"]')).to_be_visible()
        assert page.evaluate("document.documentElement.scrollWidth === innerWidth")
        assert page.locator('[data-branch="survival"] .edge > :first-child').evaluate_all(
            "(segments) => segments.every(s => s.offsetHeight > 0)"
        )
        node("treasure").click()
        expect(page.locator("#details")).to_be_focused()
        expect(page.locator("#acquire")).to_be_disabled()
        if output:
            page.screenshot(path=output / "mobile.png", full_page=True)
        page.locator("#back-to-tree").click()
        expect(node("treasure")).to_be_focused()
        learn("gather")
        learn("hunt")
        assert points() == 0
        expect(node("hunt")).to_have_css("animation-name", "none")
        page.reload(wait_until="networkidle")
        assert points() == 7
        expect(node("repair")).to_have_attribute("data-state", "locked")
        assert not errors, errors
        assert not external, external
        version = browser.version
        browser.close()
    return {
        "chrome":version, "viewports":[[1440,900],[390,844]], "nodes":15, "edges":12,
        "keyboard_summary_and_acquisition":True, "hybrid_requirements":True, "branch_specialization":True,
        "exhaustion_reset_reload":True, "mobile_branch_navigation":True, "reduced_motion":True,
        "page_errors":errors, "external_requests":external,
    }


if __name__ == "__main__":
    main()
