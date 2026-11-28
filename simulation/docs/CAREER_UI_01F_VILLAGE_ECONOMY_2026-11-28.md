# CAREER-UI-01F — optional integrated playable economy candidate

Status: IMPLEMENTED / INTEGRATION_CI_PENDING. Base 01E f2b089b17fec1523d5c3f18b2ae6b4bf16eae9bd, PR #202. Regression run 46183259968 passed 2018 + 1 skipped on both Python 3.10 and 3.13. All three jobs of browser run 46183259965 passed. Follow #199. No main merge.

The original 01F prep ZIP is listed in the project Library but its raw bytes were unavailable. The new genesis is a reconstruction using the recorded handoff values and the proven 01C and 01E implementations; the old prep-only 16/16 result does not transfer to this candidate.

## Trial setup

Separate opt-in browser flag: from simulation/ with PYTHONPATH=src, run python scenarios/test_village/play_village_browser.py --career-economy. Cannot combine with --career-demo. Both original default and 01C remain unchanged. This is a disposable local trial, not production persistence.

Opening copper: Carlos 4, bakery 2, Adel/Omar/Layla 2 each (total 12), zero in market, farm and Huda. Four opening grain split 3 bakery/1 farm. Two shared ovens. Player converts one grain into two food, wage 2, duration 90 seconds. Existing independent Basim recipe remains 1 grain -> 1 food. Existing market pricing is untouched; the intended purchase price is 2 per loaf. Farm signed grain price 1, Huda circuit 1800 seconds as in 01D/E trial. Additional explicit test choices: the three buyers begin hungry (80) with zero food; no opening market stock to isolate demand from opening market loaves; other NPCs retain ordinary initial provisions. These are bounded genesis choices, not runtime grants or final economic balance.

## Acceptance

Use the actual create_session with survival, routines, agriculture, supply and player needs enabled. Move from home via market to bakery, first paid job, autonomous purchases/consumption and physical courier deliveries, one genuine farm claim paid, sufficient local funding/material and second paid job within a bounded 10800 simulated seconds. Verify conserved 12 copper, two genuine wage receipts, no early wage, SQLite integrity, replay/reopen. Basim and the other six NPCs remain autonomous; no forced sales or direct NPC commands. Shared loaves are fungible, so individual player loaf provenance is not claimed. Failure traces must inform the next bounded change; do not weaken acceptance to hide a failed cycle.

No local Git connection (DNS failure). Current code/actual engine tests must be verified by exact-head CI. No sustainability over days, production save, independent review, PLAY-48 reopening or main merge is implied.
