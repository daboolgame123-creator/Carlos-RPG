"""MAP-01A: read-only local schematic, not a geographic or simulation map.

Only an existing PlayerGateway.inspect result is accepted as world input.
No store, clock, commands, global map, or external assets are used here.
"""
from __future__ import annotations

from collections.abc import Callable, Mapping
from dataclasses import dataclass
from html import escape
from shlex import quote
from typing import Any


@dataclass(frozen=True)
class MapRoad:
    route_id: str
    destination: str
    seconds: int


@dataclass(frozen=True)
class MapPerson:
    person_id: str
    name: str
    activity: str | None


@dataclass(frozen=True)
class LocalMap:
    status: str
    location_id: str | None = None
    location_name: str | None = None
    roads: tuple[MapRoad, ...] = ()
    people: tuple[MapPerson, ...] = ()
    transit_route_id: str | None = None
    remaining_seconds: int | None = None
    activity: str | None = None


VISIBLE_ACTIVITIES = {
    "working": "يعمل", "producing": "ينتج", "resting": "يستريح",
    "foraging": "يجمع الطعام",
}
PLAYER_ACTIVITIES = {"resting": "يستريح", "foraging": "يبحث عن الطعام", "working": "يعمل"}


def _string(value: Any) -> bool:
    return isinstance(value, str) and bool(value.strip())


def _seconds(value: Any, minimum: int = 0) -> bool:
    return type(value) is int and value >= minimum


def _rows(value: Any):
    return (row for row in value if isinstance(row, Mapping)) if isinstance(
        value, (tuple, list)) else ()


def project_local_map(scene: Any, *, player_id: str = "carlos") -> LocalMap:
    """Copy allowlisted, observable values; never inspect the world itself."""
    status = getattr(scene, "status", None)
    details = getattr(scene, "details", None)
    if not isinstance(details, Mapping):
        return LocalMap("unavailable")
    if status == "traveling":
        route = details.get("route_id")
        remaining = details.get("remaining_seconds")
        if _string(route) and _seconds(remaining):
            return LocalMap("traveling", transit_route_id=route,
                            remaining_seconds=remaining)
        return LocalMap("unavailable")
    here, name = details.get("location_id"), details.get("location_name")
    if status != "present" or not _string(here) or not _string(name):
        return LocalMap("unavailable")

    roads = tuple(sorted((MapRoad(row["route_id"], row["destination"], row["seconds"])
                         for row in _rows(details.get("exits"))
                         if _string(row.get("route_id")) and _string(row.get("destination"))
                         and _seconds(row.get("seconds"), 1)), key=lambda road: road.route_id))
    activities = {row["actor_id"]: row["activity"]
                  for row in _rows(details.get("activities"))
                  if _string(row.get("actor_id")) and _string(row.get("activity"))
                  and row["activity"] in VISIBLE_ACTIVITIES}
    people = tuple(sorted((MapPerson(row["id"], row["name"], activities.get(row["id"]))
                          for row in _rows(details.get("occupants"))
                          if _string(row.get("id")) and _string(row.get("name"))
                          and row["id"] != player_id), key=lambda person: person.person_id))
    activity = details.get("activity")
    kind = None
    remaining = None
    if isinstance(activity, Mapping):
        candidate = activity.get("kind")
        seconds = activity.get("remaining_seconds")
        if _string(candidate) and candidate in PLAYER_ACTIVITIES and _seconds(seconds):
            kind, remaining = candidate, seconds
    return LocalMap("present", here, name, roads, people,
                    remaining_seconds=remaining, activity=kind)


def _h(value: Any) -> str:
    return escape(str(value), quote=True)


def _tile(x: int, y: int, *, current: bool, label: str) -> str:
    # All coordinates and labels are generated from display slots, not geography.
    top = "#d8ad62" if current else "#76a3b5"
    return (
        f'<polygon points="{x-24},{y} {x},{y+15} {x},{y+21} {x-24},{y+6}" fill="#395367"/>'
        f'<polygon points="{x},{y+15} {x+24},{y} {x+24},{y+6} {x},{y+21}" fill="#243d4e"/>'
        f'<polygon points="{x},{y-15} {x+24},{y} {x},{y+15} {x-24},{y}" fill="{top}" stroke="#dce9e9"/>'
        f'<text x="{x}" y="{y+4}" text-anchor="middle" font-size="12" fill="#142330">{label}</text>'
    )


