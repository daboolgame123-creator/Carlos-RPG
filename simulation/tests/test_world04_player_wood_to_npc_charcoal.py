"""A real player-produced timber unit supplies an independent NPC industry."""
from __future__ import annotations

import json

import pytest

from carlos_sim import (
    DomainEvent, LivingWorldEngine, PlayerGateway, SQLiteEventStore, TimeEngine,
    canonical_hash,
)
from carlos_sim.store import InvalidEvent

WORLD = "player-wood-to-npc-charcoal"
PLAYER = "carlos"
KEEPER = "forest_keeper"
BURNER = "charcoal_worker"
HOME = "home"
FOREST = "lumberyard"
KILN = "charcoal_kiln"
CUT = "player-finite-timber"
BURN = "npc-finite-charcoal"


def _event(kind, data):
    return DomainEvent(kind, None, "finite player-to-NPC production fixture", 0, data)


def _seed(store):
    store.create_world(WORLD)
    events = [
        *[_event("LocationCreated", {"id": site, "name": site})
          for site in (HOME, FOREST, KILN)],
        _event("RouteCreated", {
            "id": "forest-kiln", "a": FOREST, "b": KILN, "seconds": 35,
        }),
        _event("EntityCreated", {
            "id": PLAYER, "name": "Carlos", "controller": "player",
            "location_id": FOREST,
        }),
    ]
    for who, role, site in (
        (KEEPER, "woodcutter", FOREST),
        (BURNER, "charcoal_burner", KILN),
    ):
        events.extend([
            _event("EntityCreated", {
                "id": who, "name": who, "controller": "npc",
                "location_id": site,
            }),
            _event("NPCConfigured", {
                "npc_id": who, "role": role,
                "needs": {"hunger": 10, "fatigue": 0, "safety": 0},
                "goals": {"earn": 40, "explore": 10, "survive": 30},
            }),
            _event("NPCRoutineConfigured", {
                "npc_id": who, "home_id": HOME, "workplace_id": site,
                "work_start": 0, "work_end": 20000,
            }),
        ])
    for owner, wallet in (
        (FOREST, {"standing_timber": 1, "wood": 0, "axe": 1, "coin_copper": 2}),
        (KILN, {"wood": 0, "charcoal": 0, "kiln_tool": 1, "coin_copper": 1}),
        (PLAYER, {"coin_copper": 0}),
        (KEEPER, {"coin_copper": 0}),
        (BURNER, {"wood": 0, "coin_copper": 1}),
    ):
        for item, amount in wallet.items():
            events.append(_event("ResourceChanged", {
                "owner_id": owner, "resource": item, "previous": None,
                "current": amount, "source": "initialization",
            }))
    events.extend([
        _event("MarketStallConfigured", {"site_id": FOREST, "keeper_id": KEEPER}),
        _event("ProductionRecipeConfigured", {
            "id": CUT, "site_id": FOREST, "role": "woodcutter",
            "input_resource": "standing_timber", "input_amount": 1,
            "output_resource": "wood", "output_amount": 1,
            "tool_resource": "axe", "duration_seconds": 10,
            "wage_coin": 2, "player_worker_id": PLAYER,
        }),
        _event("ProductionRecipeConfigured", {
            "id": BURN, "site_id": KILN, "role": "charcoal_burner",
            "input_resource": "wood", "input_amount": 1,
            "output_resource": "charcoal", "output_amount": 1,
            "tool_resource": "kiln_tool", "duration_seconds": 120,
            "wage_coin": 1,
        }),
    ])
    store.append(WORLD, "finite-chain-bootstrap", 0, events, bootstrap=True)


def _rows(store):
    return tuple(store.db.execute(
        "SELECT seq, command_id, payload, hash FROM events "
        "WHERE world_id=? ORDER BY seq", (WORLD,),
    ))


def _copper(state):
    return sum(wallet.get("coin_copper", 0) for wallet in state.resources.values())


