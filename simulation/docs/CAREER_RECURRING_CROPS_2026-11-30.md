# Recurring crops batch — review before implementation, 30 November 2026

Base PR210 open/draft at e71a772 (code2b63b7c, full2082+1 per3.10/3.13,
run46436762354 success verified directly). Separate branch
feature/carlos-recurring-crops-20261130. CHAT_EXECUTABLE / CLOSED_TECHNICALLY / EXACT_SHA_FULL_CI_PASS / EXTERNAL_REVIEW_DEFERRED_BY_OWNER.
Owner decision this session permits inexhaustible well water explicitly;
all other material, money, wages, travel and knowledge remain causal/finite.
This updates the existing second-cycle analysis task, not a parallel roadmap.

## Analyzed batch and acceptance

1. WATER: agriculture.py plot gets optional water_access account, installed by
trusted time-zero FarmWaterAccessConfigured. One real farmer/field and public
well permission; phase idle/collect/deliver, retry time and drawn/delivered
counters persist. Unlimited access requires a real initialized well asset and
cannot disguise an existing finite hydrology source. Finite access remains
supported. Runtime request, collection, delivery and empty-source abandonment
are agriculture-authorized active-session events. All transfers require actual
presence/free actor, exact payload, own assigned field and initialized balances;
no collection at a distance, before requesting, or twice. One carried unit per
trip. Movement follows only surveyed roads; unknown routes require actual local
surveys/exploration. Needs/injury/shift pause the trip without erasing it. Failed
finite wells allow a bounded later visit, not instant retries or hidden refill.

2. REPEAT: existing production reducer already supports nonzero output stock;
economic selectors impose output==0. Add default-off recurring_crops_enabled to
LivingWorldEngine, allowing only real planted grain harvest and grain-to-food
baking to buffer finite output. Material procurement may bring more grain to
that baker despite unsold bread, using personal money/real local offers as
before. No changes to wage, price, employer/personal ownership or workshop
inputs. Other professions and default mode keep their existing policy.

3. INTEGRATE: an isolated playable Ain Safa world with8 varied NPCs uses the
existing production, local markets, routines, navigation, needs, consumption,
PlayerGateway and SQLite. Opening cash/assets are explicit finite genesis of
this separate world, not a grant or rebudget of the60-coin26-NPC model. Show
multiple actual plant/grow/harvest/bake jobs and physical water/grain travel,
food sales/meals and paid wages, with Carlos choosing only his own actions.
Also wire a strict default-off internal opt-in above the existing AE profile
without changing its opening60 cash or pretending this alone solves its baker's
personal purchasing capital. Keep this remaining funding constraint visible.

Persistent optional farm account changes the save contract: Schema47/Rules75.
Authentic46/74 files must fail closed unchanged and reopen with their actual
old writer; no migration/upcast/header edits. Existing finite hydrology and
legacy supply contracts remain unchanged. Story/main untouched, no merges.

## Files and verification

src/carlos_sim/farm_water.py (new), agriculture.py (optional-account validation),
domain.py/store.py (version/dispatch/authority), living_world.py (opt-in orchestration),
economic_autonomy.py/multi_professional_trade.py (scoped output buffering),
scenarios/test_village/play_recurring_crops.py (new playable world), existing AE
session/config hook, current-version test/CI oracles and authentic-old-save case.

Short real8-NPC cycle first; dry/finite source, unauthorized/wrong actor/place,
duplicate collection/delivery, unsafe/busy actor, empty funding, unknown route,
strict flags, default-off, snapshot/reopen/genesis replay/SQLite integrity and
conservation regressions. Repeat in independent worlds/command chunkings when
meaningful. Focused3.10/3.13 then one grouped full regression + needs/browser on
the final code/test SHA. Do not rerun old12h/24h economic experiments. No survival
or perfect sales threshold. Update WORK_QUEUE/ROADMAP/handoff after observed
results; independent review deferred, P0/PLAY48 production unapproved.

## Initial observed results before final CI

Python3.12 local focused37/37 in60.15s (before the final closed-session case),
including the real46/74 original-writer refusal and reopening unchanged files.
Ain Safa at t2400:4 planted,3 harvested,3 actual bread jobs,6 purchases/meals,
31 copper preserved; all three bread wages actually paid, no Carlos actions.
A source grant does not teach roads. The first AE probe exposed local-only
frontier search getting stuck behind an already visited branch; water planning
now searches only the actor's surveyed graph for reachable unvisited endpoints.
The corrected AE t14400 probe passed in54.26s:2 planted/harvested,5 grain remain,
field copper0,1 water drawn/carried/delivered,60 copper, bakery2 bread/copper0.
Fahad made1 batch and still has1 personal copper against grain price2. This is
a real purchasing-capital constraint, not hidden by invented funds or prices.

