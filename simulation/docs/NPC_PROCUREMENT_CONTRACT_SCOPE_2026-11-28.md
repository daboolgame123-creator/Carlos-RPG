# NPC-PROCUREMENT-CONTRACT-SCOPE — 28 November 2026

Status: CLOSED_TECHNICALLY / EXACT_SHA_FULL_CI_PASS / EXTERNAL_REVIEW_DEFERRED_BY_OWNER.
Classification: CHAT_EXECUTABLE via verified GitHub Actions (local clone unavailable).
Independent sibling branch from `19aa0711b2ec7706a651b00d3a15a3a78db304af` (documentation-only successor of tested
`5e5f645244796198235615f22f41e20d21b54aa8`). Does not depend on PR #188 code.

## Analysis and scope

The existing production reducer admits a named `player_worker_id` contract only
for that player. NPC procurement selectors independently search the recipe
registry by workplace and role. The grain, material, and compound selectors
did not exclude named player contracts. Thus an NPC with privately owned inputs
can be offered a deposit for a recipe it cannot execute, or a purchase/road
intent based on the wrong contract. This is a source-level finding, not an
executed reproduction.

Small independent change: filter named player contracts in the three worker
recipe selectors. The grain lookup also uses `get("input_resource")` so a
compound recipe in the same registry does not raise KeyError. All ordinary
matching NPC recipes remain eligible. Do not change the production reducer,
deposits, transaction authority, shop owner rights, wages, materials or rates.
Do not change selling of real site-owned output: a registered keeper can
legitimately sell output produced by a contracted player. No schema/rules,
story, UI, main or production-save change.

## Acceptance

Six disposable SQLite cases: three recipe kinds (grain, single material,
compound), each with only a player contract or a player contract plus a valid
NPC contract. The player's contract sorts first and asks for two units, while
the NPC contract asks for one. NPC owns two physical inputs and the site has
zero. With a player-only contract, the NPC gets no procurement classification
or deposit proposal. With both contracts, it gets exactly the valid NPC
one-unit deposit proposal. The compound cases also check the legacy grain
lookup safely declines compound recipes. Read-only selection must preserve
state and event rows, full replay and SQLite integrity. No trade or transfer is
committed by these tests. Actual end-to-end procurement, other role classifiers,
and payer solvency remain separate concerns.

## Verification

Source guard and six cases are implemented, not executed locally (GitHub DNS
lookup failed in the execution environment). Exact-SHA full simulation and
player-needs/browser CI must pass before closure. Keep this PR draft and separate
from PR #188 while that PR's CI runs; no merge or dependent work until acceptance.
Shared queue/roadmap reconciliation is deferred until both independent branches
have verified results, to avoid colliding edits. The report and PR record the
scope and current pending state.

## Final verification — 28 November 2026

On exact code/test SHA `ffa6e510147e27f839eddc023432069a35c8f8d0`, [simulation CI #46166348421](https://github.com/daboolgame123-creator/Carlos-RPG/actions/runs/46166348421) passed 1,972 tests + 1 skipped on Python 3.10 (844.79s) and 3.13 (498.32s), 90/90 steps per job. [NEEDS/browser #46166348467](https://github.com/daboolgame123-creator/Carlos-RPG/actions/runs/46166348467) passed 13/13 steps per job on Linux Python 3.10/3.13 and Windows 3.13. The six new cases are included in the regression count. No local execution is claimed. Closure covers these selector guards only, not end-to-end procurement or all role classifiers. PR #189 remains a draft, unmerged; independent review deferred by owner, production saves not approved. Next: combine verified code with PR #188 on a separate integration branch and run exact-head CI.
