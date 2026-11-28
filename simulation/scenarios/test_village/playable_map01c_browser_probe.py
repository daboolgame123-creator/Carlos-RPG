"""MAP-01C acceptance extension for the existing real Chromium probe.

Run after the legacy WEB/NEEDS assertions, against their same temporary
server/session (Carlos is at the market). No new runtime dependency, engine
state access, or production-save migration. Playwright is CI-only.
"""
from __future__ import annotations

import re

from playwright.sync_api import expect


def _panel(page):
    panel = page.locator("section.local-map")
    expect(panel).to_have_count(1)
    expect(panel).to_be_visible()
    return panel


def _present(page, place_id, label, expected_routes):
    panel = _panel(page)
    expect(panel.locator("p").first).to_have_text(
        f"موقعك: {label} ({place_id})"
    )
    expect(panel.locator(".settlement-name")).to_have_text("القرية: قرية السهل")
    expect(panel.locator('li[data-route-id="home-market"] .local-map-road-name')).to_have_text("درب السوق ·")
    expect(panel.locator("svg.local-map-diagram")).to_be_visible()
    assert set(panel.locator("li[data-route-id]").evaluate_all(
        "nodes => nodes.map(node => node.dataset.routeId)"
    )) == set(expected_routes)
    expect(panel.locator("li[data-route-id]")).to_have_count(len(expected_routes))
    expect(panel.locator("li[data-route-id] button")).to_have_count(len(expected_routes))
    if place_id == "home":
        expect(panel.locator('[data-person-id="salma"]')).to_have_count(0)
    return panel


def _traveling(page, seconds):
    panel = _panel(page)
    expect(panel.locator("p").first).to_have_text(
        f"كارلوس في الطريق: درب السوق · home-market · متبقّي {seconds} ثانية."
    )
    for selector in ("svg", "li[data-route-id]", "li[data-person-id]", "button"):
        expect(panel.locator(selector)).to_have_count(0)
    expect(page.locator("#scene .location")).to_have_count(0)


def _mobile_layout(page, width):
    panel = _panel(page)
    # A mobile browser may expand its layout viewport to accommodate an
    # overflow; compare against the configured CSS viewport, not only itself.
    layout = page.evaluate("""() => ({
        viewport: document.documentElement.clientWidth,
        scroll: document.documentElement.scrollWidth,
        inner: window.innerWidth,
    })""")
    assert all(0 < n <= width + 1 for n in layout.values()), layout
    bounds = panel.bounding_box()
    assert bounds and bounds["x"] >= -1 and bounds["x"] + bounds["width"] <= width + 1
    for button in panel.locator("li[data-route-id] button").all():
        expect(button).to_be_visible()
        bounds = button.bounding_box()
        assert bounds and bounds["height"] >= 44 and bounds["width"] >= 44, bounds
        assert bounds["x"] >= -1 and bounds["x"] + bounds["width"] <= width + 1, bounds


def _partial_tap(page, url, button):
    with page.expect_response(lambda r: r.url == url + "act" and r.request.method == "POST") as receipt:
        button.tap()
    assert receipt.value.status == 200
    assert receipt.value.headers.get("x-carlos-partial") == "1"


def _native_tap(page, url, button):
    with page.expect_response(lambda r: r.url == url + "act" and r.request.method == "POST") as receipt:
        with page.expect_navigation(wait_until="load"):
            button.tap()
    assert receipt.value.status == 303
    assert receipt.value.headers.get("location") == "/"
    assert page.url == url


def verify_map_acceptance(browser, url):
    """Exercise genuine map forms, touch widths, and native no-JS travel."""
    market_routes = {"home-market", "bakery-market"}
    home_routes = {"home-market"}
    context = browser.new_context(
        viewport={"width": 320, "height": 640},
        is_mobile=True, has_touch=True, device_scale_factor=1,
    )
    try:
        page = context.new_page()
        page.goto(url)
        navigations = []
        page.on("framenavigated", lambda frame: (
            navigations.append(frame.url) if frame == page.main_frame else None
        ))
        # Both mobile widths must execute a real movement, not merely render
        # a screenshot. The market/home road is 90 engine seconds both ways.
        for width, start_id, start_name, start_routes, dest_id, dest_name, dest_routes in (
            (320, "market", "السوق", market_routes, "home", "المنزل", home_routes),
            (390, "home", "المنزل", home_routes, "market", "السوق", market_routes),
        ):
            page.set_viewport_size({"width": width, "height": 844})
            panel = _present(page, start_id, start_name, start_routes)
            _mobile_layout(page, width)
            _partial_tap(page, url, panel.locator('li[data-route-id="home-market"] button'))
            _traveling(page, 90)
            _mobile_layout(page, width)
            page.get_by_role("textbox", name="أمر كارلوس").fill("انتظر 89")
            _partial_tap(page, url, page.get_by_role("button", name="تنفيذ الأمر", exact=True))
            _traveling(page, 1)
            _mobile_layout(page, width)
            _partial_tap(page, url, page.locator('#scene form:has(input[name="command"][value="انتظر 1"]) button'))
            _present(page, dest_id, dest_name, dest_routes)
            _mobile_layout(page, width)
        assert navigations == [], "Map actions navigated the document: " + repr(navigations)
    finally:
        context.close()

    # The same original POST form must navigate and work without JavaScript.
    fallback = browser.new_context(
        java_script_enabled=False, viewport={"width": 390, "height": 844},
        is_mobile=True, has_touch=True, device_scale_factor=1,
    )
    try:
        plain = fallback.new_page()
        plain.goto(url)
        panel = _panel(plain)
        expect(panel.locator("p").first).to_have_text("موقعك: السوق (market)")
        _native_tap(plain, url, panel.locator('li[data-route-id="home-market"] button'))
        _traveling(plain, 90)
        _native_tap(plain, url, plain.get_by_role("button", name=re.compile("أكمل الرحلة")))
        panel = _panel(plain)
        expect(panel.locator("p").first).to_have_text("موقعك: المنزل (home)")
        expect(panel.locator('li[data-route-id="home-market"] button')).to_be_visible()
        expect(panel.locator('li[data-route-id="bakery-market"]')).to_have_count(0)
    finally:
        fallback.close()
    print("CHROMIUM_REAL_MAP01C_TOUCH_320_390_TIMED_TRAVEL_AND_NATIVE_POST_PASS", flush=True)
