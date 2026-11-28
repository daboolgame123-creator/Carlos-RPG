"""CAREER-UI-01A: read-only own local contracts and actual running work."""
from __future__ import annotations

from copy import deepcopy
from pathlib import Path
import sys
from types import SimpleNamespace

from carlos_sim import PlayerGateway, SQLiteEventStore, TimeEngine
from carlos_sim.player_work_scene import local_work_details
from test_career01_player_contract_selection import (
    WORLD, PLAYER, BAKER_RECIPE, WOODCUTTER_RECIPE, _seed, _event_rows,
)

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "scenarios" / "test_village"))
from play_village_work_panel import render_work_contracts
from play_village_web02_ui import _scene_panel, _actions_panel


def _recipe(site, worker, role="baker", wage=2):
    return dict(site_id=site, player_worker_id=worker, role=role,
                duration_seconds=90, wage_coin=wage,
                input_resource="grain", tool_resource="oven",
                output_resource="food", output_amount=2)


def _job(who, site, status, due=90):
    return dict(npc_id=who, site_id=site, status=status, due=due,
                recipe_id="baker", input_before=3, input_after=2,
                work_wage={"site_before": 4, "site_after": 2})


def _state():
    return SimpleNamespace(time=0, revision=13,
        production_recipes={
            "remote": _recipe("forest", "carlos", "woodcutter"),
            "other": _recipe("bakery", "other-player"),
            "npc": _recipe("bakery", None),
            "baker": _recipe("bakery", "carlos"),
        }, production_jobs={}, resources={"bakery": {"coin_copper": 20}})


def test_only_own_local_contract_terms():
    s = _state()
    assert local_work_details(s, "carlos", "bakery") == {"work_contracts": ({
        "recipe_id": "baker", "role": "baker", "duration_seconds": 90, "wage_coin": 2,
    },)}
    assert local_work_details(s, "carlos", "home") == {}
    assert local_work_details(s, "carlos", "forest")["work_contracts"][0]["recipe_id"] == "remote"


def test_running_job_is_own_local_and_timed():
    s = _state()
    s.time = 89
    s.production_jobs = {
        "own": _job("carlos", "bakery", "running"),
        "other": _job("other-player", "bakery", "running"),
        "past": _job("carlos", "bakery", "completed"),
    }
    assert local_work_details(s, "carlos", "bakery")["activity"] == {
        "kind": "working", "job_id": "own", "recipe_id": "baker", "remaining_seconds": 1,
    }
    s.time = 90
    s.production_jobs["own"]["status"] = "completed"
    assert "activity" not in local_work_details(s, "carlos", "bakery")


def test_read_is_detached_and_never_mutates_state():
    s = _state()
    before = deepcopy(vars(s))
    details = local_work_details(s, "carlos", "bakery")
    details["work_contracts"][0]["wage_coin"] = 999
    assert vars(s) == before
    assert local_work_details(s, "carlos", "bakery")["work_contracts"][0]["wage_coin"] == 2


def test_contract_order_stable():
    s = _state()
    s.production_recipes["a"] = _recipe("bakery", "carlos")
    assert [r["recipe_id"] for r in local_work_details(s, "carlos", "bakery")["work_contracts"]] == ["a", "baker"]


def _contract(**overrides):
    return dict(recipe_id="baker-contract", role="baker", duration_seconds=90,
                wage_coin=2, **overrides)


def test_empty_contracts_hide_section():
    assert render_work_contracts({}) == ""
    assert render_work_contracts({"work_contracts": ()}) == ""


def test_local_terms_readonly_without_guaranteed_wage():
    html = render_work_contracts({"work_contracts": (_contract(),)})
    assert "خباز" in html and "90 ثانية" in html and "2 نحاس" in html
    assert "baker-contract" in html and "قبل دفعه فعليًا" in html
    assert "<form" not in html and "<button" not in html


