"""Shared workshop inputs/tools: explicit Carlos versus autonomous NPC work."""
from __future__ import annotations

import json

import pytest

from carlos_sim import (
    DomainEvent, LivingWorldEngine, PlayerGateway, SQLiteEventStore, TimeEngine,
    canonical_hash,
)
from carlos_sim.economic_autonomy import choose_local_production
from carlos_sim.store import InvalidEvent, RevisionConflict

WORLD = "player-npc-shared-work"
PLAYER = "carlos"
NPC = "basim"
SITE = "bakery"
HOME = "home"
# Sort the private player recipe before the NPC recipe: the planner must
# filter by authority, not accidentally succeed because of lexical order.
PLAYER_RECIPE = "a-carlos-bake"
NPC_RECIPE = "z-basim-bake"
WAGE = 2
DUE = 90


def _event(kind, data):
    return DomainEvent(kind, None, "finite shared workshop fixture", 0, data)


def _seed(store, grain, ovens, *, include_npc_recipe=True, site_copper=4):
    store.create_world(WORLD)
    events = [
        _event("LocationCreated", {"id": HOME, "name": "Home"}),
        _event("LocationCreated", {"id": SITE, "name": "Bakery"}),
        _event("RouteCreated", {
            "id": "home-bakery", "a": HOME, "b": SITE, "seconds": 60,
        }),
        _event("EntityCreated", {
            "id": PLAYER, "name": "Carlos", "location_id": SITE,
            "controller": "player",
        }),
        _event("EntityCreated", {
            "id": NPC, "name": "Basim", "location_id": SITE,
            "controller": "npc",
        }),
        _event("NPCConfigured", {
            "npc_id": NPC, "role": "baker",
            "needs": {"hunger": 10, "fatigue": 0, "safety": 0},
            "goals": {"earn": 40, "explore": 10, "survive": 30},
        }),
        _event("NPCRoutineConfigured", {
            "npc_id": NPC, "home_id": HOME, "workplace_id": SITE,
            "work_start": 0, "work_end": 20000,
        }),
    ]
    for owner, wallet in (
        (SITE, {"grain": grain, "food": 0, "oven": ovens, "coin_copper": site_copper}),
        (PLAYER, {"coin_copper": 0}),
        (NPC, {"coin_copper": 0, "labor_units": 0, "investigation_attempts": 0}),
    ):
        for resource, amount in wallet.items():
            events.append(_event("ResourceChanged", {
                "owner_id": owner, "resource": resource,
                "previous": None, "current": amount, "source": "initialization",
            }))
    recipe = {
        "site_id": SITE, "role": "baker",
        "input_resource": "grain", "input_amount": 1,
        "output_resource": "food", "output_amount": 2,
        "tool_resource": "oven", "duration_seconds": DUE, "wage_coin": WAGE,
    }
    events.append(_event("ProductionRecipeConfigured", {
        **recipe, "id": PLAYER_RECIPE, "player_worker_id": PLAYER,
    }))
    if include_npc_recipe:
        events.append(_event("ProductionRecipeConfigured", {
            **recipe, "id": NPC_RECIPE,
        }))
    store.append(WORLD, "shared-work-bootstrap", 0, events, bootstrap=True)


def _rows(store):
    return tuple(store.db.execute(
        "SELECT seq, command_id, payload, hash FROM events "
        "WHERE world_id=? ORDER BY seq", (WORLD,),
    ))


def _commands(store):
    return tuple(store.db.execute(
        "SELECT command_id FROM commands WHERE world_id=? ORDER BY command_id",
        (WORLD,),
    ))


def _gateway(store, clock):
    return PlayerGateway(
        store, clock, world_id=WORLD, player_id=PLAYER,
        engine=LivingWorldEngine(
            store, clock, economic_enabled=True, agriculture_enabled=True,
            economy_only_enabled=True,
        ),
    )


def _copper(state):
    return sum(wallet.get("coin_copper", 0)
               for wallet in state.resources.values())


