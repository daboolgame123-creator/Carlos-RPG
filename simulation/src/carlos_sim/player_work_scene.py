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


def work_wait_details(before: Any, after: Any, player_id: str) -> dict[str, Any]:
    """Describe newly completed work and newly recorded wages, never guesses.

    Called only after a successful explicit wait on verified projections.
    Compare receipt presence, not a wallet delta: payment may be delayed,
    and unrelated transfers may change a wallet during the same wait.
    """
    updates = []
    for job_id, job in sorted(after.production_jobs.items()):
        if job['npc_id'] != player_id:
            continue
        previous = before.production_jobs.get(job_id)
        # A player never starts work autonomously during wait.
        if previous is None or previous['npc_id'] != player_id:
            continue
        if previous['status'] == 'running' and job['status'] == 'completed':
            updates.append({'kind': 'completed', 'job_id': job_id,
                            'recipe_id': job['recipe_id'], 'at': job['finished_at'],
                            'wage_recorded': 'work_wage' in job})
        receipt = job.get('work_wage')
        if receipt is not None and 'work_wage' not in previous:
            updates.append({'kind': 'paid', 'job_id': job_id,
                            'recipe_id': job['recipe_id'], 'at': receipt['paid_at'],
                            'amount': receipt['amount']})
    updates.sort(key=lambda row: (row['at'], 0 if row['kind'] == 'completed' else 1, row['job_id']))
    details: dict[str, Any] = {}
    if updates:
        details['work_updates'] = tuple(updates)
    for job_id, job in sorted(after.production_jobs.items()):
        if job['npc_id'] == player_id and job['status'] == 'running':
            details['work_remaining_seconds'] = job['due'] - after.time
            break
    return details
