# CAREER-UI-01AB — autonomous carpentry and cross-settlement crates (29 November 2026)

Status: CLOSED_TECHNICALLY / GROUPED_FULL_REGRESSION_PASS / EXTERNAL_REVIEW_DEFERRED_BY_OWNER / NO_MAIN_MERGE.

## Evidence and design
01AA exact `c6175ab7fcf59e49567ed2028580a745722a6d28` [7 passed per Python version](https://github.com/daboolgame123-creator/Carlos-RPG/actions/runs/46270689555). All four raw-material workers completed their jobs without Carlos; timber and ore at t120, wood purchase t240, ore purchase t480, charcoal t600, charcoal purchase t1560, fitting t2250. Seven copper real payroll, 60 conserved. Preserve AA runtime and add explicit assertions for observed material transfers, deposits, compound input consumption, output and wage; verify on new exact head. Do not claim entire world industry autonomous.

01Y corrected exact `1fad70a06a31a05b00267f8ed59e4a5f90dc43da` [both-version 2 passed each](https://github.com/daboolgame123-creator/Carlos-RPG/actions/runs/46270326372). Each timing arm produced four catches (eight food), two cove sales, two food-wage portions, four fisher meals, 16 global jobs, 14 global trades, 46 global meals and 25 hunger100 at h24. Paced arm converted three finite reserved prey, 3168 events vs 3162 upfront; identical reported substantive final outcomes. No timing advantage measured; retain lab, don't integrate optional ecology changes now. 01Z [single Python 3.13 diagnostic](https://github.com/daboolgame123-creator/Carlos-RPG/actions/runs/46270373581) only: h24 hunger100 25->8, 13 jobs unchanged, not an economy remedy.

CHAT_EXECUTABLE. AA remains focused-green candidate; extend with a separate trusted mutually exclusive --career-carpentry-autonomy. Existing Yusuf already has role, workplace, shift, saw, one opening wood unit and two employer coins, but carpentry recipe only names Carlos. Copy its exact terms into an NPC-eligible recipe. Preserve all earlier profiles, 26 NPCs, 23 locations, 60 copper and all opening inventories. This plank batch uses the carpentry's actual pre-existing timber, NOT the one newly cut by the forest keeper (already bought for charcoal); do not double-count the wood. Mazen already has two copper, local crate job, personal material slot and a known road. Test actual 7200s of wait-only play: require Yusuf produces two planks, paid two copper; Mazen buys one for two copper, travels, deposits it, produces a crate, receives one copper. Verify trace, physical ownership, no player work/purchase, replay and SQLite reopen, legacy control, invalid flags. No new rules or resources. Competing player contracts remain possible only while stock/wages are available. No required downstream autonomous toolmaker: Nader lacks a procurement wallet and a named NPC recipe; analyze financing separately rather than mint coins. Focused both-version CI, then grouped regression. No main merge or P0/PLAY48 approval.

## Actual focused result

Exact head `2e563cf4b6356d9e850f7df9a03bc9d2bccfdd9b`: [run 46271097822](https://github.com/daboolgame123-creator/Carlos-RPG/actions/runs/46271097822), 12 passed each (3.10 441.05s, 3.13 300.12s). Yusuf's two planks t120, Mazen's two-copper purchase t960, physical crate completion and one-copper wage t1980; both versions agree. AA strengthened causal assertions and older player-driven tool/flax tests pass. Full grouped regression still pending.

## Grouped acceptance — 30 November 2026

The pending grouped gate above was satisfied on integration SHA
`dba533fa08e6b2a3ce2a5164ac3f79ce1ddc516e`: [full run #46391431248](https://github.com/daboolgame123-creator/Carlos-RPG/actions/runs/46391431248),
2064 passed + 1 skipped per Python 3.10/3.13; Arabic CLI, browser and needs checks
also pass on Linux/Windows. This bounded scope is technically closed, external
review deferred by owner, not an economy-sustainability or production-save
approval. See [integration evidence](CAREER_UI_01AA_AE_INTEGRATION_2026-11-30.md).
