# CAREER-SHOPPING-TRIP-LIFECYCLE — 30 November 2026

Classification: CHAT_EXECUTABLE. Status: IMPLEMENTED_CANDIDATE / VERIFICATION_PENDING.
Base `cf56bfd1caa0baf1099c59c18a2204a6752c3c87`, draft PR #209; its runtime
`2c5aded` passed full 2071+1 regression on 3.10/3.13 and the paired 12h pilot.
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
rest followed by physical arrival. Next run the dual-version short gate, then a
bounded existing 12h paired integration (outside default tests), compare full
cross-version reports, and run one full 3.10/3.13 + needs/browser gate on the
final code/test SHA. Independent stages may run concurrently after short
checks pass; no closure until every gate passes. Do not replay the old broken
12h arm again: its exact-source artifacts already exist. No 24h expansion yet.

## Limits and next gate

Source-level review only, not independent approval. P0 and PLAY48 sustainability
remain unapproved. Keep a separate development branch and draft PR, main/story
untouched. Do not treat a schema-compatible state layout as permission to load
an old Rules73 event history with the changed reader. Update WORK_QUEUE,
ROADMAP, handoff and the report only with observed results.