def test_escape_unknown_roles_and_contract_ids():
    row = _contract()
    row.update(role='<script>role</script>', recipe_id='a" onclick="x')
    html = render_work_contracts({"work_contracts": (row,)})
    assert '<script>' not in html and ' onclick="' not in html
    assert '&lt;script&gt;role&lt;/script&gt;' in html and '&quot;' in html


def test_do_not_render_private_fields():
    row = _contract(site_balance=20, worker_private="secret", hidden_id="secret2")
    html = render_work_contracts({"work_contracts": (row,), "hidden": "secret3"})
    assert "secret" not in html and "20" not in html


def test_inspect_local_contract_and_running_job_without_writes(tmp_path):
    with SQLiteEventStore(tmp_path / "career-ui01a.sqlite") as store:
        _seed(store)
        clock = TimeEngine(store)
        clock.open_session(WORLD)
        player = PlayerGateway(store, clock, world_id=WORLD, player_id=PLAYER)
        try:
            def read():
                before = store.verify(WORLD)
                rows = _event_rows(store)
                result = player.inspect()
                assert result == player.inspect()
                assert (result.time, result.revision) == (before.time, before.revision)
                scene_html = _scene_panel(result, "token")
                actions_html = _actions_panel(
                    result, player.supplies(), player.check_food(), "token", player.needs())
                assert store.verify(WORLD).to_dict() == before.to_dict()
                assert _event_rows(store) == rows
                return result, scene_html, actions_html

            def act(action, value, name):
                return action(value, command_id=name,
                              expected_revision=store.load(WORLD).revision)

            home, html, _ = read()
            assert "work_contracts" not in home.details
            assert "work-contracts" not in html
            act(player.move, "home-bakery", "career-ui-to-bakery")
            transit, html, _ = read()
            assert transit.status == "traveling"
            assert set(transit.details) == {"route_id", "remaining_seconds"}
            assert "work-contracts" not in html
            act(player.wait, 30, "career-ui-at-bakery")
            at_bakery, html, _ = read()
            assert at_bakery.details["work_contracts"] == ({
                "recipe_id": BAKER_RECIPE, "role": "baker",
                "duration_seconds": 90, "wage_coin": 2,
            },)
            assert "خباز" in html and BAKER_RECIPE in html and WOODCUTTER_RECIPE not in html
            started = act(player.work, BAKER_RECIPE, "career-ui-start")
            job_id = started.details["job_id"]
            working, html, actions = read()
            assert working.details["activity"] == {
                "kind": "working", "job_id": job_id, "recipe_id": BAKER_RECIPE,
                "remaining_seconds": 90,
            }
            assert "أكمل العمل" in html and "كارلوس يعمل" in html
            assert 'name="command" value="اذهب ' not in html
            assert 'name="command" value="استرح"' not in actions
            assert 'name="command" value="كل"' not in actions
            act(player.wait, 89, "career-ui-before-due")
            before, html, _ = read()
            assert before.details["activity"]["remaining_seconds"] == 1
            assert 'name="command" value="انتظر 1"' in html
            assert store.load(WORLD).resources[PLAYER]["coin_copper"] == 0
            act(player.wait, 1, "career-ui-finish")
            finished, html, _ = read()
            assert "activity" not in finished.details
            assert "أكمل العمل" not in html and 'name="command" value="اذهب ' in html
            assert store.load(WORLD).production_jobs[job_id]["work_wage"]["amount"] == 2
            act(player.move, "bakery-lumberyard", "career-ui-to-wood")
            assert "work_contracts" not in read()[0].details
            act(player.wait, 60, "career-ui-at-wood")
            at_wood, html, _ = read()
            assert at_wood.details["work_contracts"] == ({
                "recipe_id": WOODCUTTER_RECIPE, "role": "woodcutter",
                "duration_seconds": 120, "wage_coin": 2,
            },)
            assert "حطاب" in html and WOODCUTTER_RECIPE in html and BAKER_RECIPE not in html
            assert store.verify(WORLD).to_dict() == store.load(WORLD).to_dict()
        finally:
            clock.close_session(WORLD)
