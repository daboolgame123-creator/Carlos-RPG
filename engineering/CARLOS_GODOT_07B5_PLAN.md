# GODOT-07B5 — حارس الصخر
Status: implementation candidate; targeted CI, balance and final playtest pending.

Base: 8ec049e42e2d4548d26bd343540311e65bc80002. [Successful targeted CI 47630487464](https://github.com/daboolgame123-creator/Carlos-RPG/actions/runs/47630487464): treasure 33/33, armory 155/155, prior cave suites passed. No intermediate install/playtest by owner.

## Design sources and decisions
- [Designing for Difficulty: Readability in ARPGs](https://www.gamedeveloper.com/game-platforms/designing-for-difficulty-readability-in-arpgs), Death's Gambit designer's experience: readable attack patterns and countermeasures matter to perceived fairness.
- [Psychonauts 2 modular boss maneuvers](https://www.gamedeveloper.com/marketing/using-a-modular-system-of-maneuvers-to-design-i-psychonauts-2-i-s-boss-fights-in-a-hurry), production experience: telegraph/attack/recovery can share the existing combat mechanisms.
- [Boss Battle Design and Structure](https://www.gamedeveloper.com/design/boss-battle-design-and-structure): culmination tests learned skills and varies tension.
These are professional design accounts, not direct empirical validation of Carlos. The stats are provisional.

## Implementation
Extend the existing cave within the same bounds with a northwest 192x192 chamber and a two-cell-wide approach. Preserve previous floors, rocks, entrance, map dimensions, outside, archer and treasure. Atlas derives the new plan from the same floor rectangles. The guardian has a new readable pixel silhouette and visible health bar. Home local (128,128); 18 HP, 52 movement speed. Alternating locked sweep (54 range, cone .40, .70s tell, 2 damage, 1.20s recovery) and radial slam (63 radius, .90s tell, 3 damage, 1.45s recovery), with stationary recovery and collision-aware impact. Keep all other species unchanged. No gate locks, immunity phase or new control scheme. Retreat preserves wounds. A future balance pass will test starter and acquired equipment.

Use the existing lifecycle, progression and conservation contracts, with one additional dormant ID. First activation reserves one iron ore through the normal accounted source; defeat is final (generation 0, due -1), loot is finite, full player contribution earns 180 XP once. Older exact two/three-extra rosters append missing dormant entries only after validation. Save mode 0/1/2 lives in the existing species-specific step_clock; spawn derives warning range and cone, including mid-windup resume. Boss death is the completion evidence, not a separate achievement currency.

Checks: authentic old suites, prior roster migration, actual physical chamber access, real input dodge, stationary recovery, distinct tells, live slam hit, mid-tell disk parity, native sword wound, retreat, native damage settlement, loot and reward once-only, permanent defeat across save and elapsed world time, forged lifecycle/mode rejection. Reward settlement test is not a full human boss fight. No Windows package yet; final visual, human balance and complete regression remain.
