# CAREER-SHOPPING-TRIP-LIFECYCLE — 30 November 2026

Classification: CHAT_EXECUTABLE. Status: CLOSED_TECHNICALLY / EXACT_SHA_FULL_CI_PASS / EXTERNAL_REVIEW_DEFERRED_BY_OWNER.
Base `cf56bfd1caa0baf1099c59c18a2204a6752c3c87`, draft PR #209; its runtime
`2c5aded` passed full 2071+1 regression on 3.10/3.13 and the paired 12h pilot.
PR#185 remains open/draft at `416e26b6c037b2fc504c8454d9b607aadeee7eba`;
its original `feature/carlos-engine-needs-20261126` head is unchanged and is
an ancestor of this development branch (git ancestry verified).
The planned defect is documented in [pilot evidence](CAREER_FOOD_SHOPPING_PILOT_2026-11-30.md):
outbound search through an already-known market was repeatedly reversed home.

## Review before implementation

The existing navigation.target field already accepts a known destination and
survives replay/snapshot, but has no completion event. Merely using it would
leave professional/routine selectors blocked after arrival. This repair records
the actual chosen destination with NPCNavigationTargetSet before the first leg,
continues that recorded known-road target across intermediate places, and emits
NPCNavigationTargetReached only while physically at the matching active target.
A real survey records roads at the reached place. A completed return to the
person's actual home/work anchor cannot later reclaim a new outbound errand.

Persisted state shape is unchanged (Schema46); the new replayed completion
contract requires Rules74. Rules73 files must be refused without mutation and
remain readable by their actual original writer. No migration, header edit or
event upcast. Existing explicit known targets retain priority during shopping;
normal owned-food, fatigue, danger and injury decisions may pause their travel.
The active destination is completed only by actual arrival, not by narration or
an identifier convention. Prices, money, stocks, roads, wages, NPC roles, player
choices and the default-off shopping pilot are unchanged. No interface work.

Files: navigation.py event handler, domain.py Rules/event dispatch, store.py
movement capability gate, market_navigation.py continuation/return lifecycle,
living_world.py recorded itinerary scheduling; current-version oracles and CI
pins updated separately from historic baseline pins. Existing navigation state
is reused; no new field or save migration. README and handoff document refusal.

## Acceptance, trust and short reproduction

A finite eight-NPC scenario has seven real paid artisans and one merchant.
A genuine prior food quote/purchase leaves an empty intermediate market. The
workers learn adjoining roads by real surveys. Each artisan earns two original
employer coins through a one-second job, reaches the market, returns to their
work anchor, and starts a new search toward a previously unvisited frontier.
On unmodified source73 the test fails in 0.75s: the frontier remains unvisited.
The same test on the repaired source passes in 1.14s. No wage or visit is forged.
Fixture setup corrections (distinct home/workplace, stock before recipe and
full-life prerequisites) were fixed before treating the failure as reproduction.

Additional short cases require a recorded multi-leg goal to survive close/open
at the intermediate market, complete the genuine return, and allow a later
outbound destination without an endless cycle. Forged/untrusted/wrong-location
or in-transit completion must roll back. Rest/danger/owned food pause the goal
without deleting it or moving the actor. Existing paid and unaffordable visits,
market memory, navigation, movement, profile defaults and private NPC contracts
remain regression gates. No success target for selling food or survival.

Local initial short group: 40/40 in 6.92s on Python 3.12.14 before the added
pause/in-transit cases. Expanded neighboring suites passed 94/94 in 61.85s;
this includes authentic 46/73 save refusal and the original reader reopening
unchanged bytes. The final ten lifecycle cases passed in 2.93s, including real
rest followed by physical arrival. The dual-version short gate, bounded12h
paired integration (outside default tests), complete report parity, and one
full3.10/3.13 + needs/browser gate all passed on the final code/test SHA. Full
regression and the paired experiment ran concurrently after the short gate.
The old broken12h arm was reused from exact-source artifacts, not rerun. No
24h expansion was needed.

## Limits

Source-level review only, not independent approval. P0 and PLAY48 sustainability
remain unapproved. Keep a separate development branch and draft PR, main/story
untouched. Do not treat a schema-compatible state layout as permission to load
an old Rules73 event history with the changed reader. Update WORK_QUEUE,
ROADMAP, handoff and the report only with observed results.

## Observed bounded-world result

