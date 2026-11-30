# CAREER 01AA–01AE integration and matched-day review

Date: 30 November 2026. Classification: CHAT_EXECUTABLE.
Status: GROUPED_FULL_REGRESSION_PASS / MATCHED_DAY_PASS / EXTERNAL_REVIEW_DEFERRED_BY_OWNER.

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

## Exact integration verification

Draft [PR #207](https://github.com/daboolgame123-creator/Carlos-RPG/pull/207), base
`integration/carlos-career-ui01v-x-20261129`, verified source
`dba533fa08e6b2a3ce2a5164ac3f79ce1ddc516e`. Full [run #46391431248](https://github.com/daboolgame123-creator/Carlos-RPG/actions/runs/46391431248)
passed **2064 tests + 1 skipped** on each Python 3.10 (1391.22s pytest) and 3.13
(1755.42s). CLI #46391431153, browser #46391431291 and needs #46391431296 all pass
on Linux Python 3.10/3.13 and Windows Python 3.13. This closes the grouped
regression gate; review is deferred, no main merge or P0 approval.

The matched-day diagnostic is isolated on `lab/carlos-career-aa-ae-day-20261130`, SHA
`701f1748167b81046361b263603a707728f1d5a2`. Its two added files are an operator
scenario and dedicated workflow; CI checks src/tests and all existing scenario
files against the grouped-green SHA. [Run #46396220753](https://github.com/daboolgame123-creator/Carlos-RPG/actions/runs/46396220753)
passed: 2/2 diagnostics on Python 3.10 (480.66s) and 3.13 (256.83s),
with complete report/state/ledger parity. It writes checkpoint/private stock reports and final states
as artifacts, verifies genesis replay and reopen, then compares both versions'
reports, state hashes and ledger hashes. The long diagnostic stays outside
default pytest testpaths. No runtime or economy changes are made by this lab.

## Review outcome and next step

The AA–AE bounded scopes are CLOSED_TECHNICALLY / EXTERNAL_REVIEW_DEFERRED_BY_OWNER.
The 24h diagnostic passed integrity/replay/reopen but did not prove economic
sustainability: latest profile 26 jobs/21 trades versus baseline 15/13, yet both
45 meals and 26 hunger100 by 12h. Copper remains 60. [Full matched-day evidence](CAREER_UI_01AA_AE_MATCHED_DAY_2026-11-30.md).
Select a bounded analysis of food access and second-cycle water/input/payroll
requirements before further implementation. No individual funding rescues,
hunger-speed or fish-regrowth tuning, main merge, migration or P0 approval.