A delivered water input initially delayed planting to an arbitrary wait end.
Delivery now precedes SAME-tick local production; physical work/trade/needs/
water state match for100/300-second waits and reopen, excluding revision only
(extra TimeAdvanced events legitimately differ). A test ordering assertion was
corrected to sort job records by actual start time, not lexicographic job ID.
Empty finite sources remain empty; unmet wages remain unpaid; malformed and
unauthorized water accounts, absent paths and unsafe actors cannot mint water.

Owner-approved unlimited wells are explicit grants backed by a real well asset,
not fake rain or a finite source refill. Existing hydrology/supply is untouched.
Those local checks preceded the final exact-source gates recorded below.
No second12h/24h economy experiment is part of the batch.

## Exact-source focused evidence

Candidate `3681e13e2ae91b8b89b58ecd20e06f1fba759329`, draft
[PR211](https://github.com/daboolgame123-creator/Carlos-RPG/pull/211) against PR210.
[Focused46456315739](https://github.com/daboolgame123-creator/Carlos-RPG/actions/runs/46456315739)
passed87 cases per Python3.10/3.13 (79.60s /59.29s), playable CLI smoke, bounded
AE integration1/1 (38.67s /26.98s), and complete AE-report/state parity.
The downloaded3.13 state also equals the local3.12 SQLite genesis verification;
state hash `d97a4f7e6f8cbe14cbcbe146eb3cf8e895e10f5058851b6a4684e8f4ed7dc0e6`.
Do not describe this report parity as a separate cross-version raw-ledger hash
comparison; each SQLite history was independently replayed and verified.

[Needs/Arabic/browser46456402015](https://github.com/daboolgame123-creator/Carlos-RPG/actions/runs/46456402015)
passed Linux3.10/3.13 and Windows3.13. The complete grouped regression
[46456402131](https://github.com/daboolgame123-creator/Carlos-RPG/actions/runs/46456402131)
passed on the exact candidate; the final closure decision is recorded below.

Actual AE water chronology: request8220, first collection10650, delivery12210,
second request12930. The worker first explored roads, then carried water over
known real segments; no new road or remote stock credit was added to AE.
Second harvest completed by12930; five grain remain. The remaining bakery
constraint is shared workshop operating finance: the existing profession buys
inputs with PERSONAL copper while sales go to the SITE. Future analysis should
study recorded legitimate workshop purchase expenses/settlement from actual
employer cash, not another personal grant, wage increase or invented money.

Ain Safa remains a separate8-NPC/31-copper world, not a replacement or money
transfer into AE26/60. The next step after this batch's final gate is a small
shared workshop-expense contract review; do not claim a self-sustaining economy.

## Final grouped verification and explicit closure

Exact code/test/workflow SHA `3681e13e2ae91b8b89b58ecd20e06f1fba759329`.
Full run46456402131: **2107 passed + 1 skipped per Python3.10/3.13**, all90/90
steps successful per job. Pytest took2278.61s (37:58) on3.10 and978.16s (16:18)
on3.13. These are individual runner measurements, not proof of a general speed
change. The preserved87-case gate took79.60s/59.29s; the26-NPC probe remains
outside daily testpaths. Full CI ran once for this batch; docs-only evidence
must not change code/tests/workflows or trigger another full run.

Self-review found no remaining blocker in the analyzed batch contract. Actual
water custody, source permissions, dry-source refusal, healthy/free actors,
unknown roads, finite stocks/cash, paid versus unpaid wages, duplicate and
unauthorized requests, old-save immutability, in-transit reopen, genesis replay,
command-chunk semantic parity, cross-Python state parity and SQLite integrity
are verified. Analysis of the second cycle is complete, and its three linked
implementation tasks are **CLOSED_TECHNICALLY / EXTERNAL_REVIEW_DEFERRED_BY_OWNER**.
This is not independent review or approval of P0, PLAY48 sustainability, story
modification, main merge or universal survival.

Limits: the water slot is dedicated to one signed farmer/field itinerary; no
new general legal title or player water-drawing API is implied. Unlimited well
access does not refill finite water stock or invent rain. Ain Safa has its own
explicit31-copper genesis; AE26 retains60 unchanged. The broader bakery remains
constrained by personal purchasing capital, so the next task is the common
workshop-expense review, not another individual funding fix. No implementation
of that next contract began before this batch's gate closed.