def _run(path):
    with SQLiteEventStore(path) as store:
        _seed(store)
        initial = store.verify(WORLD)
        assert initial.production_jobs == {}
        assert initial.market_offers == initial.market_trades == {}
        assert initial.resources[FOREST]["wood"] == 0
        assert initial.resources[KILN]["wood"] == initial.resources[KILN]["charcoal"] == 0
        assert initial.resources[BURNER]["wood"] == 0
        assert _copper(initial) == 4
        clock = TimeEngine(store)
        clock.open_session(WORLD)
        try:
            # Focused economy: real navigation, market, production and wages.
            # No unrelated survival or general village-life claim.
            player = PlayerGateway(
                store, clock, world_id=WORLD, player_id=PLAYER,
                engine=LivingWorldEngine(
                    store, clock, economic_enabled=True, agriculture_enabled=True,
                    economy_only_enabled=True, navigation_enabled=True,
                    routines_enabled=True, multi_professional_markets_enabled=True,
                ),
            )
            start = player.work(CUT, command_id="carlos-cut",
                                expected_revision=initial.revision)
            cut_id = start.details["job_id"]
            assert start.status == "production_started"
            running = store.verify(WORLD)
            assert running.resources[FOREST]["standing_timber"] == 0
            assert running.resources[FOREST]["wood"] == 0
            player.wait(9, command_id="before-cut",
                        expected_revision=running.revision)
            early = store.verify(WORLD)
            assert early.time == 9
            assert early.production_jobs[cut_id]["status"] == "running"
            assert early.resources[FOREST]["wood"] == 0
            assert early.resources[PLAYER]["coin_copper"] == 0
            assert not early.market_trades
            assert early.resources[KILN]["charcoal"] == 0
            player.wait(1, command_id="finish-cut",
                        expected_revision=early.revision)
            cut = store.verify(WORLD)
            assert cut.time == 10
            assert cut.production_jobs[cut_id]["status"] == "completed"
            assert cut.production_jobs[cut_id]["output_after"] == 1
            assert cut.production_jobs[cut_id]["work_wage"]["paid_at"] == 10
            assert cut.production_jobs[cut_id]["work_wage"]["amount"] == 2
            assert cut.resources[PLAYER]["coin_copper"] == 2
            assert cut.resources[FOREST]["wood"] == 1
            assert cut.resources[FOREST]["coin_copper"] == 0
            assert not cut.market_trades
            assert cut.resources[KILN]["charcoal"] == 0
            assert _copper(cut) == 4
            store.snapshot(WORLD)
            assert store.load(WORLD).to_dict() == cut.to_dict()

            # Only a human wait advances time. No NPC order, manual market
            # quote, material deposit, travel or additional stock is injected.
            player.wait(590, command_id="observe-independent-industry",
                        expected_revision=cut.revision)
            final = store.verify(WORLD)
            assert final.time == 600
            assert len(final.production_jobs) == 2
            npc_jobs = [job for job in final.production_jobs.values()
                        if job["recipe_id"] == BURN]
            assert len(npc_jobs) == 1
            job = npc_jobs[0]
            assert job["npc_id"] == BURNER
            assert job["status"] == "completed"
            assert job["output_before"] == 0 and job["output_after"] == 1
            assert job["finished_at"] == job["due"]
            assert job["due"] - job["started_at"] == 120
            assert job["work_wage"]["worker_id"] == BURNER
            assert job["work_wage"]["amount"] == 1
            assert job["work_wage"]["paid_at"] == job["due"]

            assert len(final.market_trades) == 1
            trade = next(iter(final.market_trades.values()))
            assert (trade["buyer_id"], trade["seller_id"], trade["stock_owner_id"],
                    trade["site_id"], trade["resource"], trade["quantity"],
                    trade["total_paid"]) == (BURNER, KEEPER, FOREST, FOREST, "wood", 1, 1)
            assert trade["executed_at"] >= cut.time
            assert (trade["goods_source_before"], trade["goods_source_after"],
                    trade["goods_target_before"], trade["goods_target_after"]) == (1, 0, 0, 1)
            trips = sorted((trip for trip in final.travels.values()
                            if trip["npc_id"] == BURNER),
                           key=lambda trip: trip["arrived_at"])
            assert len(trips) == 2
            assert all(trip["status"] == "arrived" for trip in trips)
            assert [trip["destination"] for trip in trips] == [FOREST, KILN]
            assert trips[0]["arrived_at"] <= trade["executed_at"] <= trips[1]["arrived_at"]
            assert trips[1]["arrived_at"] <= job["started_at"]
            assert final.resources[FOREST]["standing_timber"] == 0
            assert final.resources[FOREST]["wood"] == 0
            assert final.resources[BURNER]["wood"] == 0
            assert final.resources[KILN]["wood"] == 0
            assert final.resources[KILN]["charcoal"] == 1
            assert final.resources[FOREST]["axe"] == final.resources[KILN]["kiln_tool"] == 1
            assert final.resources[PLAYER]["coin_copper"] == 2
            assert final.resources[FOREST]["coin_copper"] == 1
            assert final.resources[KILN]["coin_copper"] == 0
            assert final.resources[BURNER]["coin_copper"] == 1
            assert final.resources[KEEPER]["coin_copper"] == 0
            assert _copper(final) == 4
            assert PLAYER not in final.npcs

            rows = _rows(store)
            events = [json.loads(row[2]) for row in rows]
            deposits = [event for event in events
                        if event["event_type"] == "WorkshopMaterialDeposited"]
            assert len(deposits) == 1
            assert deposits[0]["actor_id"] == BURNER
            assert deposits[0]["data"] == {"site_id": KILN, "resource": "wood", "quantity": 1}
            assert trade["executed_at"] <= deposits[0]["time"] <= job["started_at"]
            starts = [event for event in events if event["event_type"] == "ProductionStarted"]
            assert len(starts) == 2
            assert starts[0]["actor_id"] == PLAYER
            assert starts[1]["actor_id"] == BURNER
            assert starts[1]["cause"].startswith("autonomous production:")
            assert len([event for event in events
                        if event["event_type"] == "ProductionWagePaid"]) == 2

            # The forest still has only one coin after the sale, but a retry
            # may also be denied by the funded-wage gate. Either way, the
            # exhausted timber cannot be harvested or paid again.
            with pytest.raises(InvalidEvent, match="locally funded|insufficient or unknown"):
                player.work(CUT, command_id="no-more-timber",
                            expected_revision=final.revision)
            assert store.verify(WORLD).to_dict() == final.to_dict()
            assert _rows(store) == rows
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


def test_carlos_wood_supplies_independent_npc_charcoal_industry(tmp_path):
    first = _run(tmp_path / "first.sqlite")
    repeat = _run(tmp_path / "repeat.sqlite")
    assert first == repeat
