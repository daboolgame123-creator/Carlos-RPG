# 06F-F2 — approved economic contract reorganization

Base a2f05aab9437dcb73bd35400d95ce340ace37acc; one agent;
branch feature/godot-06ff2-village-livelihood. Owner explicitly authorizes the
architecture identified in06F-F. Base CI47434769993 observed SUCCESS.

Scope: native Godot implementation, not Python experiment import or rewrite.
Keep primary paid professions/core owners; register village/site/skill identities
and one authoritative worker dispatcher, using Resident movement and Economy
conversion/events/accounting. Common task and paid job/haul are mutually exclusive.
Keep merchants at their stalls. Respect native shifts and at least8h home/rest;
include outbound, collection, work, bulk delivery and return in task admission.
Batch paid dispatch and common deliveries; remove superseded autonomous empty
shopping shuttles when common meals are locally available. Eating threshold12.

Common owners start with ZERO goods and money, including on legacy load. No
automatic transfers from sites/markets/person/player. New source charter:
two finite harvestable wild seed units per local existing field (never replenished),
wood quota6/day capped12, well water4/day capped8 per village. These are NEW,
explicit ecological rights/resources, not transfers/duplicates of old grain,
wood, water or seed. They become physical resources only after present labor,
through Economy produced counters and source-tagged events. Opening quotas are
permissions, not stocked goods. Seeds are returned by actual crop conversions.
All old resources remain with their old owners. No copper source/debt/tax/bank.

Functional sites use existing fields/wells/paths; Willow gets a functional local
baking bench. Core manual crop4grain/3h, cooking4bread/1.5h per batch; collection
2wood/1.5h and4water/0.5h; batching when food buffer allows. Normal threshold12
means2loaves/person/day,10per village for4 residents+1driver. Two nonmerchant
producers plus local baker share food tasks before optional paid work. Compute
walking/admission capacity before7-day test; preserve spare time for funded jobs.
No sale of common reserves: food20, grain8, wood4, seed1, water2 protected.
Surplus sales require actual local purchaser demand/budget; no forced trades.

Persistence: optional versioned module with strict shapes, known site/task/skill
IDs, actual route validation, reservations/cargo/source counters and once-only
settlement. Old snapshots initialize empty state at their saved hour, not at
hour7.7; preserve every existing core section and extension/player progress.
No old source reservoir reset or retrospective endowment. Replayed/restored
movement and quotas must match. Additional module live assets join the same
Economy totals and snapshot world ledger, never a parallel economic total.

Order: implementation+targeted adversarial/migration tests -> actual Godot7days
-> only if successful30/90 normal and loss/tools/liquidity stress. Measure hourly
hunger, actual meals, stocks/reserve troughs, labor/walk and daily/last7 activity.
Use isolated APPDATA and authentic old fixtures, never owner save writes. Full CI
on final SHA, no merge/desktop install. Record any remaining blocker and stop at
review rather than expanding scope or an open repair series.
