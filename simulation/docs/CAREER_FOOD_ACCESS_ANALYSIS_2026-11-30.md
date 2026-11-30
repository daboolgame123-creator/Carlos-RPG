# CAREER-FOOD-ACCESS-ANALYSIS — 30 November 2026

Classification: CHAT_EXECUTABLE. Status: ANALYSIS_COMPLETE / NO_RUNTIME_CHANGE.
Base: `7105e1cc5648c53864dfd2f26752a6aa1be056db`, draft PR #207. Verified runtime
`dba533fa08e6b2a3ce2a5164ac3f79ce1ddc516e`: full run #46391431248, 2064 passed +
1 skipped per Python 3.10/3.13; CLI/browser/needs green. Matched-day source
`701f1748167b81046361b263603a707728f1d5a2`, run #46396220753: 2/2 per version
with complete report/state/ledger parity. Both PR #207 and its base #206 remain
drafts. This analysis satisfies the existing WORK_QUEUE row; no game-rule,
funding, save-schema, interface or story changes.

## Question and evidence method

Why did 11 more jobs and eight more trades leave meals at 45? Inspect the two
real unsold loaves and seven representative residents, then enumerate the
independent prerequisites of a second crop/bread cycle. Reuse the existing
matched-day artifacts rather than rerun 24h. State hash was checked against the
artifact report, WorldState.from_dict accepted the final state, and the existing
shortest_known_route selector read only each resident's surveyed road graph.
A fresh disposable AE session was also opened to read actual engine flags;
no time was advanced. This is an analysis probe, not a regression test run.
The previous CI evidence validates its own source SHA, not these new documents.

