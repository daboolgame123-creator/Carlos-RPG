# CAREER-UI-01N–01U — regional integration checkpoint — 29 November 2026

**Status: FOCUSED_PASS / GROUPED_FULL_REGRESSION_PENDING / DRAFT / NO_MAIN_MERGE.**
Exact executable parent: `099caaff987dbf9308acef977dfe20b50cfba908`. Integration candidate adds documentation only relative to that parent. All source, scenario, test and workflow blobs remain identical. This is the next grouped gate under the rapid-development policy, not a new economy mechanic or acceptance of PLAY48.

## Evidence already observed on exact prior heads

| Slice | Exact source head | Verified evidence |
|---|---|---|
| 01F–M grouped predecessor | 2fc6c9b1363b6848542e3b2ceca33f3865947cac | [Full CI 46193073271](https://github.com/daboolgame123-creator/Carlos-RPG/actions/runs/46193073271): 2030 passed + 1 skipped on both Python versions; [needs/Chromium 46193073235](https://github.com/daboolgame123-creator/Carlos-RPG/actions/runs/46193073235) all 3 jobs passed |
| 01N river | a821d6d456e48265e0bd59c4691341ca92725dcf | [46193148940](https://github.com/daboolgame123-creator/Carlos-RPG/actions/runs/46193148940): 5 passed |
| 01O tools | 565b111e728b8906c1e7ca26972ece94f3f915a3 | [46193396533](https://github.com/daboolgame123-creator/Carlos-RPG/actions/runs/46193396533): 6 passed |
| 01P-A installation | 05033ed46f935227bbfa259d5c5b9c994cbf5242 | [46193709662](https://github.com/daboolgame123-creator/Carlos-RPG/actions/runs/46193709662): 30 passed each on Python 3.10/3.13 |
| 01P-B regional farm | 0f96faa79ad0c2d7743ee1cb0bfaca6c8132d012 | [46194080730](https://github.com/daboolgame123-creator/Carlos-RPG/actions/runs/46194080730): 9 passed |
| Varied Arabic names | e14b47a814338e5b3795515c05f99b6254558a55 | [46195936482](https://github.com/daboolgame123-creator/Carlos-RPG/actions/runs/46195936482): 10 passed |
| 01Q bakery | 0e61a5e7c2938121ce9a06f39fd803b7098aa170 | [46196178295](https://github.com/daboolgame123-creator/Carlos-RPG/actions/runs/46196178295): 24 passed |
| 01R-A independent trader | 12912853ce509f4e3ecfa1e77ea58a81286b8976 | [46197815112](https://github.com/daboolgame123-creator/Carlos-RPG/actions/runs/46197815112): 31 passed each on both versions; grouped job superseded |
| 01R-B reinvestment | b6b74ff2d38d340a524a15cb812227ebbb5840db | [46198009811](https://github.com/daboolgame123-creator/Carlos-RPG/actions/runs/46198009811): 31 passed, 2 legacy fixture failures each; grouped 24-test job green; stale version check corrected in 01S |
| 01S earned customer income | 169e18ae21b2b99bc0ee200569b034bc309a1aed | [46198354003](https://github.com/daboolgame123-creator/Carlos-RPG/actions/runs/46198354003): 34 passed each, including corrected legacy checks |
| 01T rope and net manufacture | 94a5d63d3ed9269d25455494b5c6916c00c680f5 | [46198525255](https://github.com/daboolgame123-creator/Carlos-RPG/actions/runs/46198525255): 52 passed each |
| 01U net installation and catch | 099caaff987dbf9308acef977dfe20b50cfba908 | [46198712878](https://github.com/daboolgame123-creator/Carlos-RPG/actions/runs/46198712878): 53 passed on Python 3.13 (51.19s) and 3.10 (63.74s) |

## Verified scope and limits

The largest opt-in `--career-cove` setup has 24 NPCs plus Carlos, 22 locations, two Arabic settlement labels, and exactly 56 declared opening copper. Locations are real route endpoints; settlement names are display groupings, not administrative governments. The economic chain uses existing production, market, physical travel, material deposit, wages, survival, consumption and replay mechanisms. A fully NPC-mediated chain from Bashir's rope to Salim's net to Yasin's installation and two food portions passed. The two Louay sales, Hala's meal and Bashir's earned-money meal also passed; no player subsidy. Separate player-mediated industrial, farm and bakery scenarios have their own evidence. Do not claim that the entire combined economy operates autonomously indefinitely, that the cove's fish were already sold by Louay, that the net wears out, that renewable flax/fish/water exists in this profile, or that any new production save is approved.

## Gate and next work

CHAT_EXECUTABLE: open a stacked draft PR against the verified 01M branch (PR #204, head 2fc6c9b1363b6848542e3b2ceca33f3865947cac). Existing pull-request simulation and Arabic browser/CLI/needs workflows test the exact new candidate head; require complete outputs on both Python versions and the existing Linux/Windows Chromium matrix. Check full regression and investigate any failure before accepting the group. The 01U fast matrix is already green on the byte-identical executable parent; it is evidence of the focused chain, not of a full regression. No changes to main, original story, persistence version (46/73), or release status. Independent review remains deferred by owner, P0_PRODUCTION_NOT_APPROVED and PLAY48_NO_GO remain separate.

After the grouped gate: next small slice 01V connects Yasin's actual cove catch to local buyers or a physically funded carrier, with a real sale refilling the fishery till. Then repeat rope production using new *sourced* flax, not runtime gifts, and validate a longer bounded day with aggregate inventory/earnings/food diagnostics. These are proposals, not implemented features. Prioritize playable world over perfect economic equilibrium; avoid creating cash just to force a success.

Development branch: `integration/carlos-career-ui01n-u-20261129`. Use GitHub actual head and Actions before claiming acceptance. No local Windows work needed for this checkpoint.
