# CAREER-UI-01AD — autonomous regional crop (30 November 2026)

Status: CLOSED_TECHNICALLY / GROUPED_FULL_REGRESSION_PASS / EXTERNAL_REVIEW_DEFERRED_BY_OWNER / NO_MAIN_MERGE.

## Foundation and analysis
01AC exact `0406af24bd6259f90a5103ce6a1e10b07646b7d7` [9 tests passed on both Python versions](https://github.com/daboolgame123-creator/Carlos-RPG/actions/runs/46385131628). Nader purchased plank t1740, fitting t4620, made one kit t6540, earned two real copper. No player subsidy. The second village field has one seed, one water, a sickle and workbench, no hoe or crop. Safiya exists but three installation/plant/harvest recipes name Carlos, and she has no procurement wallet. Field payroll is 1, while the signed sequence costs 3. Reuse the existing one-input material buyer, market, physical deposit, plant-growth and production mechanisms.

## Bounded design
CHAT_EXECUTABLE on focused-green AC, separate trusted opt-in --career-farm-autonomy. Reallocate two opening coins from the East field (2->0) into Safiya's wallet (0->2), and two from the river payroll (3->1) into the Ridge field (1->3). The river's original NPC coin is preserved, but the player fishing allowance and remaining East field opening wage are no longer prefunded in this profile. This is a transparent time-zero budget choice, not a runtime transfer, loan, magically added coin or recurring economy solution. Predecessor profiles remain unchanged. 26 NPCs, 23 sites, 60 copper and all physical stocks unchanged. Give Safiya a personal zero kit slot and an explicit later daily shift beginning at 7200 (two hours after the earlier manufacturing shift starts); no knowledge of future production, no forced purchase or reserved quote. Replace the three old player-only contracts in place with NPC-eligible terms, preserving the unique planting recipe required by FarmPlotConfigured. This field is no longer a named-player work opportunity in this new profile; other profiles keep those contracts. No reducer, schema, core policy or production default change.

## Acceptance and limits
Both-version focused CI using the actual wait-only full-life world for up to 14400s; no player work, trade or subsidy. Verify zero opening tool/crop, tool manufacturing first, local two-copper purchase, physical journey and deposit, real installation, planting, at least 600s biological growth, harvest three grain, three separate one-copper wages, water consumed and seed returned, 60 conserved copper, no duplicate crops, exact event ledger/replay/reopen. Keep 01AC predecessor and invalid-profile controls. Earlier tool chain acceptance is focused, not full grouped approval. Risk: later-shift routine or seller movements may prevent actual procurement, and changed river payroll may affect other economy behavior; inspect observed trace rather than forcing the result. No claim that a harvested grain becomes bread until an actual funded baker purchase and work is verified. Next after this focused gate: finance Fahad's own grain purchase and make bread, followed by grouped full regression. P0/PLAY48 not approved; no main merge.

## First CI and correction — 30 November 2026

[Run 46385598019](https://github.com/daboolgame123-creator/Carlos-RPG/actions/runs/46385598019) on `af085d154adf30114bf051c51b622e08a2b66b39`: 5 passed / 1 failed on each version (3.10 16.19s, 3.13 24.67s). The farm arm failed during bootstrap, before any harvest: named player contracts must have their full wage funded at signing. The two East field contracts had lost their funding, as had the separate player river fishing contract. Preserve the existing reducer and opening allocation. In this opt-in profile only, remove named-player eligibility from East field planting and harvesting (no NPC assigned there; retain unique plot recipe), and withdraw the separate named player fishing contract. Rami's existing funded recipe is retained. All prior profiles and balances unchanged. Add explicit assertions for fully funded named contracts at opening and predecessor preservation. No claim of farm success until corrected CI.

## Actual corrected focused result — 30 November 2026

Exact corrected head `999cf04185e5e0d34b54e7f91cf6c3ebb9bf90a1`, [run 46385831817](https://github.com/daboolgame123-creator/Carlos-RPG/actions/runs/46385831817): 6 passed on Python 3.13 (33.53s) and 3.10 (42.23s). Both versions: manufactured kit t6540; Safiya bought it for two copper at t7320, returned and deposited it t7440, installed hoe t7500, planted t7560, matured crop t8160, harvested three grain at t8220. Three one-copper wages, real seed/water, 60 conserved copper, no player work/trade. All assertions including predecessor/control and SQLite reopen passed. This is one finite crop, not recurring agriculture. Full grouped regression pending.

## Grouped acceptance — 30 November 2026

The pending grouped gate above was satisfied on integration SHA
`dba533fa08e6b2a3ce2a5164ac3f79ce1ddc516e`: [full run #46391431248](https://github.com/daboolgame123-creator/Carlos-RPG/actions/runs/46391431248),
2064 passed + 1 skipped per Python 3.10/3.13; Arabic CLI, browser and needs checks
also pass on Linux/Windows. This bounded scope is technically closed, external
review deferred by owner, not an economy-sustainability or production-save
approval. See [integration evidence](CAREER_UI_01AA_AE_INTEGRATION_2026-11-30.md).
