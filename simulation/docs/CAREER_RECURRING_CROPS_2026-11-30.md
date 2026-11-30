# Recurring crops batch — review before implementation, 30 November 2026

Base PR210 open/draft at e71a772 (code2b63b7c, full2082+1 per3.10/3.13,
run46436762354 success verified directly). Separate branch
feature/carlos-recurring-crops-20261130. CHAT_EXECUTABLE / IN_PROGRESS.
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
The grouped final CI and expanded neighboring scope remain pending at this point.
No second12h/24h economy experiment is part of the batch.
