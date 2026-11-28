"""01M: human-readable local names without adding routes or hidden knowledge."""
from pathlib import Path
import sys
from types import SimpleNamespace
from shlex import split

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'scenarios' / 'test_village'))
from play_village_ar import LOCATION_NAMES, NPC_NAMES, ROUTE_NAMES, SETTLEMENT_LABELS, lines_ar
from play_village_local_map import project_local_map, render_local_map


def test_named_roads_only_from_visible_projection():
    scene = SimpleNamespace(status='present', time=0, details={
        'location_id': 'home', 'location_name': 'Home',
        'exits': [{'route_id': 'home-market', 'destination': 'market', 'seconds': 90}],
        'occupants': [{'id': 'carlos', 'name': 'Carlos'}], 'activities': [],
        'hidden': {'ridge_market': 'secret'},
    })
    calls = []

    def button(command, label):
        calls.append((split(command), label))
        return '<button>test</button>'

    html = render_local_map(project_local_map(scene), place_names=LOCATION_NAMES,
        person_names=NPC_NAMES, route_names=ROUTE_NAMES, settlement_labels=SETTLEMENT_LABELS,
        route_button=button)
    assert 'قرية السهل' in html and 'درب السوق' in html
    assert 'قرية التل' not in html and 'طريق القوافل' not in html and 'secret' not in html
    assert calls == [(['اذهب', 'home-market'], 'اذهب إلى السوق · 90 ثانية')]
    cli = '\n'.join(lines_ar(scene))
    assert 'قرية السهل' in cli and 'درب السوق (home-market)' in cli
    assert 'طريق القوافل' not in cli


def test_named_road_during_travel_without_actions():
    scene = SimpleNamespace(status='traveling', time=2, details={
        'route_id': 'carpentry-ridge', 'remaining_seconds': 478,
        'exits': [{'route_id': 'ridge-market-homes', 'destination': 'ridge_home', 'seconds': 60}],
    })
    html = render_local_map(project_local_map(scene), route_names=ROUTE_NAMES,
                           settlement_labels=SETTLEMENT_LABELS)
    assert 'طريق القوافل' in html and 'carpentry-ridge' in html and '478 ثانية' in html
    assert 'درب المساكن' not in html and 'data-route-id=' not in html
    assert 'طريق القوافل' in '\n'.join(lines_ar(scene))


def test_road_name_escaped_and_unknown_road_retains_id():
    scene = SimpleNamespace(status='present', details={
        'location_id': 'new-place', 'location_name': 'New place',
        'exits': [{'route_id': 'unknown-road', 'destination': 'other', 'seconds': 12}],
    })
    view = project_local_map(scene)
    assert 'unknown-road' in render_local_map(view, route_names=ROUTE_NAMES)
    html = render_local_map(view, route_names={'unknown-road': '<script>bad</script>'})
    assert '&lt;script&gt;' in html and '<script>' not in html


def test_settlement_names_are_not_repeated_in_each_landmark():
    # The owner's updated naming convention applies to visible place names,
    # not to the stable IDs or to the separate settlement label.
    assert len(set(LOCATION_NAMES.values())) == len(LOCATION_NAMES)
    assert len(set(ROUTE_NAMES.values())) == len(ROUTE_NAMES)
    for village in set(SETTLEMENT_LABELS.values()):
        assert all(village not in name for name in LOCATION_NAMES.values())
        assert all(village not in name for name in ROUTE_NAMES.values())
    assert LOCATION_NAMES['ridge_field'] == 'حقل السنابل'
    assert LOCATION_NAMES['ridge_market'] == 'سوق السراج'
    assert LOCATION_NAMES['ridge_home'] == 'حي السنديان'
    assert ROUTE_NAMES['carpentry-ridge'] == 'طريق القوافل'
    assert ROUTE_NAMES['ridge-tools-field'] == 'درب الصفصاف'
