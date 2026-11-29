# CAREER-UI-01X — one simulated day, 29 November 2026

Status: DIAGNOSTIC_PASS / ECONOMIC_SUSTAINABILITY_UNPROVEN / NO_MAIN_MERGE.

## Scope and dependency
Independent read-only diagnostic of the disposable 01V cove-market profile, exact verified base `d51fa0d6e41fbe9a886d6c36b7f0b6a7a673c698`, [56 tests passed on both versions](https://github.com/daboolgame123-creator/Carlos-RPG/actions/runs/46258591681). No dependence on the unaccepted 01W flax fixture: first W run 57 passed/1 failed, corrected test head 152c3e9d71453f2ccf66038e38b87f1edee8ff74 pending. Do not merge or infer W acceptance. No new mechanics, no edits to runtime, schema or old tests. P0 and PLAY48 remain unapproved.

## Analysis and plan
Measure the genuine full-life 25-NPC/22-location/58-copper world at 0, 3, 6, 12, 18 and 24 simulated hours. Carlos stays home and only waits, in bounded 900-second chunks, no player orders or purchases. Use actual event-derived jobs, wages, travel, trade, meals, site stock, and NPC hunger; include both personal and site funds. Audit cash conservation each advance, exact checkpoint time, absence of player trades/production, finite cove catch, monotonic cumulative receipt counts, replay from genesis, snapshot and SQLite reopen/integrity. No requirement that everyone eats, works or survives; report adverse socioeconomic outcomes as observations, not automatic defects. This tests the autonomous baseline before optional flax activity, not an identical W comparison. Run in an isolated dedicated Python 3.10/3.13 workflow, outside the ordinary pytest testpaths to avoid repeatedly adding a long diagnostic to every regression. Time budget 20 minutes per CI job; timeout/failure remains unverified, not success. If actual integrity fails, investigate before extending this baseline.

## Actual diagnostic result — both Python versions

Exact isolated source `d5f70acd8ae45eed2970345ca203f26a25942524`, [run 46262316364](https://github.com/daboolgame123-creator/Carlos-RPG/actions/runs/46262316364): Python 3.13 1 passed (117.03s); Python 3.10 1 passed (160.33s). The six reported checkpoint rows and the final event count agree on both versions. This is equality of observed diagnostics, not a claim that the databases or full cross-version event hashes were compared.

| Hour | Hunger 100 | Meals | Trades | Completed jobs | Copper wages | Arrived trips | Copper |
|---:|---:|---:|---:|---:|---:|---:|---:|
|0|0|0|0|0|0|0|58|
|3|2|11|12|13|8|76|58|
|6|7|42|13|13|8|138|58|
|12|25|43|13|13|8|144|58|
|18|25|43|13|13|8|144|58|
|24|25|43|13|13|8|144|58|

96 waits, final revision 3164, 3164 events, 11 food sales, one net-kit sale and one rope sale. Four NPCs received actual production cash wages (8 total). No player purchases, work or relocation. Initial NPC-held food 34, final 0; five site-owned food units remain (market 3, ridge market 1, cove 1). Final cove fish stock zero, one catch, one food sale, two copper in cove till. At 12h and 24h all 25 NPCs have hunger 100. This is NOT a mortality measurement. No completed work after the 3h checkpoint; no new sales after 6h. Exact checkpoint/replay, snapshot, SQLite integrity and reopen assertions passed. No economy sustainability approval.

## Interpretation and next step
The autonomous baseline has finite stocks, finite payrolls and optional player-only industries; this is not a full recurring village economy. The five remaining site-owned food units are not necessarily reachable or offered to each NPC, and the observed hunger alone does not prove a reducer defect. Do not patch individuals or grant resources/cash to force survival. Prioritize one bounded, causally funded repeat-production slice (e.g. existing finite agriculture or finite biological regrowth mechanisms) and then retest the full day with matching baseline/control. Inspect actual resource/recipe/routine gates first. Keep previous profiles unchanged. Avoid treating the 25-NPC baseline as a measurement of the 26-NPC flax profile.