def _diagram(count: int) -> str:
    positions = [(76 if index % 2 == 0 else 244, 86 + (index // 2) * 58)
                 for index in range(count)]
    height = positions[-1][1] + 29 if positions else 61
    parts = [f'<svg class="local-map-diagram" viewBox="0 0 320 {height}" width="100%" '
             f'height="{height}" aria-hidden="true" focusable="false">']
    if positions:
        parts.append(f'<path d="M160 42 V{positions[-1][1]}" fill="none" '
                     'stroke="#8eaebc" stroke-width="2" stroke-dasharray="4 4"/>')
    for index, (x, y) in enumerate(positions, 1):
        parts.append(f'<path d="M160 {y} H{x}" fill="none" stroke="#8eaebc" stroke-width="2"/>')
        parts.append(_tile(x, y, current=False, label=str(index)))
    parts.append(_tile(160, 22, current=True, label="&#9679;"))
    return "".join(parts) + "</svg>"


def render_local_map(view: LocalMap, *, place_names: Mapping[str, str] | None = None,
                     person_names: Mapping[str, str] | None = None,
                     route_names: Mapping[str, str] | None = None,
                     settlement_labels: Mapping[str, str] | None = None,
                     route_button: Callable[[str, str], str] | None = None) -> str:
    """Render local HTML; optionally use the trusted existing POST form builder.

    The callback receives a quoted command and plain label, not raw user markup.
    It is never called for a traveling or visibly busy player.
    """
    places, names = place_names or {}, person_names or {}
    roads, settlements = route_names or {}, settlement_labels or {}
    parts = ['<section class="local-map" aria-label="الخريطة المحلية"><h3>الخريطة المحلية</h3>']
    if view.status == "traveling":
        label = roads.get(view.transit_route_id)
        prefix = f'{_h(label)} · ' if label else ''
        parts.append(f'<p>كارلوس في الطريق: {prefix}<bdi>{_h(view.transit_route_id)}</bdi> · '
                     f'متبقّي {_h(view.remaining_seconds)} ثانية.</p>')
    elif view.status == "present":
        name = places.get(view.location_id, view.location_name)
        parts.append(f'<p>موقعك: <strong>{_h(name)}</strong> (<bdi>{_h(view.location_id)}</bdi>)</p>')
        if view.location_id in settlements:
            parts.append(f'<p class="settlement-name">القرية: <strong>{_h(settlements[view.location_id])}</strong></p>')
        if view.activity in PLAYER_ACTIVITIES:
            parts.append(f'<p>كارلوس {PLAYER_ACTIVITIES[view.activity]} · '
                         f'متبقّي {_h(view.remaining_seconds)} ثانية.</p>')
        parts.extend(['<figure>', _diagram(len(view.roads)),
                      '<figcaption>مخطط للطرق المرئية؛ ليس مقياسًا للمسافة أو الاتجاه. '
                      'المعين الذهبي موقعك، والأرقام تطابق القائمة.</figcaption></figure>',
                      '<h4>الطرق المرئية</h4>'])
        if view.roads and route_button is not None and view.activity is None:
            parts.append('<p class="muted">اختر الوجهة المرقمة لبدء الرحلة.</p>')
        if view.roads:
            parts.append('<ol class="local-map-roads">')
            for road in view.roads:
                destination = places.get(road.destination, road.destination)
                title = roads.get(road.route_id)
                named_road = (f'<span class="muted local-map-road-name">{_h(title)} · </span>' if title else "")
                if route_button is not None and view.activity is None:
                    # Route IDs can contain spaces or quotes. Preserve the exact
                    # ID through shlex parsing, then let the POST builder escape it.
                    command = "اذهب " + quote(road.route_id)
                    label = f"اذهب إلى {destination} · {road.seconds} ثانية"
                    parts.append(f'<li data-route-id="{_h(road.route_id)}">'
                                 + route_button(command, label)
                                 + named_road
                                 + f'<bdi class="local-map-route-id">{_h(road.route_id)}</bdi></li>')
                else:
                    parts.append(f'<li data-route-id="{_h(road.route_id)}">{_h(destination)} · '
                                 f'{road.seconds} ثانية · ' + named_road
                                 + f'<bdi>{_h(road.route_id)}</bdi></li>')
            parts.append('</ol>')
        else:
            parts.append('<p>لا توجد طرق مرئية من موقعك.</p>')
        parts.append('<h4>الحاضرون هنا</h4>')
        if view.people:
            parts.append('<ul class="local-map-people">')
            for person in view.people:
                label = names.get(person.person_id, person.name)
                activity = VISIBLE_ACTIVITIES.get(person.activity, "موجود هنا")
                parts.append(f'<li data-person-id="{_h(person.person_id)}">'
                             f'{_h(label)} · {activity}</li>')
            parts.append('</ul>')
        else:
            parts.append('<p>لا توجد شخصيات أخرى حاضرة.</p>')
    else:
        parts.append('<p>لا تتوفر خريطة محلية لهذا المشهد.</p>')
    return "".join(parts) + "</section>"
