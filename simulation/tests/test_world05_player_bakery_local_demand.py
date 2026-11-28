"""Player baking, independent NPC meals, and real sales funding the next job."""
from __future__ import annotations

import json

import pytest

from carlos_sim import DomainEvent, LivingWorldEngine, PlayerGateway, SQLiteEventStore, TimeEngine
from carlos_sim.store import InvalidEvent

WORLD = "player-bakery-local-demand"
PLAYER = "carlos"
SITE = "bakery"
HOME = "home"
KEEPER = "basim"
BUYERS = ("buyer-a", "buyer-b")
RECIPE = "carlos-paid-baking"
WAGE = 2
PRICE = 2
DURATION = 90


def _event(kind, data):
    return DomainEvent(kind, None, "finite player-bakery demand fixture", 0, data)


def _seed(store, local_customers):
    store.create_world(WORLD)
    events = [
        _event("LocationCreated", {"id": SITE, "name": "Bakery"}),
        _event("LocationCreated", {"id": HOME, "name": "Home"}),
        _event("EntityCreated", {
            "id": PLAYER, "name": "Carlos", "controller": "player",
            "location_id": SITE,
        }),
    ]
    for who in (KEEPER, *BUYERS):
        is_keeper = who == KEEPER
        events.extend([
            _event("EntityCreated", {
                "id": who, "name": who, "controller": "npc",
                "location_id": SITE if is_keeper or local_customers else HOME,
            }),
            _event("NPCConfigured", {
                "npc_id": who, "role": "merchant" if is_keeper else "resident",
                "needs": {"hunger": 10 if is_keeper else 75, "fatigue": 0, "safety": 0},
                "goals": {"earn": 10, "explore": 10, "survive": 30},
            }),
        ])
    for owner, wallet in (
        (SITE, {"grain": 2, "food": 0, "oven": 1, "coin_copper": WAGE}),
        (PLAYER, {"coin_copper": 0, "food": 0}),
        (KEEPER, {"coin_copper": 0, "food": 0}),
        *((who, {"coin_copper": PRICE, "food": 0}) for who in BUYERS),
    ):
        for resource, amount in wallet.items():
            events.append(_event("ResourceChanged", {
                "owner_id": owner, "resource": resource,
                "previous": None, "current": amount,
                "source": "initialization",
            }))
    events.extend([
        _event("MarketStallConfigured", {"site_id": SITE, "keeper_id": KEEPER}),
        _event("ProductionRecipeConfigured", {
            "id": RECIPE, "site_id": SITE, "role": "baker",
            "input_resource": "grain", "input_amount": 1,
            "output_resource": "food", "output_amount": 1,
            "tool_resource": "oven", "duration_seconds": DURATION,
            "wage_coin": WAGE, "player_worker_id": PLAYER,
        }),
    ])
    store.append(WORLD, "bakery-demand-bootstrap", 0, events, bootstrap=True)


def _rows(store):
    return tuple(store.db.execute(
        "SELECT seq, command_id, payload, hash FROM events "
        "WHERE world_id=? ORDER BY seq", (WORLD,),
    ))


def _copper(state):
    return sum(wallet.get("coin_copper", 0) for wallet in state.resources.values())


def _cycle(store, player, index):
    before = store.verify(WORLD)
    start = player.work(RECIPE, command_id=f"bake-{index}",
                        expected_revision=before.revision)
    assert start.status == "production_started"
    job_id = start.details["job_id"]
    running = store.verify(WORLD)
    assert running.resources[SITE]["grain"] == before.resources[SITE]["grain"] - 1
    assert running.resources[SITE]["coin_copper"] == WAGE
    assert running.resources[PLAYER]["coin_copper"] == (index - 1) * WAGE
    player.wait(DURATION - 1, command_id=f"before-due-{index}",
                expected_revision=running.revision)
    almost = store.verify(WORLD)
    assert almost.time == index * DURATION - 1
    assert almost.production_jobs[job_id]["status"] == "running"
    assert almost.resources[SITE]["food"] == 0
    assert almost.resources[PLAYER]["coin_copper"] == (index - 1) * WAGE
    assert len(almost.market_trades) == len(almost.consumptions) == index - 1
    assert _copper(almost) == 6
    result = player.wait(1, command_id=f"due-{index}",
                         expected_revision=almost.revision)
    after = store.verify(WORLD)
    assert after.time == index * DURATION
    receipt = after.production_jobs[job_id]
    assert receipt["status"] == "completed"
    assert receipt["finished_at"] == index * DURATION
    assert receipt["output_before"] == 0 and receipt["output_after"] == 1
    assert receipt["work_wage"]["worker_id"] == PLAYER
    assert receipt["work_wage"]["paid_at"] == index * DURATION
    assert receipt["work_wage"]["amount"] == WAGE
    assert after.resources[PLAYER]["coin_copper"] == index * WAGE
    assert _copper(after) == 6
    return after, result, job_id


