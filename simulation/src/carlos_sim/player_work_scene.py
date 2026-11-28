"""Player-only, read-only projection of existing signed production work.

The caller must already have validated the player's identity, presence and
world state. The projection is not a job offer or a promise of payment.
"""
from __future__ import annotations

from typing import Any


def local_work_details(state: Any, player_id: str, site_id: str) -> dict[str, Any]:
    """Allowlist the player's local terms and own running job only."""
    contracts = tuple(
        {
            "recipe_id": recipe_id,
            "role": recipe["role"],
            "duration_seconds": recipe["duration_seconds"],
            "wage_coin": recipe["wage_coin"],
        }
        for recipe_id, recipe in sorted(state.production_recipes.items())
        if recipe.get("player_worker_id") == player_id
        and recipe["site_id"] == site_id
    )
    detail: dict[str, Any] = {}
    if contracts:
        detail["work_contracts"] = contracts
    for job_id, job in sorted(state.production_jobs.items()):
        if (job["npc_id"] == player_id and job["site_id"] == site_id
                and job["status"] == "running"):
            detail["activity"] = {
                "kind": "working",
                "job_id": job_id,
                "recipe_id": job["recipe_id"],
                "remaining_seconds": job["due"] - state.time,
            }
            break
    return detail
