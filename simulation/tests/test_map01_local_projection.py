"""MAP-01A: deterministic local map with no independent world authority."""
from __future__ import annotations

from copy import deepcopy
from pathlib import Path
import sys
from types import SimpleNamespace

import pytest

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "scenarios" / "test_village"))
from play_village_local_map import LocalMap, MapPerson, MapRoad, project_local_map, render_local_map


def _scene(status="present", **details):
    return SimpleNamespace(status=status, details=details)


def test_local_projection_is_allowlisted_ordered_and_pure():
    scene = _scene(location_id="market", location_name="Market", exits=[
        {"route_id": "z-road", "destination": "home", "seconds": 90, "secret": "hidden"},
        {"route_id": "a-road", "destination": "bakery", "seconds": 40},
    ], occupants=[{"id": "salma", "name": "Salma", "hunger": 99},
                  {"id": "carlos", "name": "Carlos"}, {"id": "basim", "name": "Basim"}],
        activities=[{"actor_id": "basim", "activity": "producing"},
                    {"actor_id": "salma", "activity": "secret-intention"},
                    {"actor_id": "remote-guard", "activity": "working"}],
        locations={"secret-castle": {}}, resources={"hidden-coins": 999})
    before = deepcopy(scene)
    view = project_local_map(scene)
    assert view == LocalMap("present", "market", "Market", (
        MapRoad("a-road", "bakery", 40), MapRoad("z-road", "home", 90),
    ), (MapPerson("basim", "Basim", "producing"), MapPerson("salma", "Salma", None)))
    html = render_local_map(view, place_names={"market": "السوق", "bakery": "المخبز"},
                            person_names={"basim": "باسم", "salma": "سلمى"})
    assert "السوق" in html and "المخبز · 40 ثانية" in html and "باسم · ينتج" in html
    assert html.index('data-route-id="a-road"') < html.index('data-route-id="z-road"')
    for forbidden in ("remote-guard", "secret-castle", "hidden-coins", "secret-intention", "hunger"):
        assert forbidden not in html and forbidden not in repr(view)
    assert "<form" not in html and "<button" not in html
    assert render_local_map(project_local_map(scene)) == render_local_map(project_local_map(scene))
    assert scene == before


def test_travel_ignores_stale_present_scene_and_only_shows_route_and_time():
    view = project_local_map(_scene("traveling", route_id="road", remaining_seconds=17,
                                    location_id="hidden-origin", location_name="hidden-name",
                                    exits=[{"route_id": "hidden-next", "destination": "hidden-dest", "seconds": 1}],
                                    occupants=[{"id": "hidden-person", "name": "hidden-npc"}]))
    assert view == LocalMap("traveling", transit_route_id="road", remaining_seconds=17)
    html = render_local_map(view)
    assert "17 ثانية" in html and "road" in html and "في الطريق" in html
    assert "hidden-" not in html and "<svg" not in html and "data-route-id" not in html


def test_empty_site_and_busy_player_have_no_invented_routes_or_people():
    scene = _scene(location_id="home", location_name="Home", occupants=[{"id": "carlos", "name": "Carlos"}],
                   exits=[], activity={"kind": "resting", "remaining_seconds": 120})
    view = project_local_map(scene)
    assert not view.roads and not view.people and view.activity == "resting"
    html = render_local_map(view)
    assert "لا توجد طرق مرئية" in html and "لا توجد شخصيات أخرى" in html
    assert "120 ثانية" in html and "يستريح" in html and "<svg" in html
    assert "<form" not in html and "data-route-id" not in html


@pytest.mark.parametrize("scene", [_scene("unrecognized", location_id="secret", location_name="Secret"),
                                  _scene("traveling", route_id="road", remaining_seconds=True),
                                  _scene("present", location_id="site", location_name=None)])
def test_unavailable_scene_does_not_render_private_or_invalid_fields(scene):
    view = project_local_map(scene)
    assert view == LocalMap("unavailable")
    html = render_local_map(view)
    assert "لا تتوفر خريطة" in html and "<svg" not in html and "secret" not in html and "road" not in html