Artifacts `matched-day-3.10` and `matched-day-3.13` in
[run #46396220753](https://github.com/daboolgame123-creator/Carlos-RPG/actions/runs/46396220753)
have equal full reports. Latest profile state hash:
`8f9b7546f52a8f7d07890a65870bf4e9b73c25752d775327b6ed2fca9eb31a0b`.
See [matched-day report](CAREER_UI_01AA_AE_MATCHED_DAY_2026-11-30.md).

## Demonstrated shared configuration gap

`play_village_local.create_session(... career_bread_autonomy=True)` sets
`professional_full_life_enabled=True`, but leaves `shopping_routes_enabled`,
`remember_unbought_stalls_enabled` and `seek_alternative_food_market_enabled`
**False**. The constructor defaults and live engine flags agree. Full-life
professions do not implicitly enable food-shopping travel. The shopping loop in
`LivingWorldEngine.advance` is gated by shopping_routes_enabled; ordinary local
purchases, work procurement, routines and the specialist peddler still operate.

This is a missing integration of an existing optional behavior in the village
profile, not proof of a broken market reducer. It is a shared hypothesis for a
bounded pilot, not permission to turn on every related option globally.

At t8850 the regional bakery actually posts two portions at two copper each.
Both remain offered and site-owned at h24. Its only recorded incoming trip is
Fahad's return at t8760, before the quote; no other NPC reaches this bakery in
the entire day. Therefore there is no historical remote buyer whose actual
on-site transaction was wrongly rejected at this stall. Existing selectors
require local physical presence and seller presence; they reject buying one's
own listing. Fahad has only one personal coin at the end and cannot buy his own
quote anyway. Site bread and employer money are not his personal possessions.

## Seven residents — h24 state, not hidden beliefs about food

A path below means personally surveyed roads can connect the current tile to
the bakery. It does not mean that the resident knows bread is sold there, nor
that the same path/cash existed at every earlier time.

| Resident | Personal copper | At/visited bakery | Known path at h24 | Hunger at h3 / h6 / h24 |
|---|---:|---|---|---|
| Safiya (ridge_farmer) | 3 | no | yes | 46 / 37 / 100 |
| Fahad (ridge_baker) | 1 | yes | already there | 46 / 37 / 100 |
| Nader (tool_keeper) | 2 | no | yes | 46 / 37 / 100 |
| Mazen (ridge_carpenter) | 1 | no | no | 46 / 37 / 100 |
| Louay (regional_peddler) | 0 | no | no | 46 / 37 / 100 |
| Rami (river_fisher) | 2 | no | no | 46 / 37 / 100 |
| Maryam (ridge_merchant) | 0 | no | no | 46 / 37 / 100 |

Safiya and Nader have respectively three and two personal coins and a known
road path at h24, yet never visit the bakery. Thus global absence of money or
roads cannot explain every unsold unit. Mazen/Fahad have one coin, Louay/Maryam
zero, and Rami lacks a known path from his actual current tile; these are
separate constraints. At h3 Safiya/Nader still each own two food and hunger46;
at h6 they own no food and hunger37. Food-shopping threshold is 70, so a pilot
must run beyond h6 rather than expecting a purchase immediately after baking.
No exact threshold-crossing time is inferred from the coarse checkpoints.

## Independent requirements for another physical cycle

| Stage | Actual end state | Required contract for repetition |
|---|---|---|
| Plant/harvest | Ridge field seed1, water0, installed hoe/sickle, copper2, grain2 | One physically delivered water; one-copper planting and one-copper harvest wages. Tools already installed; no repeated installation needed. The two grain remaining must also clear before the legacy harvest selector accepts another grain output. Shift and needs still apply. |
| Biological growth | Real plot, 600-second growth | Preserve planted/matured event timing and finite plot capacity. No instantaneous or extra harvest. |
| Grain procurement | Field grain2, Fahad personal copper1, grain bag0 | Real local grain sale at two copper, known-road travel, custody and deposit; employer cash cannot silently become his purchase money. |
| Bread work | Bakery grain0, food2, employer copper0 | Input grain1, oven, one funded copper wage, eligible worker and shift; legacy production also requires clearing existing output. Selling alone does not guarantee all other gates. |
| Food demand | Two actual offered loaves, no external buyer visit | Physical buyer discovery/arrival, sufficient unreserved personal cash, real seller presence and one committed transfer; no automatic site-food consumption. |

Huda's only configured supply circuit visits well/farm/original bakery/market;
it does not deliver water to ridge_field. The current profile has no configured
regional water-delivery circuit. Water is therefore a real missing input, but
adding water alone would not establish a recurring bread economy. At high
hunger, fatigue or outside the real shift, production may legitimately remain
blocked. No perpetual survival condition is a technical acceptance criterion.

## Exact source boundaries and regression coverage

| File | Existing contract / proposed role |
|---|---|
| scenarios/test_village/play_village_local.py | Trusted exclusive profiles and constructor flags; only candidate integration point for an explicit default-off shopping experiment. Preserve AE control and every earlier profile. |
| src/carlos_sim/living_world.py | Existing shopping pass, travel scheduling and capability checks; inspect, no rule change proposed. |
| src/carlos_sim/market_navigation.py | Own surveyed routes, real visited places, return/errand policy; never read distant stock/quotes to choose destination. |
| src/carlos_sim/economic_autonomy.py | Local buyer gates, needs/wallet/ownership, production input/output/wage constraints; preserve. |
| src/carlos_sim/production.py and agriculture.py | Physical reservations, wage and crop-time enforcement; preserve. |
| tests/test_career_ui01ae_bread_autonomy.py and test_career_ui01ad_farm_autonomy.py | Existing baseline crop/bread custody, payment, predecessor and invalid-flag controls. |
| scenarios/test_village/test_play42_market_shopping.py | Existing shopping-road and no-remote-knowledge behavior. |
| scenarios/test_village/test_play48_market_memory_selector.py | Existing separate optional memory behavior; do not enable it as a hidden second variable. |

## Next planned task: CAREER-FOOD-ACCESS-PILOT

Classification: CHAT_EXECUTABLE / PLANNED. Dependency: this completed analysis.
A separate, trusted, default-off experimental session based on AE varies **only
shopping_routes_enabled** first. Do not enable alternate-market search or stall
memory simultaneously, alter prices/coins/stocks/shifts, add roads, order NPCs
or grant food. Use current constructor validation, not runtime attribute
mutation. A session-only trusted switch must require AE and strict booleans;
operator experiment/test only, no browser UI or default-profile change.

Use paired disposable worlds up to 12h, enough to cover observed appetite onset;
inspect the same seven residents while other NPCs retain autonomy. Record local
visits, purchases, actual offers, wallets, meals, production and physical trips.
Controls must keep the original AE configuration and opening state. Assert 60
copper and finite food conservation, zero Carlos work/trade, no duplicated food,
no site/personal ownership shortcut, no unknown-road jump, exact repeat/replay,
snapshot/reopen and rejected invalid flags without created world state.

Acceptance is causal integrity and a faithful measurement, NOT sale of both
loaves or lower hunger for everyone. A negative shopping result remains useful;
inspect actual causes before changing another switch. Run focused pilot plus
nearby AE/AD/shopping/contract controls first; group full 3.10/3.13 regression and
browser/needs at the implementation batch gate, on its exact final source.
Do not run another full 24h comparison until the bounded pilot isolates a
meaningful difference or new question. Water procurement/second-cycle work
remains a separate planned design after this gate; no individual funding fixes.

## Review and closure

Analysis complete: verified source/config gap, seven-person evidence, separate
stock/cash/knowledge constraints, affected files, pilot contract and negative
cases are recorded. Self-review only; independent review remains deferred by
owner. No runtime code or tests changed, so no new full regression is claimed
or required for this documentation-only task. `git diff --check` passed.
P0, PLAY48 sustainability and main merge remain unapproved. Update ROADMAP,
WORK_QUEUE and handoff; preserve this analysis and the previous evidence.
