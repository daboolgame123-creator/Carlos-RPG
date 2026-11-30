# CAREER-UI-01AE — autonomous regional bread (30 November 2026)

Status: CLOSED_TECHNICALLY / GROUPED_FULL_REGRESSION_PASS / EXTERNAL_REVIEW_DEFERRED_BY_OWNER / NO_MAIN_MERGE.

## Verified foundation
Corrected 01AD exact `999cf04185e5e0d34b54e7f91cf6c3ebb9bf90a1` [6 tests passed per Python version](https://github.com/daboolgame123-creator/Carlos-RPG/actions/runs/46385831817). Safiya purchased the locally manufactured tool t7320, installed t7500, planted t7560, growth matured t8160, harvested 3 grain t8220, earned 3 copper. No player intervention and 60 conserved.

## Bounded continuation
CHAT_EXECUTABLE. Add separate --career-bread-autonomy profile on focused-green AD. Fahad already has a genuine regional grain->bread contract, an oven and one employer copper; he lacks two copper to buy grain and a declared personal grain slot. Reallocate the original village bakery's two opening coins to Fahad's personal procurement wallet (0->2), withdraw only the donor bakery's named player contract at bootstrap, leave its ordinary NPC recipe, grain/ovens and signed Huda courier contract unchanged. Preserve household wallets, 60 total copper, all 26 NPCs, 23 sites and physical stock. The old bakery loses its initial operating copper; this could delay settling real grain receipts, so record its output and actual courier receipts, and do not claim this is a final or neutral opening economy allocation. Previous profiles retain every earlier contract and balance. No funds created, loans, runtime grants or core rule changes. Initialize Fahad's grain bag at zero and start his real daily shift at t8400, after the preceding crop shift in this test world; no runtime knowledge of future harvest, no forced transaction or reserved stock. The existing direct road and ordinary local professional grain procurement suffice.

## Acceptance and boundaries
Actual wait-only world up to 14400s, both Python versions. Require verified tool/crop causal chain, harvest before an observed two-copper local grain purchase, physical travel and return, owned grain deposited, one actual two-portion bread job and its one-copper wage, two remaining grain, all 60 copper conserved, no player action besides wait, SQLite integrity/replay/reopen. Record old bakery output and courier receipts as diagnostic data; no requirement that every earlier optional industry retain identical timing in this new budget profile. Invalid flag and predecessor controls. No new promise of a daily sustainable economy or repeat crop/bread supply; do not merge main or approve P0/PLAY48. After focused gate, stop adding one-off allocations: consolidate AA–AE, run grouped full regression and a matched 24h diagnostic of the latest profile, including both bakeries and site/personal currency circulation, before selecting the next larger development slice.

## First CI and shared procurement correction

[Run 46386290883](https://github.com/daboolgame123-creator/Carlos-RPG/actions/runs/46386290883) on `df37e50ffa272b5b53f206effa64b9828978a884`: 5 passed, 1 failed on each Python version. Actual tool and crop chain repeated through three grain at t8220; Fahad retained two coins, but made no trips or purchases by t14400. Old bakery completed six jobs, held five copper and settled its actual delivered grain receipt at t5650. This is not evidence of a blocked cash circuit. Inspection establishes the shared selector gap: in multi-profession mode the legacy grain buyer/route/deposit selectors are replaced by material selectors whose recipe filter uses MATERIAL_PRICE, which excludes grain. Existing separate grain-only procurement cannot be enabled concurrently. Add an explicit default-off validated full-life grain-material procurement option, only enabled by AE. It admits the existing grain input recipe into the same local purchasing, custody-aware deposits, known-road movement and observed-job waiting selectors. No remote information, extra coins, altered prices, reducer/schema or default profile changes. Preserve NPC-only eligibility and default-off behavior with focused contract-scope tests; run exact-head CI including the previous real farm tests. Do not start the grouped integration on the red candidate. The production of bread remains unverified pending the corrected run.

## Corrected focused result

Exact SHA `fa04a58e94cf76511126c2109282666440b00333`: [run #46386697863](https://github.com/daboolgame123-creator/Carlos-RPG/actions/runs/46386697863) passed 14 tests on each Python 3.10/3.13. This supersedes the pending bread result above. The actual crop-to-bread chain is verified; grouped regression and matched 24h comparison remain separate gates. No sustainability or production-save approval.

## Grouped acceptance — 30 November 2026

The pending grouped gate above was satisfied on integration SHA
`dba533fa08e6b2a3ce2a5164ac3f79ce1ddc516e`: [full run #46391431248](https://github.com/daboolgame123-creator/Carlos-RPG/actions/runs/46391431248),
2064 passed + 1 skipped per Python 3.10/3.13; Arabic CLI, browser and needs checks
also pass on Linux/Windows. This bounded scope is technically closed, external
review deferred by owner, not an economy-sustainability or production-save
approval. See [integration evidence](CAREER_UI_01AA_AE_INTEGRATION_2026-11-30.md).
