# NPC-PROCUREMENT-CONTRACT-SCOPE — 28 November 2026

Status: IMPLEMENTED / VERIFICATION_PENDING.
Classification: CHAT_PARTIAL_EXTERNAL_GATE (local GitHub clone unavailable; GitHub Actions required).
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
