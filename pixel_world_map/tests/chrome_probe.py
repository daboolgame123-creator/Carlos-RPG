"""Test the world atlas with installed Google Chrome."""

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


def watch(page, url, errors, external):
    page.on("pageerror", lambda error: errors.append(str(error)))
    page.on("console", lambda message: errors.append(message.text) if message.type == "error" else None)
    page.on("request", lambda request: external.append(request.url) if not request.url.startswith(url) else None)


def probe(url, output):
    errors, external = [], []
    with sync_playwright() as pw:
        browser = pw.chromium.launch(channel="chrome", headless=True)
        page = browser.new_page(viewport={"width":1440,"height":900})
        watch(page,url,errors,external)
        page.goto(url, wait_until="networkidle")

        def method(id):
            page.locator(f'[data-mode="{id}"]').click()

        def transform():
            return page.locator("#world").evaluate("(node) => node.style.transform")

        def route_pixels():
            return page.locator("#routes").evaluate("(node) => node.toDataURL()")

        assert page.locator("html").get_attribute("dir") == "rtl"
        expect(page.locator('[data-place="safa"].origin')).to_be_visible()
        expect(page.locator("#place-title")).to_have_text("بندر السرو")
        expect(page.locator(".resources")).to_contain_text("الحديد")
        expect(page.locator("#duration")).to_have_text("٥ س و١٠ د")
        expect(page.locator("#cost")).to_have_text("مجانًا")
        assert page.locator("img").evaluate_all("(images) => images.every(i => i.complete && i.naturalWidth > 0)")
        assert page.locator(".fog").evaluate("""img => {
          const c = document.createElement('canvas');
          c.width = img.naturalWidth; c.height = img.naturalHeight;
          const ctx = c.getContext('2d'); ctx.drawImage(img,0,0);
          return ctx.getImageData(485,84,1,1).data[3] > 240 && ctx.getImageData(180,236,1,1).data[3] === 0;
        }""")
        if output:
            page.screenshot(path=output / "desktop.png", full_page=True)

        method("horse")
        expect(page.locator("#duration")).to_have_text("٣ س و١ د")
        expect(page.locator("#cost")).to_have_text("٥ نحاس")
        method("caravan")
        expect(page.locator("#duration")).to_have_text("٤ س و٣ د")
        expect(page.locator("#cost")).to_have_text("٨ نحاس")
        safe = route_pixels()
        page.locator("#avoid").uncheck()
        expect(page.locator(".route-stops")).to_contain_text("ممرّ الحجارة")
        expect(page.locator(".risk-note")).to_have_class("risk-note danger")
        assert route_pixels() != safe
        page.locator('[data-event="wolves"]').click()
        expect(page.locator("#event-title")).to_have_text("ذئاب على الممرّ")
        expect(page.locator("#place-title")).to_have_text("ممرّ الحجارة")
        page.locator('[data-place="ruins"]').click()
        expect(page.locator("#place-title")).to_have_text("أطلال الحارس")
        expect(page.locator("#summary")).to_contain_text("هذه الوسيلة لا تصل")
        method("walk")
        expect(page.locator(".risk-note")).to_contain_text("تحذير")
        page.locator("#avoid").check()
        expect(page.locator("#summary")).to_contain_text("الطريق المتاح يمر")
        page.locator("#destination").select_option("unknown")
        expect(page.locator(".resources")).to_have_count(0)
        expect(page.locator("#summary")).to_contain_text("يتطلّب تحديد مسار")

        page.locator("#fit").click()
        fit = transform()
        page.locator("#zoom-in").click()
        zoomed = transform()
        assert fit != zoomed
        viewport = page.locator("#viewport")
        box = viewport.bounding_box()
        x, y = box["x"] + 60, box["y"] + 100
        page.mouse.move(x,y)
        page.mouse.down()
        page.mouse.move(x+45,y+22,steps=10)
        page.mouse.up()
        page.wait_for_function("(before) => document.querySelector('#world').style.transform !== before",arg=zoomed)
        dragged = transform()
        viewport.focus()
        page.keyboard.press("ArrowRight")
        assert transform() != dragged
        keyed = transform()
        page.mouse.wheel(0,-120)
        page.wait_for_function("(before) => document.querySelector('#world').style.transform !== before",arg=keyed)
        if output:
            page.screenshot(path=output / "zoomed.png", full_page=True)
        page.locator("#reset").click()
        assert transform() == fit
        expect(page.locator("#place-title")).to_have_text("بندر السرو")
        expect(page.locator("#avoid")).to_be_checked()

        mobile = browser.new_page(viewport={"width":390,"height":844},has_touch=True,is_mobile=True)
        watch(mobile,url,errors,external)
        mobile.goto(url,wait_until="networkidle")
        mobile.locator('[data-place="glade"]').tap()
        expect(mobile.locator("#place-title")).to_have_text("فسحة البرية")
        assert mobile.evaluate("document.documentElement.scrollWidth === innerWidth && innerWidth === 390")
        assert mobile.locator("#viewport").evaluate("""node => {
          const view = node.getBoundingClientRect();
          const frame = node.parentElement.getBoundingClientRect();
          const labels = [...node.querySelectorAll('[data-place]:not([hidden]) .label')];
          return view.left >= frame.left && view.right <= frame.right && labels.every(label => {
            const box = label.getBoundingClientRect();
            return box.left >= view.left && box.right <= view.right;
          });
        }""")
        mobile.locator("#zoom-in").tap()
        expect(mobile.locator("#zoom-out")).to_be_enabled()
        mobile.locator("#zoom-out").tap()
        expect(mobile.locator("#zoom-out")).to_be_disabled()
        mobile.locator("#zoom-in").tap()
        before = mobile.locator("#world").evaluate("(node) => node.style.transform")
        box = mobile.locator("#viewport").bounding_box()
        x, y = box["x"] + 35, box["y"] + 45
        assert mobile.evaluate("([x,y]) => document.elementFromPoint(x,y).id === 'viewport'", [x,y])
        touch = mobile.context.new_cdp_session(mobile)
        touch.send("Input.dispatchTouchEvent", {"type":"touchStart","touchPoints":[{"x":x,"y":y}]})
        touch.send("Input.dispatchTouchEvent", {"type":"touchMove","touchPoints":[{"x":x+28,"y":y+20}]})
        touch.send("Input.dispatchTouchEvent", {"type":"touchEnd","touchPoints":[]})
        mobile.wait_for_function("(previous) => document.querySelector('#world').style.transform !== previous",arg=before,timeout=5000)
        expect(mobile.locator("#viewport")).not_to_have_class("viewport dragging")
        touch.detach()
        mobile.locator("#fit").click()
        expect(mobile.locator("#zoom-out")).to_be_disabled()
        if output:
            mobile.screenshot(path=output / "mobile.png",full_page=True)
        assert not errors,errors
        assert not external,external
        version = browser.version
        browser.close()
    return {
        "chrome":version, "viewports":[[1440,900],[390,844]],
        "terrain_fog_and_markers":True, "three_travel_modes_and_danger_filter":True,
        "event_and_destination_selection":True, "drag_keyboard_wheel_and_fit":True,
        "mobile_touch_selection_zoom_and_pan":True, "page_errors":errors, "external_requests":external,
    }


if __name__ == "__main__":
    main()