def test_all_routes_are_drawn_and_untrusted_labels_are_escaped():
    label = '<script>alert("bad")</script>'
    route_id = 'road" onclick="bad'
    scene = _scene(location_id="site", location_name=label, exits=[
        {"route_id": route_id, "destination": label, "seconds": 1},
        *[{"route_id": f"road-{i}", "destination": f"site-{i}", "seconds": i} for i in range(1, 6)],
        {"route_id": "invalid", "destination": "invalid", "seconds": True},
    ], occupants=[{"id": 'person" bad="1', "name": label}])
    html = render_local_map(project_local_map(scene))
    assert html.count('data-route-id=') == 6
    assert html.count('<text ') == 7  # one current tile and six actual exits
    assert 'road&quot; onclick=&quot;bad' in html and '&lt;script&gt;' in html
    assert '<script>' not in html and ' onclick="' not in html and ' bad="1' not in html
    assert 'data-route-id="invalid"' not in html


def test_actual_gateway_map_changes_only_at_arrival(tmp_path):
    from carlos_sim import PlayerGateway, SQLiteEventStore, TimeEngine
    from test_player_gateway import setup_player_demo_world

    with SQLiteEventStore(tmp_path / "map.sqlite") as db:
        setup_player_demo_world(db)
        clock = TimeEngine(db)
        clock.open_session("world")
        try:
            gateway = PlayerGateway(db, clock, world_id="world", player_id="carlos")
            def check_read():
                before = db.verify("world").to_dict()
                rows = tuple(db.db.execute("SELECT seq, hash FROM events ORDER BY seq"))
                view = project_local_map(gateway.inspect())
                render_local_map(view)
                assert db.verify("world").to_dict() == before
                assert tuple(db.db.execute("SELECT seq, hash FROM events ORDER BY seq")) == rows
                return view
            market = check_read()
            assert market.location_id == "market" and {p.person_id for p in market.people} == {"nora", "basim"}
            assert market.roads == (MapRoad("road", "forest", 90),)
            gateway.move("road", command_id="map-travel", expected_revision=db.load("world").revision)
            assert check_read() == LocalMap("traveling", transit_route_id="road", remaining_seconds=90)
            gateway.wait(89, command_id="map-before", expected_revision=db.load("world").revision)
            assert check_read() == LocalMap("traveling", transit_route_id="road", remaining_seconds=1)
            gateway.wait(1, command_id="map-arrive", expected_revision=db.load("world").revision)
            forest = check_read()
            assert forest.location_id == "forest" and {p.person_id for p in forest.people} == {"sara"}
            assert db.verify("world").to_dict() == db.load("world").to_dict()
            assert db.db.execute("PRAGMA integrity_check").fetchone() == ("ok",)
        finally:
            clock.close_session("world")


def test_route_controls_use_exact_quoted_ids_once_and_sorted():
    from shlex import split

    special = "road with 'quote' and \"double\""
    view = LocalMap("present", "market", "Market", (
        MapRoad("a-road", "home", 90), MapRoad(special, "bakery", 40),
    ))
    calls = []

    def button(command, label):
        calls.append((split(command), label))
        return '<form method="post" action="/act"><button>route</button></form>'

    html = render_local_map(view, place_names={"home": "المنزل", "bakery": "المخبز"},
                            route_button=button)
    assert calls == [(["اذهب", "a-road"], "اذهب إلى المنزل · 90 ثانية"),
                     (["اذهب", special], "اذهب إلى المخبز · 40 ثانية")]
    assert html.count('<form method="post"') == 2
    assert html.count('data-route-id=') == 2
    assert "اختر الوجهة المرقمة" in html
    assert "&quot;double&quot;" in html and "&#x27;quote&#x27;" in html


@pytest.mark.parametrize("view", [
    LocalMap("traveling", transit_route_id="road", remaining_seconds=20),
    LocalMap("present", "market", "Market", (MapRoad("road", "home", 90),),
             activity="resting", remaining_seconds=120),
    LocalMap("present", "market", "Market", (MapRoad("road", "home", 90),),
             activity="foraging", remaining_seconds=20),
    LocalMap("unavailable"),
])
def test_route_controls_are_never_invoked_for_busy_or_unavailable_views(view):
    def forbidden(*args):
        raise AssertionError("route form generated when movement is unavailable")

    html = render_local_map(view, route_button=forbidden)
    assert "<form" not in html and "<button" not in html
    if view.status == "present":
        assert 'data-route-id="road"' in html  # visible road, no action
    else:
        assert 'data-route-id=' not in html
