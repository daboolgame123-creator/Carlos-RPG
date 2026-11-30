# CAREER-FOOD-ACCESS-PILOT — 30 November 2026

Classification: CHAT_EXECUTABLE. Status: IMPLEMENTED_CANDIDATE / VERIFICATION_PENDING.
Base: `01d16c16c93cea469f397568d96697febfe9d795`, analysis PR #208.
Contract: [completed food-access analysis](CAREER_FOOD_ACCESS_ANALYSIS_2026-11-30.md).

## Analyzed implementation scope

Add `food_shopping_pilot=False` only to trusted local create_session. Require a
strict boolean and career_bread_autonomy before creating any world. Pass it to
the existing LivingWorldEngine shopping_routes_enabled constructor argument;
do not mutate engine flags after creation. No CLI/browser exposure, defaults,
stocks, prices, wages, roads, roles, recipes, migration or schema changes.
Leave alternate-food-market search and remembered-stall retries disabled.

Affected code: scenarios/test_village/play_village_local.py only. Fast profile
regression: tests/test_food_shopping_pilot_profile.py. Explicit paired experiment:
scenarios/test_village/test_food_shopping_pilot.py, outside default testpaths.
Dedicated workflow: career-food-shopping-pilot.yml, Python 3.10/3.13 plus complete
cross-version report/state/ledger parity. No core source changes.

## Acceptance and risk boundaries

Both arms must have identical opening state/event hashes and differ only in the
shopping flag. Use the same 26-NPC/23-site/60-copper AE world, observe the seven
residents specified by the plan, and let every NPC remain autonomous. Only Carlos
waits, in bounded 900s chunks, up to 12h (checkpoints 0/3/6/9/12h). No target for
sales, meals or survival. The original AE h12 counts are an independent control.

Check coins and total food on each advance: starting food + actual food output
+ forage = food physically held in all resource bags + meals. Carried supply
is already in the courier bag and must not be counted twice. Inspect every
living-world trade for actual buyer/seller presence and food transfer; inspect
shopping/return proposals against the person's own known road identifiers.
Check trip endpoints/durations, no Carlos work/trade/relocation, full genesis
replay at checkpoints, snapshot, SQLite integrity/foreign keys and exact reopen.
Invalid/unrelated pilot flags must reject before world/event creation. Record
complete private reports as operator artifacts, never player output.

The option changes available navigation behavior, not a promise of food access:
old empty/expensive-stall rules, personal cash, seller presence, work/rest and
output/input constraints remain real possible blockers. A failed/successful
individual purchase is data, not permission for rescue or funding changes.

## Verification plan and observed setup correction

Fast setup/isolation tests passed 7/7 locally on Python 3.12.14. The first local
paired probe failed in the diagnostic's h0 reporting because an unsurveyed NPC
has no navigation record; report absent visited knowledge as empty instead of
inventing it. No runtime correction was needed. Corrected paired measurement
and focused regressions are pending. After focused CI succeeds, open a draft
PR against #208 and run the full 3.10/3.13 simulation/browser/needs gate on the
same exact code/test SHA. Do not call the pilot technically closed before it.
Full 24h retesting and water-cycle development remain separate future gates.
Independent review deferred by owner; P0/PLAY48 sustainability unapproved.
