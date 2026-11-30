# CAREER-FOOD-ACCESS-PILOT — 30 November 2026

Classification: CHAT_EXECUTABLE. Status: CLOSED_TECHNICALLY / EXACT_SHA_FULL_CI_PASS / NEGATIVE_PILOT_NOT_PROMOTED / EXTERNAL_REVIEW_DEFERRED_BY_OWNER.
Base: `01d16c16c93cea469f397568d96697febfe9d795`, analysis PR #208.
Contract: [completed food-access analysis](CAREER_FOOD_ACCESS_ANALYSIS_2026-11-30.md).

## Analyzed implementation scope

Add `food_shopping_pilot=False` only to trusted local create_session. Require a
strict boolean and career_bread_autonomy before creating any world. Pass it to
the existing LivingWorldEngine shopping_routes_enabled constructor argument;
do not mutate engine flags after creation. No CLI/browser exposure, defaults,
stocks, prices, wages, roads, roles, recipes, migration or schema changes.
Leave alternate-food-market search and remembered-stall retries disabled.

Affected code: scenarios/test_village/play_village_local.py only. Fast profile
regression: tests/test_food_shopping_pilot_profile.py. Explicit paired experiment:
scenarios/test_village/test_food_shopping_pilot.py, outside default testpaths.
Dedicated workflow: career-food-shopping-pilot.yml, Python 3.10/3.13 plus complete
cross-version report/state/ledger parity. No core source changes.

## Acceptance and risk boundaries

Both arms must have identical opening state/event hashes and differ only in the
shopping flag. Use the same 26-NPC/23-site/60-copper AE world, observe the seven
residents specified by the plan, and let every NPC remain autonomous. Only Carlos
waits, in bounded 900s chunks, up to 12h (checkpoints 0/3/6/9/12h). No target for
sales, meals or survival. The original AE h12 counts are an independent control.

Check coins and total food on each advance: starting food + actual food output
+ forage = food physically held in all resource bags + meals. Carried supply
is already in the courier bag and must not be counted twice. Inspect every
living-world trade for actual buyer/seller presence and food transfer; inspect
shopping/return proposals against the person's own known road identifiers.
Check trip endpoints/durations, no Carlos work/trade/relocation, full genesis
replay at checkpoints, snapshot, SQLite integrity/foreign keys and exact reopen.
Invalid/unrelated pilot flags must reject before world/event creation. Record
complete private reports as operator artifacts, never player output.

The option changes available navigation behavior, not a promise of food access:
old empty/expensive-stall rules, personal cash, seller presence, work/rest and
output/input constraints remain real possible blockers. A failed/successful
individual purchase is data, not permission for rescue or funding changes.

## Verification plan and observed setup correction

Fast setup/isolation tests passed 7/7 locally on Python 3.12.14. The first local
paired probe failed in the diagnostic's h0 reporting because an unsurveyed NPC
has no navigation record; report absent visited knowledge as empty instead of
inventing it. No runtime correction was needed. Corrected paired measurement
and focused regressions were initially pending. After the corrected local pair
and both matrix neighboring-regression stages passed, draft PR #209 was opened
against #208 to run the independent full 3.10/3.13 suite and needs/Arabic/real
Chromium gate concurrently with cross-version paired diagnostics. All use the
same immutable code/test SHA `2c5adedf2a58737146571ab0368f88d833e00a35`.
This scheduling adjustment reduces waiting without removing a check: do not
close the pilot until focused, parity, full and needs/browser gates all pass.
Full 24h retesting and water-cycle development remain separate future gates.
Independent review deferred by owner; P0/PLAY48 sustainability unapproved.

## Paired 12h result — confirmed across three versions

Python 3.12.14: paired test 1/1 passed in 546.38s, after the h0 report correction;
setup/isolation tests 7/7 passed in 3.63s. Exact-SHA matrix results are recorded below. Both worlds reopen with equal final state/ledger and preserve
60 copper and seven remaining food units. The control agrees with the existing
AE h12 reference. No meal/sales target was imposed.

| h12 metric | Original AE | Shopping-only |
|---|---:|---:|
| Completed jobs | 26 | 26 |
| Trades | 21 | 20 |
| Meals | 45 | 45 |
| Regional bakery food sales | 0 | 0 |
| Arrived trips | 306 | 1648 |
| Event revision | 2586 | 6937 |
| Hunger100 (not deaths) | 26 | 25 |
| Production copper wages | 26 | 26 |

Instrumentation checked 21/20 real local trades and 0/1345 known-road shopping
or return proposals. No outside buyer reached the regional bakery in either
arm. These results do not justify enabling the switch by default. More travel
is not better food access; one fewer hunger100 at this checkpoint with unchanged
meal total is not a general survival improvement or a 24h sustainability result.

## Recorded route conflict and next review

The committed local shopping ledger contains this repeated Safiya sequence:

