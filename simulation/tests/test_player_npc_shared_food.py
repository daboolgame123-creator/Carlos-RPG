"""One finite food unit shared by explicit player and autonomous NPC purchases."""
from __future__ import annotations

import json
import sys
from pathlib import Path

import pytest

from carlos_sim import (
    DomainEvent, LivingWorldEngine, NPCMarketService, PlayerGateway,
    SQLiteEventStore, TimeEngine, canonical_hash,
)
from carlos_sim.store import InvalidEvent, RevisionConflict

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "scenarios" / "test_village"))
from bench_shared_market_scale import (  # noqa: E402
    BUYER_CASH, FOOD_PRICE, KEEPER, MARKET, WORLD, buyer_ids, seed_world,
)

PLAYER = "carlos"
NPC_COUNT = 5
OFFER = "last-shared-food"


def event_rows(store):
    return [json.loads(row[0]) for row in store.db.execute(
        "SELECT payload FROM events WHERE world_id=? ORDER BY seq", (WORLD,),
    )]


def run_order(database, first_buyer):
    with SQLiteEventStore(database) as store:
        seed_world(store, NPC_COUNT, food_stock=1)
        store.append(WORLD, "shared-player-balances", store.load(WORLD).revision, [
            DomainEvent("ResourceChanged", None, "finite test-only player opening balance", 0, {
                "owner_id": PLAYER, "resource": resource, "previous": None,
                "current": amount, "source": "initialization",
            }) for resource, amount in (("food", 0), ("coin_copper", BUYER_CASH))
        ], bootstrap=True)
        clock = TimeEngine(store)
        clock.open_session(WORLD)
        engine = LivingWorldEngine(store, clock, economic_enabled=True)
        player = PlayerGateway(
            store, clock, world_id=WORLD, player_id=PLAYER, engine=engine)
        NPCMarketService(store, clock).post(
            WORLD, KEEPER, MARKET, MARKET, OFFER, "food", 1,
            "coin_copper", FOOD_PRICE, expected_revision=store.load(WORLD).revision)
        before_quote = store.load(WORLD).to_dict()
        quote = player.offers()
        assert quote.details["offers"][0]["offer_id"] == OFFER
        assert quote.details["offers"][0]["available"] == 1
        assert store.load(WORLD).to_dict() == before_quote

        if first_buyer == "player":
            bought = player.buy(
                OFFER, 1, FOOD_PRICE, command_id="player-first",
                expected_revision=quote.revision)
            assert bought.status == "purchased"
            assert bought.details["total_paid"] == FOOD_PRICE

        player.wait(1, command_id="autonomous-market-pass",
                    expected_revision=store.load(WORLD).revision)
        state = store.load(WORLD)
        if first_buyer == "npc":
            before_rejection = state.to_dict()
            rows_before_rejection = event_rows(store)
            with pytest.raises(RevisionConflict):
                player.buy(OFFER, 1, FOOD_PRICE, command_id="stale-quote",
                           expected_revision=quote.revision)
            assert store.load(WORLD).to_dict() == before_rejection
            assert event_rows(store) == rows_before_rejection
            with pytest.raises(InvalidEvent, match="open quote"):
                player.buy(OFFER, 1, FOOD_PRICE, command_id="filled-quote",
                           expected_revision=state.revision)
            assert store.load(WORLD).to_dict() == before_rejection
            assert event_rows(store) == rows_before_rejection

        trades = list(state.market_trades.values())
        assert len(trades) == 1
        trade = trades[0]
        buyer = trade["buyer_id"]
        if first_buyer == "player":
            assert buyer == PLAYER
        else:
            assert buyer in buyer_ids(NPC_COUNT)
        assert (trade["offer_id"], trade["stock_owner_id"], trade["seller_id"]) == (
            OFFER, MARKET, KEEPER)
        assert (trade["resource"], trade["quantity"], trade["total_paid"]) == (
            "food", 1, FOOD_PRICE)
        assert state.market_offers[OFFER]["status"] == "filled"
        assert state.market_offers[OFFER]["remaining"] == 0
        assert state.resources[MARKET]["food"] == 0
        assert state.resources[MARKET]["coin_copper"] == FOOD_PRICE
        assert sum(wallet.get("food", 0) for wallet in state.resources.values()) == 1
        assert sum(wallet.get("coin_copper", 0) for wallet in state.resources.values()) == (
            NPC_COUNT * BUYER_CASH)
        for participant in (PLAYER, *buyer_ids(NPC_COUNT)):
            assert state.resources[participant]["food"] == int(participant == buyer)
            assert state.resources[participant]["coin_copper"] == (
                BUYER_CASH - FOOD_PRICE if participant == buyer else BUYER_CASH)
        assert player.offers().details["offers"] == ()
        saved = state.to_dict()
        rows = event_rows(store)
        assert len([row for row in rows if row["event_type"] == "MarketTradeExecuted"]) == 1
        assert store.verify(WORLD).to_dict() == saved
        store.snapshot(WORLD)
        assert store.load(WORLD).to_dict() == saved
        assert store.db.execute("PRAGMA integrity_check").fetchone()[0] == "ok"
        clock.close_session(WORLD)

    with SQLiteEventStore(database) as reopened:
        assert reopened.load(WORLD).to_dict() == saved
        assert reopened.verify(WORLD).to_dict() == saved
        assert event_rows(reopened) == rows
        assert reopened.db.execute("PRAGMA integrity_check").fetchone()[0] == "ok"
    return canonical_hash(saved), canonical_hash(rows)


@pytest.mark.parametrize("first_buyer", ["player", "npc"])
def test_player_and_autonomous_npcs_share_one_finite_food_unit(tmp_path, first_buyer):
    first = run_order(tmp_path / "first.sqlite", first_buyer)
    second = run_order(tmp_path / "second.sqlite", first_buyer)
    assert first == second