def _run_order(path, first, grain, ovens, rejection):
    winner = PLAYER if first == "player" else NPC
    winning_recipe = PLAYER_RECIPE if first == "player" else NPC_RECIPE
    with SQLiteEventStore(path) as store:
        _seed(store, grain, ovens)
        opening = store.verify(WORLD)
        assert opening.production_jobs == {}
        assert _copper(opening) == 4
        intent = choose_local_production(opening, NPC)
        assert intent is not None and intent.recipe_id == NPC_RECIPE

        clock = TimeEngine(store)
        clock.open_session(WORLD)
        try:
            player = _gateway(store, clock)
            if first == "player":
                started = player.work(
                    PLAYER_RECIPE, command_id="player-starts",
                    expected_revision=opening.revision,
                )
                assert started.status == "production_started"

            # No explicit NPC work command is issued. The existing economic
            # planner sees the resources already reserved by any player job.
            player.wait(1, command_id="first-autonomous-tick",
                        expected_revision=store.load(WORLD).revision)
            running = store.verify(WORLD)
            assert running.time == 1
            assert len(running.production_jobs) == 1
            job_id, job = next(iter(running.production_jobs.items()))
            assert job["npc_id"] == winner
            assert job["recipe_id"] == winning_recipe
            assert job["status"] == "running"
            assert (job["started_at"], job["due"]) == (0, DUE)
            assert running.resources[SITE]["grain"] == grain - 1
            assert running.resources[SITE]["oven"] == ovens
            assert running.resources[SITE]["food"] == 0
            assert running.resources[SITE]["coin_copper"] == 4
            assert running.resources[PLAYER]["coin_copper"] == 0
            assert running.resources[NPC]["coin_copper"] == 0

            if first == "npc":
                rows_before = _rows(store)
                commands_before = _commands(store)
                with pytest.raises(RevisionConflict):
                    player.work(PLAYER_RECIPE, command_id="stale-start",
                                expected_revision=opening.revision)
                with pytest.raises(InvalidEvent, match=rejection):
                    player.work(PLAYER_RECIPE, command_id="blocked-start",
                                expected_revision=running.revision)
                assert store.verify(WORLD).to_dict() == running.to_dict()
                assert _rows(store) == rows_before
                assert _commands(store) == commands_before

            store.snapshot(WORLD)
            assert store.load(WORLD).to_dict() == running.to_dict()
            player.wait(DUE - 2, command_id="before-due",
                        expected_revision=running.revision)
            almost = store.verify(WORLD)
            assert almost.time == DUE - 1
            assert len(almost.production_jobs) == 1
            assert almost.production_jobs[job_id]["status"] == "running"
            assert almost.resources[SITE]["food"] == 0
            assert almost.resources[SITE]["coin_copper"] == 4
            assert almost.resources[PLAYER]["coin_copper"] == 0
            assert almost.resources[NPC]["coin_copper"] == 0

            player.wait(1, command_id="at-due",
                        expected_revision=almost.revision)
            final = store.verify(WORLD)
            assert final.time == DUE
            assert len(final.production_jobs) == 1
            receipt = final.production_jobs[job_id]
            assert receipt["status"] == "completed"
            assert receipt["finished_at"] == DUE
            assert receipt["work_wage"]["worker_id"] == winner
            assert receipt["work_wage"]["paid_at"] == DUE
            assert receipt["work_wage"]["amount"] == WAGE
            assert final.resources[SITE]["grain"] == grain - 1
            assert final.resources[SITE]["oven"] == ovens
            assert final.resources[SITE]["food"] == 2
            assert final.resources[SITE]["coin_copper"] == 4 - WAGE
            for worker in (PLAYER, NPC):
                assert final.resources[worker]["coin_copper"] == (
                    WAGE if worker == winner else 0)
            assert _copper(final) == 4
            assert PLAYER not in final.npcs

            rows = _rows(store)
            events = [json.loads(row[2]) for row in rows]
            starts = [event for event in events
                      if event["event_type"] == "ProductionStarted"]
            wages = [event for event in events
                     if event["event_type"] == "ProductionWagePaid"]
            assert len(starts) == len(wages) == 1
            assert starts[0]["actor_id"] == winner
            assert starts[0]["data"]["recipe_id"] == winning_recipe
            if winner == NPC:
                assert starts[0]["cause"].startswith("autonomous production:")
            else:
                assert starts[0]["cause"] == (
                    "player explicitly started contracted local production")
            assert wages[0]["data"] == {"job_id": job_id, "amount": WAGE}

            saved = final.to_dict()
            store.snapshot(WORLD)
            assert store.load(WORLD).to_dict() == saved
            assert store.verify(WORLD).to_dict() == saved
            assert store.db.execute("PRAGMA integrity_check").fetchone() == ("ok",)
            assert store.db.execute("PRAGMA foreign_key_check").fetchall() == []
        finally:
            clock.close_session(WORLD)

    with SQLiteEventStore(path) as reopened:
        assert reopened.load(WORLD).to_dict() == saved
        assert reopened.verify(WORLD).to_dict() == saved
        assert _rows(reopened) == rows
        assert reopened.db.execute("PRAGMA integrity_check").fetchone() == ("ok",)
    return canonical_hash(saved), rows


@pytest.mark.parametrize("first", ["player", "npc"])
@pytest.mark.parametrize("grain,ovens,rejection", [
    (1, 2, "insufficient or unknown"),
    (2, 1, "worksite tool already reserved"),
], ids=["last-grain", "last-oven"])
def test_player_and_npc_share_finite_workshop(tmp_path, first, grain, ovens, rejection):
    first_run = _run_order(tmp_path / "first.sqlite", first, grain, ovens, rejection)
    repeat = _run_order(tmp_path / "repeat.sqlite", first, grain, ovens, rejection)
    assert first_run == repeat


def test_npc_ignores_player_only_contract_without_breaking_time(tmp_path):
    with SQLiteEventStore(tmp_path / "private-contract.sqlite") as store:
        _seed(store, grain=1, ovens=1, include_npc_recipe=False)
        opening = store.verify(WORLD)
        assert choose_local_production(opening, NPC) is None
        clock = TimeEngine(store)
        clock.open_session(WORLD)
        try:
            player = _gateway(store, clock)
            player.wait(1, command_id="npc-has-no-contract",
                        expected_revision=opening.revision)
            idle = store.verify(WORLD)
            assert idle.time == 1
            assert idle.production_jobs == {}
            assert idle.resources[SITE]["grain"] == 1
            assert idle.resources[SITE]["food"] == 0
            assert idle.resources[SITE]["coin_copper"] == 4
            started = player.work(
                PLAYER_RECIPE, command_id="explicit-private-contract",
                expected_revision=idle.revision,
            )
            assert started.status == "production_started"
            player.wait(DUE, command_id="finish-private-contract",
                        expected_revision=started.revision)
            final = store.verify(WORLD)
            assert final.time == 1 + DUE
            assert len(final.production_jobs) == 1
            assert final.production_jobs[started.details["job_id"]]["status"] == "completed"
            assert final.resources[SITE]["grain"] == 0
            assert final.resources[SITE]["food"] == 2
            assert final.resources[PLAYER]["coin_copper"] == WAGE
            assert final.resources[NPC]["coin_copper"] == 0
            assert _copper(final) == 4
            assert store.db.execute("PRAGMA integrity_check").fetchone() == ("ok",)
        finally:
            clock.close_session(WORLD)
