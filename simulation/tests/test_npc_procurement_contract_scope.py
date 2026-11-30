"""NPC procurement only uses contracts which authorize NPC production."""
from __future__ import annotations

import pytest

from carlos_sim import DomainEvent, SQLiteEventStore
from carlos_sim.compound_professional_trade import (
    choose_compound_deposit, has_compound_recipe,
)
from carlos_sim.multi_professional_trade import (
    choose_workshop_material_deposit, has_material_workshop_recipe,
)
from carlos_sim.professional_trade import (
    choose_workshop_input_deposit, has_workshop_recipe,
)

WORLD = "npc-procurement-contract-scope"
PLAYER = "carlos"
NPC = "artisan"
WORK = "workshop"
HOME = "home"

CASES = {
    "grain": (
        "baker", ("grain",), "food", "oven",
        has_workshop_recipe, choose_workshop_input_deposit,
    ),
    "material": (
        "carpenter", ("wood",), "plank", "saw",
        has_material_workshop_recipe, choose_workshop_material_deposit,
    ),
    "compound": (
        "blacksmith", ("iron_ore", "charcoal"), "iron_fitting", "forge",
        has_compound_recipe, choose_compound_deposit,
    ),
}


def _event(kind, data):
    return DomainEvent(kind, None, "finite procurement contract fixture", 0, data)


def _seed(store, kind, include_npc_contract):
    role, materials, output, tool, _, _ = CASES[kind]
    store.create_world(WORLD)
    events = [
        _event("LocationCreated", {"id": HOME, "name": "Home"}),
        _event("LocationCreated", {"id": WORK, "name": "Workshop"}),
        _event("EntityCreated", {
            "id": PLAYER, "name": "Carlos", "controller": "player",
            "location_id": WORK,
        }),
        _event("EntityCreated", {
            "id": NPC, "name": "Artisan", "controller": "npc",
            "location_id": WORK,
        }),
        _event("NPCConfigured", {
            "npc_id": NPC, "role": role,
            "needs": {"hunger": 10, "fatigue": 0, "safety": 0},
            "goals": {"earn": 40, "explore": 10, "survive": 30},
        }),
        _event("NPCRoutineConfigured", {
            "npc_id": NPC, "home_id": HOME, "workplace_id": WORK,
            "work_start": 0, "work_end": 20000,
        }),
    ]
    for owner, wallet in (
        (WORK, {**dict.fromkeys(materials, 0), output: 0, tool: 1,
                "coin_copper": 2}),
        (NPC, {**dict.fromkeys(materials, 2), "coin_copper": 2}),
        (PLAYER, {"coin_copper": 0}),
    ):
        for resource, amount in wallet.items():
            events.append(_event("ResourceChanged", {
                "owner_id": owner, "resource": resource,
                "previous": None, "current": amount,
                "source": "initialization",
            }))

    def recipe(ident, amount, **extra):
        inputs = ({"inputs": [{"resource": item, "amount": amount}
                              for item in materials]}
                  if kind == "compound" else
                  {"input_resource": materials[0], "input_amount": amount})
        return _event("ProductionRecipeConfigured", {
            "id": ident, "site_id": WORK, "role": role,
            "output_resource": output, "output_amount": 1,
            "tool_resource": tool, "duration_seconds": 90,
            "wage_coin": 2, **inputs, **extra,
        })

    # The player's contract sorts first and requires two units. The NPC's
    # real contract asks for one. A positive case detects wrong selection,
    # rather than merely detecting the presence of some recipe.
    events.append(recipe("a-player-contract", 2, player_worker_id=PLAYER))
    if include_npc_contract:
        events.append(recipe("z-npc-contract", 1))
    store.append(WORLD, "procurement-fixture", 0, events, bootstrap=True)


def _rows(store):
    return tuple(store.db.execute(
        "SELECT seq, command_id, payload, hash FROM events "
        "WHERE world_id=? ORDER BY seq", (WORLD,),
    ))


@pytest.mark.parametrize("kind", tuple(CASES))
@pytest.mark.parametrize("include_npc_contract", [False, True],
                         ids=["player-only", "mixed-contracts"])
def test_npc_procurement_ignores_private_player_contract(
        tmp_path, kind, include_npc_contract):
    _, materials, _, _, has_recipe, deposit = CASES[kind]
    with SQLiteEventStore(tmp_path / "contracts.sqlite") as store:
        _seed(store, kind, include_npc_contract)
        before = store.verify(WORLD)
        rows = _rows(store)
        assert before.resources[NPC][materials[0]] == 2
        assert before.resources[WORK][materials[0]] == 0
        assert has_recipe(before, NPC) is include_npc_contract
        proposal = deposit(before, NPC)
        if include_npc_contract:
            assert proposal is not None
            assert (proposal.site_id, proposal.resource, proposal.quantity) == (
                WORK, materials[0], 1)
        else:
            assert proposal is None
        # Reading a compound recipe through the legacy grain planner must
        # be harmless even when both kinds share a world's recipe registry.
        if kind == "compound":
            assert not has_workshop_recipe(before, NPC)
            assert choose_workshop_input_deposit(before, NPC) is None
        assert store.load(WORLD).to_dict() == before.to_dict()
        assert store.verify(WORLD).to_dict() == before.to_dict()
        assert _rows(store) == rows
        assert store.db.execute("PRAGMA integrity_check").fetchone() == ("ok",)


@pytest.mark.parametrize("include_npc_contract", [False, True])
def test_opt_in_grain_material_procurement_respects_contracts(tmp_path, include_npc_contract):
    with SQLiteEventStore(tmp_path / "grain-material.sqlite") as store:
        _seed(store, "grain", include_npc_contract)
        before = store.verify(WORLD)
        rows = _rows(store)
        assert not has_material_workshop_recipe(before, NPC)
        assert choose_workshop_material_deposit(before, NPC) is None
        assert has_material_workshop_recipe(
            before, NPC, include_grain=True) is include_npc_contract
        deposit = choose_workshop_material_deposit(before, NPC, include_grain=True)
        if include_npc_contract:
            assert (deposit.site_id, deposit.resource, deposit.quantity) == (WORK, "grain", 1)
        else:
            assert deposit is None
        assert store.verify(WORLD).to_dict() == before.to_dict()
        assert _rows(store) == rows