def _run(path, local_customers):
    with SQLiteEventStore(path) as store:
        _seed(store, local_customers)
        initial = store.verify(WORLD)
        assert initial.resources[SITE]["grain"] == 2
        assert initial.resources[SITE]["food"] == 0
        assert initial.resources[SITE]["coin_copper"] == WAGE
        assert initial.production_jobs == initial.market_trades == initial.consumptions == {}
        assert _copper(initial) == 6
        clock = TimeEngine(store)
        clock.open_session(WORLD)
        try:
            player = PlayerGateway(
                store, clock, world_id=WORLD, player_id=PLAYER,
                engine=LivingWorldEngine(
                    store, clock, economic_enabled=True, agriculture_enabled=True,
                    economy_only_enabled=True, consumption_enabled=True,
                ),
            )
            first, result, _ = _cycle(store, player, 1)
            if local_customers:
                assert first.resources[SITE]["coin_copper"] == WAGE
                assert first.resources[SITE]["food"] == 0
                assert len(first.market_trades) == len(first.consumptions) == 1
                first_trade = next(iter(first.market_trades.values()))
                first_buyer = first_trade["buyer_id"]
                assert first_buyer in BUYERS
                assert result.details["nearby_meals"] == (
                    {"npc_id": first_buyer, "activity": "eating", "at": DURATION},
                )
                store.snapshot(WORLD)
                assert store.load(WORLD).to_dict() == first.to_dict()

                # The employer had only one wage at genesis. The first
                # customer's actual payment is the only source of wage two.
                final, _, _ = _cycle(store, player, 2)
                assert len(final.production_jobs) == 2
                assert final.resources[SITE]["grain"] == 0
                assert final.resources[SITE]["food"] == 0
                assert final.resources[SITE]["coin_copper"] == WAGE
                assert final.resources[PLAYER]["coin_copper"] == 2 * WAGE
                assert len(final.market_trades) == len(final.consumptions) == 2
                assert {trade["buyer_id"] for trade in final.market_trades.values()} == set(BUYERS)
                for trade in final.market_trades.values():
                    assert (trade["seller_id"], trade["stock_owner_id"], trade["site_id"],
                            trade["resource"], trade["quantity"], trade["total_paid"]) == (
                        KEEPER, SITE, SITE, "food", 1, PRICE,
                    )
                    assert (trade["goods_source_before"], trade["goods_source_after"],
                            trade["goods_target_before"], trade["goods_target_after"]) == (1, 0, 0, 1)
                    meal = next(m for m in final.consumptions.values()
                                if m["npc_id"] == trade["buyer_id"])
                    assert meal["consumed_at"] == trade["executed_at"]
                    assert meal["location_id"] == SITE
                    assert (meal["food_before"], meal["food_after"]) == (1, 0)
                    assert (meal["hunger_before"], meal["hunger_after"]) == (75, 50)
                for buyer in BUYERS:
                    assert final.resources[buyer]["coin_copper"] == 0
                    assert final.resources[buyer]["food"] == 0
                    assert final.npcs[buyer]["needs"]["hunger"] == 50
                rejection = "insufficient or unknown"
                expected_jobs = 2
            else:
                # Same opening money and grain, but the customers are not
                # at this market. Remote money is not an employer resource.
                final = first
                assert final.resources[SITE]["grain"] == 1
                assert final.resources[SITE]["food"] == 1
                assert final.resources[SITE]["coin_copper"] == 0
                assert final.resources[PLAYER]["coin_copper"] == WAGE
                assert not final.market_trades and not final.consumptions
                for buyer in BUYERS:
                    assert final.resources[buyer]["coin_copper"] == PRICE
                    assert final.npcs[buyer]["needs"]["hunger"] == 75
                rejection = "locally funded"
                expected_jobs = 1

            rows = _rows(store)
            with pytest.raises(InvalidEvent, match=rejection):
                player.work(RECIPE, command_id="denied-extra-job",
                            expected_revision=final.revision)
            assert store.verify(WORLD).to_dict() == final.to_dict()
            assert _rows(store) == rows
            assert _copper(final) == 6
            assert PLAYER not in final.npcs
            events = [json.loads(row[2]) for row in rows]
            assert sum(event["event_type"] == "ProductionStarted" for event in events) == expected_jobs
            assert sum(event["event_type"] == "ProductionWagePaid" for event in events) == expected_jobs
            # Verify causal order of settlement, sale, meal, next start,
            # rather than counting only ending balances.
            if local_customers:
                relevant = [event["event_type"] for event in events if event["event_type"] in {
                    "ProductionStarted", "ProductionWagePaid", "MarketTradeExecuted", "NPCFoodConsumed",
                }]
                assert relevant == [
                    "ProductionStarted", "ProductionWagePaid", "MarketTradeExecuted", "NPCFoodConsumed",
                ] * 2
            saved = final.to_dict()
            store.snapshot(WORLD)
            assert store.load(WORLD).to_dict() == saved
            assert store.verify(WORLD).to_dict() == saved
            assert store.db.execute("PRAGMA integrity_check").fetchone() == ("ok",)
        finally:
            clock.close_session(WORLD)
    with SQLiteEventStore(path) as reopened:
        assert reopened.load(WORLD).to_dict() == saved
        assert reopened.verify(WORLD).to_dict() == saved
        assert _rows(reopened) == rows
        assert reopened.db.execute("PRAGMA integrity_check").fetchone() == ("ok",)
    return saved, rows


@pytest.mark.parametrize("local_customers", [True, False], ids=["local-demand", "remote-customers"])
def test_player_food_sales_fund_next_wage_only_with_real_local_buyers(tmp_path, local_customers):
    first = _run(tmp_path / "first.sqlite", local_customers)
    repeated = _run(tmp_path / "repeat.sqlite", local_customers)
    assert first == repeated
