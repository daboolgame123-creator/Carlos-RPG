# CAREER AA–AE — matched 24h world comparison

Date: 30 November 2026. Classification: CHAT_EXECUTABLE.
Status: DIAGNOSTIC_PASS / CROSS_VERSION_REPORT_STATE_LEDGER_EQUAL / ECONOMIC_SUSTAINABILITY_UNPROVEN.

## Source and method

Integration source `dba533fa08e6b2a3ce2a5164ac3f79ce1ddc516e` passed the full
2064-test regression (+1 skipped) on Python 3.10/3.13, run #46391431248, and
all Arabic/browser/needs checks. [Draft PR #207](https://github.com/daboolgame123-creator/Carlos-RPG/pull/207)
targets PR #206's branch; no merge. [Integration analysis](CAREER_UI_01AA_AE_INTEGRATION_2026-11-30.md).

Diagnostic source `701f1748167b81046361b263603a707728f1d5a2`, branch
`lab/carlos-career-aa-ae-day-20261130`, adds only the explicit operator test
`scenarios/test_village/test_career_aa_ae_day_comparison.py` and dedicated workflow.
CI verifies production src, ordinary tests and existing scenarios are identical
to the grouped-green source. [Run #46396220753](https://github.com/daboolgame123-creator/Carlos-RPG/actions/runs/46396220753).
Both profiles have 26 NPCs, 23 locations and 60 copper, with player needs enabled.
Only Carlos waits, at home; no forced NPC actions, trade, production, money or
meals. Bounded 900s waits reach 0/3/6/12/18/24h. Audit money on every advance,
snapshot each step, replay genesis at checkpoints and reopen the same SQLite
file with equal final state and ledger. Integrity/foreign-key checks are included.

This compares two configurations, not a single isolated feature: AE adds NPC
contracts, roads, later shifts and reallocates opening budgets, withdrawing some
unfunded named-player contracts only in the new profile. The raw resource lots
remain finite. Yusuf's planks use his pre-existing workshop timber, while the
newly cut forest timber supplies charcoal; they are not the same wood twice.
No general throughput, permanent economy, survival or production-save claim.

Both versions passed **2/2**: Python 3.10 in 480.66s and 3.13 in 256.83s.
The parity job passed 4/4 steps and compared complete reports/final states and
hashes, not only aggregate counts. Both artifacts were downloaded through the
GitHub connector and compared locally as JSON too; equality passed. The direct
CLI artifact endpoint returned 403, which was resolved by the connector, without
rerunning the simulations. Each day job passed 10/10 steps.

## Final observations at 24h

| Metric | career_flax | career_bread_autonomy |
|---|---:|---:|
| Events | 3263 | 3966 |
| Completed jobs | 15 | 26 |
| Trades | 13 | 21 |
| Meals | 45 | 45 |
| Production cash wages | 10 | 26 |
| Arrived trips | 145 | 306 |
| Hunger 100 (not deaths) | 26 | 26 |
| Total copper | 60 | 60 |
| Food produced | 12 | 14 |
| Copper at sites | 48 | 37 |
| Copper personally held by NPCs | 12 | 23 |
| Latest completed job, seconds | 5600 | 8850 |
| Latest trade, seconds | 13500 | 12900 |

The new profile adds 11 jobs and eight trades and pays 16 more copper in
production wages, with unchanged aggregate currency. It produces two more food
portions, but both worlds record the same 45 meals. All 26 reach hunger 100 by
12h; no deaths are modeled or measured here. Neither profile completes a job
after the 3h checkpoint; no additional trade occurs after 6h. This is a real
bounded production chain, not sustained daily replenishment.

## Checkpoints

| Profile | Hour | Jobs | Trades | Meals | Production cash wages | Arrived trips | Hunger 100 |
|---|---:|---:|---:|---:|---:|---:|---:|
| career_flax | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| career_flax | 3 | 15 | 12 | 11 | 10 | 76 | 2 |
| career_flax | 6 | 15 | 13 | 44 | 10 | 139 | 7 |
| career_flax | 12 | 15 | 13 | 45 | 10 | 145 | 26 |
| career_flax | 18 | 15 | 13 | 45 | 10 | 145 | 26 |
| career_flax | 24 | 15 | 13 | 45 | 10 | 145 | 26 |
| career_bread_autonomy | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| career_bread_autonomy | 3 | 26 | 20 | 11 | 26 | 132 | 2 |
| career_bread_autonomy | 6 | 26 | 21 | 44 | 26 | 300 | 7 |
| career_bread_autonomy | 12 | 26 | 21 | 45 | 26 | 306 | 26 |
| career_bread_autonomy | 18 | 26 | 21 | 45 | 26 | 306 | 26 |
| career_bread_autonomy | 24 | 26 | 21 | 45 | 26 | 306 | 26 |

## Stock, ownership and cash evidence

In AE the original bakery still completes six jobs, ends with zero grain/food
and five copper; Huda's actual grain claim is settled at t5650 (baseline t250).
Reallocation delayed payment but did not prevent this settlement. The regional
bakery completes its one bread batch at t8850, with two food remaining, no grain
and no employer copper. Its genuine local offer posted at t8850 still has two
portions at two copper each. Fahad personally has one copper at h24. The output
was not silently consumed or granted to residents.

Safiya's field ends with two grain, one seed, zero water, installed hoe/sickle,
and two copper. Flax field also has zero water, one seed and one flax, and no
remaining employer copper. Mining reserve and standing timber in the latest
profile were consumed as the single configured lots; there is no replenishment
proof. More cash reached NPC wallets, but those balances are distinct from site
cash, and buying still requires actual local offers, presence and spendable funds.

These are multiple constraints. Empty water/input slots and zero employer cash
are verifiable state facts; the existence of hungry NPCs or an unsold food offer
alone is not evidence of a reducer defect. Aggregate food counts also do not
prove each NPC knows a reachable seller or can afford a purchase. No individual
rescue or price/cash edits were made.

## Evidence artifacts and determinism

Artifacts `matched-day-3.10` and `matched-day-3.13` hold each profile's full
checkpoint inventory/cash/people reports and final private state. They are
operator diagnostics, never part of the player projection. The parity job
compares complete reports including state and ledger hashes across versions.

- `career_flax` state `0641cb1e9cbb0334e7fc0678d34e53b1fc601c8bae3620468aa27a11f7e02d49`, ledger `b018a1897313ae74875c6c3ed0ed35f15192ce9a0e7df3acc128b5d5aed752d1`.

- `career_bread_autonomy` state `8f9b7546f52a8f7d07890a65870bf4e9b73c25752d775327b6ed2fca9eb31a0b`, ledger `83f9954d611ac5a87fa4c3d79be8736028b899b7f946d5556d5322040d80b6cd`.

## Next bounded scope

The next work is **analysis of food access and repeat-cycle prerequisites**,
beginning with the existing checkpoint evidence: trace actual local visits,
known routes/market knowledge, personal purchasing power and custody for the
unsold regional loaves; separately enumerate physical water/input/payroll
requirements for a second crop/bread cycle. Inspect 5–10 representative NPCs
and current selectors before proposing a rule. Produce affected files, contract,
negative cases and acceptance criteria first. Do not grant funds, make site
food personal, invent remote market knowledge, weaken starvation consequences,
or start per-NPC rescue fixes. Do not rerun the rejected hunger-speed or fish
regrowth experiments without a new measured question. P0/PLAY48 sustainability
remain unapproved; independent review deferred by owner; main/story unchanged.