| Time | Actual leg | Recorded cause |
|---:|---|---|
| 42780 | ridge_home → ridge_market | Searching known roads for unvisited ridge_workshop |
| 42840 | ridge_market → ridge_home | Returning after unavailable/unaffordable local food |
| 42900 | ridge_home → ridge_market | Searching known roads for unvisited ridge_workshop |
| 42960 | ridge_market → ridge_home | Returning after unavailable/unaffordable local food |

The same sequence continues to t43200. Safiya and Nader each initiate 181 legs
on this home/market pair in the inclusive 9–12h interval; Mazen initiates 121
home/tools legs. Counts include the final pending departure, not all arrivals.
These are real road-timed moves, not teleportation or generated wealth. They
show a shared planning/lifecycle conflict: an outbound search to a farther,
previously unvisited destination enters a known market as an intermediate tile;
the return selector has priority there and directs the actor home, so another
attempt starts again without finishing the intended search.

Relevant existing code: market_navigation.choose_known_market_walk selects a
complete known path but returns only its first leg; choose_known_market_return
uses completed market arrivals and routine destinations. LivingWorldEngine
calls return before search at every intermediate tick. Do not attribute all
extra travel to this single example without inspecting other actors; earlier
routine-related trips also exist in the control. This pilot documents the
problem and leaves every planner unchanged to preserve the one-variable test.

After the exact-SHA pilot gates, prioritize a bounded shared route-lifecycle
review/fix before any water/funding expansion. Define how a new outbound search
and a completed homeward errand are distinguished using real persisted facts;
inspect existing navigation events before deciding on state/schema requirements.
Regression cases must cover an empty/expensive intermediate stall on a multi-leg
outbound path, a genuine return after an unsuccessful visit, completed return
followed by a new search, physical durations and known-route/remote-information
boundaries. No automatic food, teleport, new roads, cash grants or simultaneous
alternate-market/memory switches. Do not promote the current experiment.

## Focused exact-SHA and cross-version verification

Code/test SHA `2c5adedf2a58737146571ab0368f88d833e00a35`, [draft PR #209](https://github.com/daboolgame123-creator/Carlos-RPG/pull/209)
based on analysis PR #208. [Focused run #46421506331](https://github.com/daboolgame123-creator/Carlos-RPG/actions/runs/46421506331)
passed on Python 3.10 and 3.13: 40 neighboring/profile/authority regressions each
(91.31s / 75.10s), then the paired experiment 1/1 each (495.87s / 389.67s).
The parity job passed. Artifacts `food-pilot-3.10` and `food-pilot-3.13` contain
complete checkpoint/person reports and final states. Both were downloaded and
compared with the local 3.12 report too: full JSON equality passed across all
three versions, including the same genesis and final state/ledger hashes.
The table above is therefore confirmed beyond the preliminary local run.

- Control state: `1408e65d2bd854ed9b90da37f4a4a2b6f9e700f5d5fb03142e72c5798905f143`.
- Control ledger: `62309e4d98672d9859f3c86c6630a94b403ef0c77f592cf46a8590b66ede56b8`.
- Shopping state: `22469d252b980fddf6b6f4cf4415f471771b1a9d4c0aa4d80d844e96e5e5a159`.
- Shopping ledger: `15e440db679481a1bcc0c6c5055258162dea1d82657bd10c2b941950dcefd255`.

Needs/Arabic play/real Chromium [#46422559726](https://github.com/daboolgame123-creator/Carlos-RPG/actions/runs/46422559726)
passed on Linux Python 3.10/3.13 and Windows 3.13. The repository path filters
select this existing browser/needs workflow for this change; the full suite
also contains legacy CLI regressions. Separate untouched UI workflows are not
claimed as rerun on this SHA. Full simulation [#46422559661](https://github.com/daboolgame123-creator/Carlos-RPG/actions/runs/46422559661)
passed on the same code/test SHA: **2071 passed + 1 skipped** on Python 3.10
(1389.83s pytest) and Python 3.13 (1131.67s). All required pilot gates passed.
The bounded experiment is technically closed; the option remains default-off
and is not promoted. Independent review remains deferred by owner. The retained
pilot documents a route-lifecycle defect for a separately analyzed repair;
no new resource or policy change was mixed into the completed comparison.


## Reproduction and next gate

From simulation/, with the project's Python environment and pytest installed:

```sh
PYTHONPATH=src:tests:scenarios/test_village CARLOS_PILOT_ARTIFACT_DIR=/tmp/carlos-food-pilot python -m pytest -q -s scenarios/test_village/test_food_shopping_pilot.py
```

The long experiment is explicit, outside ordinary testpaths; only seven fast
setup/authority cases were added to the default suite. Documentation successors
skip redundant CI and do not replace the tested code/test SHA above.

Next task: CAREER-SHOPPING-TRIP-LIFECYCLE, CHAT_EXECUTABLE / PLANNED. Analyze the
existing navigation events and target lifecycle first, then implement a bounded
shared repair with short multi-leg regressions before rerunning a world-scale
experiment. Preserve legitimate homeward journeys, new outbound searches,
local purchases and real interruptions. No field funding or water grants, no
clairvoyant routing, no automatic save migration. The broader food-access system,
P0 and PLAY48 economic sustainability remain unapproved; no merge occurred.
