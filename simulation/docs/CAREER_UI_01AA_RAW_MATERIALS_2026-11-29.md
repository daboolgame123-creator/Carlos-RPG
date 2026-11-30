# CAREER-UI-01AA — autonomous timber and ore extraction (29 November 2026)

Status: CLOSED_TECHNICALLY / GROUPED_FULL_REGRESSION_PASS / EXTERNAL_REVIEW_DEFERRED_BY_OWNER / NO_MAIN_MERGE.

## Verified foundation and diagnosis
PR #206 exact head `ffb6d5b6d888bd11ae75eabb7290acaf8092e996`: [full CI](https://github.com/daboolgame123-creator/Carlos-RPG/actions/runs/46267922113) 2047 passed + 1 skipped each on Python 3.10/3.13; [browser](https://github.com/daboolgame123-creator/Carlos-RPG/actions/runs/46267922122), [player needs / Arabic play](https://github.com/daboolgame123-creator/Carlos-RPG/actions/runs/46267922137), [day diagnostic](https://github.com/daboolgame123-creator/Carlos-RPG/actions/runs/46267908467) all green. No independent review or main merge. 01Z Python 3.13 [calibration](https://github.com/daboolgame123-creator/Carlos-RPG/actions/runs/46270373581) passed; slower background hunger alone changed h24 hunger100 from 25 to 8, meals 43 to 27, trades 13 to 12, jobs unchanged at 13, copper 58. Not an economy fix. 01Y corrected lab is independent and pending.

Concrete configuration gap in 01W: existing forest keeper and mine keeper are workers with known schedules, tools, one raw lot and two copper of payroll each, but their only extraction recipes name Carlos. The autonomous production selector explicitly skips named player jobs. With Carlos idle they cannot start their local extraction. This is a profile design gap, not a reducer error.

## Implementation and plan
CHAT_EXECUTABLE independent on the full-green 01V-X branch. New trusted mutually exclusive --career-raw-materials profile extends 01W without changing it; add two NPC-eligible recipes using exact existing player recipes' roles, finite stocks, tools, durations and two-copper wages. Preserve 26 NPCs, 23 sites, 60 copper, no new resources, no new schema/engine rules. The player contract remains but the single resource and payroll are shared, so an NPC may consume the opportunity first. Prior profile remains the control. In a real full-life 3600s test, Carlos only waits at home. Require one actual extraction and wage each, conservation, no player subsidy, finite reservation and replay/reopen. Log downstream charcoal and smith activity without forcing it to succeed. Separate legacy control ensures 01W still leaves these extraction opportunities to Carlos. Reject invalid and overlapping setup flags. Focused matrix includes predecessor wood/charcoal/smith/flax tests. Full grouped regression before technical closure. No claims of repeat replenishment, general autonomy of all industries or economic sustainability. If successful, inspect actual downstream trade before selecting the next supply step.

## Focused result — both versions

Exact source `c6175ab7fcf59e49567ed2028580a745722a6d28`, [run 46270689555](https://github.com/daboolgame123-creator/Carlos-RPG/actions/runs/46270689555): 7 passed each, Python 3.13 43.95s and Python 3.10 54.77s. On both versions timber and ore completed at t120, wood sale to charcoal worker t240, ore sale to smith t480, charcoal completed t600, charcoal sale to smith t1560, compound iron fitting completed t2250. Four real wages total seven copper (2+2+1+2), all three material purchases one copper each, 60 conserved world copper, player at home without work/trade. This proves a bounded extraction-to-fitting chain, not all industries, repeat production or economy sustainability. At 01AB the new tests will explicitly assert the observed downstream custody chain. Grouped full regression pending.

## Grouped acceptance — 30 November 2026

The pending grouped gate above was satisfied on integration SHA
`dba533fa08e6b2a3ce2a5164ac3f79ce1ddc516e`: [full run #46391431248](https://github.com/daboolgame123-creator/Carlos-RPG/actions/runs/46391431248),
2064 passed + 1 skipped per Python 3.10/3.13; Arabic CLI, browser and needs checks
also pass on Linux/Windows. This bounded scope is technically closed, external
review deferred by owner, not an economy-sustainability or production-save
approval. See [integration evidence](CAREER_UI_01AA_AE_INTEGRATION_2026-11-30.md).