Code/test SHA `2b63b7c3071351326bdba46c7dd337673c87722d`; draft
[PR #210](https://github.com/daboolgame123-creator/Carlos-RPG/pull/210) targets
PR #209's branch, not main. [Focused run #46436654341](https://github.com/daboolgame123-creator/Carlos-RPG/actions/runs/46436654341)
passed 95 nearby tests per version: 64.66s on Python3.10 and 36.73s on3.13.
The paired pilot passed 1/1 in426.48s on3.10 and250.84s on3.13; the full-report
parity job also passed.
The local Python3.12.14 paired pilot passed in 411.91s; its complete reports,
state and ledger hashes equal3.13 for both arms. All complete reports also
match the downloaded Python3.10 artifacts.
[Needs/browser run #46436762243](https://github.com/daboolgame123-creator/Carlos-RPG/actions/runs/46436762243)
is successful on Linux3.10/3.13 and Windows3.13.

All columns measure h12; the broken-pilot column reuses the verified original
Rules73 artifact rather than executing that expensive arm again. The corrected
control's complete ledger, semantic state and report match the prior control
once only the deliberate version and version-bearing state hashes are removed.

| Measure | AE control, shopping off | Broken shopping Rules73 | Corrected shopping Rules74 |
|---|---:|---:|---:|
| Completed jobs / copper wages | 26 / 26 | 26 / 26 | 26 / 26 |
| Trades | 21 | 20 | 24 |
| Meals | 45 | 45 | 49 |
| Completed physical trips | 306 | 1648 | 886 |
| Event revision | 2586 | 6937 | 5332 |
| Regional bakery food sales | 0 | 0 | 0 |
| NPC hunger100 at this checkpoint | 26 | 25 | 21 |
| Remaining physical food | 7 | 7 | 3 |
| Total copper | 60 | 60 | 60 |

This is fewer wasted trips and four more existing food portions actually eaten,
not another production cycle, death measurement or proof of sustainability.
Against the old broken shopping arm, forest_keeper, forge_worker, ridge_farmer
and tool_keeper each ate3 rather than2 portions. Their h12 hunger is89 rather
than100; this is a checkpoint difference, not a lifelong survival guarantee.
Shopping still adds travel compared with disabling shopping; this is not a
claim of globally optimal routing or a complete traffic-performance repair.
Some pre-existing work/home commutes remain, for example Nader's 72 trips in
each direction between ridge_tools and ridge_home before his later food trip.
No additional policy is enabled to hide that behavior in this task.

Mazen actually reaches ridge_bakery at t31890 and Safiya at t38000; the prior
pilot never brought either there. Both have only one personal copper at those
arrivals, while the genuine local bread offer costs two. Mazen's opening two
coins plus one wage minus his two-coin plank leave one. Safiya's opening two
plus three wages minus the two-coin hoe and two-coin river food leave one.
Her grain sale at t8580 pays the field owner (stock_owner_id=ridge_field), not
her personal purse; it cannot silently finance a loaf. No later personal trade
changes either balance before these bakery arrivals. Two site-owned bakery
loaves and one ridge_market portion remain; ownership is preserved.

Safiya's river-food purchase at t32040 and Nader's at t31740 are physically
local genuine trades. The selected seven-person report records their visits,
wallets and meals, while all26 residents remain autonomous and Carlos stays
at home with unchanged resources and no work/trade. Conservation, actual route
length/time, personally known roads (including the new continuation helper),
SQLite integrity, genesis verification and close/reopen passed in the pilot.

Final corrected-shopping state hash:
`851cfe59497ba25deb1f49aaf9ecdd59c4f6103cdac248f24e2d30b481d6e642`;
ledger hash `cab44b87317ae2abc5cf7166c7236383b4a6ca68bcd2d82c5a9faad146bcf40c`.
The next planned analysis after all gates pass remains the second finite
water/crop/bread cycle: inspect actual water delivery, unsold output, employer
wages and local demand. Do not fund individuals or create resources to force
sales; do not expand to24h without a new isolated question.

## Second-cycle boundaries confirmed by this experiment

The corrected h12 artifact still has ridge_field water0/seed1/grain2/copper2;
ridge_bakery grain0/food2/copper0; and Fahad personal copper1. The river now
holds copper7 but fish_stock0 and food0. Selling fish recovered employer money
without replenishing a finite biological source. Therefore another cycle must
account for water custody and delivery, existing output clearance, personal
versus employer cash, finite fish/crop stocks, needs and the real shift. Water
alone or money alone cannot be declared sufficient. These are implications of
the measured world, not an implemented water/replenishment policy.

## Final verification and explicit technical closure

[Full regression #46436762354](https://github.com/daboolgame123-creator/Carlos-RPG/actions/runs/46436762354)
passed on exactly `2b63b7c3071351326bdba46c7dd337673c87722d`:
**2082 passed + 1 skipped per Python3.10/3.13**, all90/90 steps successful in
each job, including historic compatibility/default-off parity gates. Pytest
wall times were1715.03s (28:35) and1777.56s (29:37) respectively. This run was
slower than the prior run despite only11 added fast tests and unchanged
shopping-off world semantics. These single-run totals do not establish the
cause of runner variability or a general engine-performance regression.
The short95-case gate remains separate; the paired12h experiment is outside
default testpaths. No second full run was launched for documentation.

Self-review found no remaining blocker in this itinerary contract. The eight
NPC red-to-green reproduction, completed-return/fresh-search lifecycle,
rest/resume, immutable refusals, authority, genuine old-save compatibility,
conservation, replay/reopen and cross-version world parity are verified.
Decision: **CLOSED_TECHNICALLY / EXTERNAL_REVIEW_DEFERRED_BY_OWNER** for this
bounded task only. No independent approval, main merge, story change, automatic
migration, general survival guarantee or P0/PLAY48 production acceptance.
The final documentation successor must leave code/tests/workflows identical
to the tested SHA; verify that diff before pushing it with skip-ci.

Next: `CAREER-SECOND-CYCLE-ANALYSIS`, the already planned water/input/output/
wage/local-demand review using these artifacts and5–10 representative NPCs.
Define exact existing APIs/files and negative acceptance cases before changing
any policy or trusted scenario configuration. No further implementation was
started in this delivery.
