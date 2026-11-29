# CAREER-UI-01X — one simulated day, 29 November 2026

Status: DIAGNOSTIC_IMPLEMENTED / CI_PENDING / NO_MAIN_MERGE.

## Scope and dependency
Independent read-only diagnostic of the disposable 01V cove-market profile, exact verified base `d51fa0d6e41fbe9a886d6c36b7f0b6a7a673c698`, [56 tests passed on both versions](https://github.com/daboolgame123-creator/Carlos-RPG/actions/runs/46258591681). No dependence on the unaccepted 01W flax fixture: first W run 57 passed/1 failed, corrected test head 152c3e9d71453f2ccf66038e38b87f1edee8ff74 pending. Do not merge or infer W acceptance. No new mechanics, no edits to runtime, schema or old tests. P0 and PLAY48 remain unapproved.

## Analysis and plan
Measure the genuine full-life 25-NPC/22-location/58-copper world at 0, 3, 6, 12, 18 and 24 simulated hours. Carlos stays home and only waits, in bounded 900-second chunks, no player orders or purchases. Use actual event-derived jobs, wages, travel, trade, meals, site stock, and NPC hunger; include both personal and site funds. Audit cash conservation each advance, exact checkpoint time, absence of player trades/production, finite cove catch, monotonic cumulative receipt counts, replay from genesis, snapshot and SQLite reopen/integrity. No requirement that everyone eats, works or survives; report adverse socioeconomic outcomes as observations, not automatic defects. This tests the autonomous baseline before optional flax activity, not an identical W comparison. Run in an isolated dedicated Python 3.10/3.13 workflow, outside the ordinary pytest testpaths to avoid repeatedly adding a long diagnostic to every regression. Time budget 20 minutes per CI job; timeout/failure remains unverified, not success. If actual integrity fails, investigate before extending this baseline.
