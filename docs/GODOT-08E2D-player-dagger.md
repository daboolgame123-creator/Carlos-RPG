# GODOT-08E2D — Player dagger identity

08E2C spear candidate at 8a7e29e7e9637f57863a413b0d755a01a72f296f passed its targeted checks and Windows workflow; the final regression was still running when this dagger batch was prepared. The combined workflow must pass before the conventional weapons milestone is accepted.

Design reference: [Dead Cells official wiki, Assassin's Dagger](https://deadcells.wiki.gg/wiki/Assassin%27s_Dagger) rewards attacks from the back. Carlos adopts positioning as a limited reward, not the large multiplier, a teleport, a stun or an automatic target selection.

- Normal dagger remains 1 base damage, 25 reach (29 for hidden fang), immediate contact, 0.18s attack period, 4 stamina and nearest visible single target. It keeps full normal movement. No free rear damage bonus on normal attacks.
- Q: 0.18s preparation at 90% normal walking speed, locked aim, no sprint or roll until contact, 0.20s attack recovery, 12 stamina, existing shared 3s Q cooldown. Base damage 2, reach +4, cone 0.75, nearest visible target. Add 1 damage only if the target's actual facing at contact has dot product <= -0.60 with the direction from the target to player. No guard pierce, no wall bypass, no invulnerability or forced displacement. A funded roll after contact does not reset the recovery or refund the cost.
- One-hand compact strike and retract, distinct focused load and contact pose, appropriately short blade silhouette (including the rare dagger's reach). Use existing effect/commitment clocks, feedback and save shape, not a second hit timer.
- Tests: shop, ordinary and Q real input, affordability, movement and aim at x1/x2/x4, exact save parity during ordinary contact, Q preparation and recovery, physical wall/range/cone/nearest selection, front/side/rear comparison, target turning during windup, no rear bonus on normal and exact mastery. Render five frames. Current tuning is provisional pending human play; no magic implementation or merge.
- Stop at the owner's magic boundary after confirming conventional weapon regression. Do not add staffs, spells or magic economy before receiving the owner's plan.
