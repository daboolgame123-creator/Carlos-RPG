# CAREER 01AA–01AE integration and matched-day review

Date: 30 November 2026. Classification: CHAT_EXECUTABLE.
Status: GROUPED_FULL_REGRESSION_PENDING / EXTERNAL_REVIEW_DEFERRED_BY_OWNER.

## Reviewed foundation and scope

PR #206 is an open draft, head `ffb6d5b6d888bd11ae75eabb7290acaf8092e996`.
Its exact-head full run #46267922113 passed. The AA–AE series is already a linear
descendant, ending at `fa04a58e94cf76511126c2109282666440b00333`; focused run
#46386697863 passed 14 tests per Python 3.10/3.13. No cherry-picks or merges are
needed. Use a new integration branch and draft PR based on #206's head branch.
Existing local working directories contain unrelated changes and are preserved.

The series configures finite raw extraction, carpentry, toolmaking, farming and
bread in opt-in village profiles. Its only engine change is default-off grain
admission into existing material procurement selectors. No schema/reducer change.
Opening budgets were reallocated, not increased; earlier profile allocations and
player contracts must remain intact. The newest profile withdraws some unfunded
player contracts explicitly; it is not a neutral or final economy allocation.

## Acceptance and trust boundaries

Run full simulation regression on exact integration SHA, Python 3.10/3.13;
run existing Arabic/browser/needs workflows. Preserve default-off behavior,
NPC-only procurement eligibility, local knowledge, actual roads, custody,
production time, wages, old-save refusal, snapshot/genesis replay and SQLite
integrity. Focused checks do not substitute for the full gate. Do not close on
failure or begin dependent mechanics. No main/story changes or save migration.

After the grouped gate, compare `career_flax` and `career_bread_autonomy` on the
same source, each with 26 NPC, 23 sites and 60 copper. Only Carlos waits; no NPC
orders, forced meals, cash injections or NPC rescue. Measure checkpoints 0/3/6/
12/18/24h: production, trades, meals, wages, travel, hunger, field/bakery stocks,
and site/personal cash. Validate conservation, replay and reopen. Hunger and
production cessation are observations, not failed survival targets. Explain
opening-budget differences before interpreting causation. Record evidence and
select subsequent systemic work only after reviewing the diagnostic.

## Files and verification plan

Integration changes documentation only: this report, AE report, WORK_QUEUE,
ROADMAP and handoff. The matched-day harness will be an operator-only scenario
outside default pytest testpaths, with a dedicated exact-SHA CI workflow/artifact.
Reuse the existing 01X diagnostic pattern and real create_session profiles;
never alter production logic to improve measured results. No UI feature work.
