# GODOT-08D — combat feel redesign / owner-approved direction

Owner feedback 2026-12-06: no abstract attack arcs, warning circles or lines; prefers actual body/arm/weapon motion. Intelligent short local signals such as a red glint on an enemy bow are acceptable. Selected medium fluid speed like CrossCode, modest slowdown instead of standing still on attack, varied sword combo, challenging enemies requiring focus/timing, and a ground roll. Preserve approved cave and economy; pause addition of weapon specials. Base d7b5c6b6a13344f26f80a51b4faf7d454be03b3f, CI [47657649017](https://github.com/daboolgame123-creator/Carlos-RPG/actions/runs/47657649017) passed. PR220 remains draft; do not merge without permission. No intermediate installs.

References: [Enemy design and enemy AI for melee combat systems](https://www.gamedeveloper.com/design/enemy-design-and-enemy-ai-for-melee-combat-systems) explains readable enemy preparation poses and weapon-local glints for fairness. [Jason de Heras: communicate game and hit feel](https://www.jasondeheras.com/gamedesign/2021/4/23/how-do-3rd-person-melee-combat-games-communicate-game-and-hit-feel) explains animation authored around contact timing, anticipation and follow-through. Use their principles, not their art or exact timings.

## D1 — pose presentation foundation (this commit)
Keep the authoritative physics, timing, save format, damage, reach, cooldown and XP intact. Add a pure pose sampler derived from existing clocks. Animate held sword and connected arm/body with contact then recovery; guard uses a physical held blade; roll uses a tucked rotating pixel silhouette, existing physical displacement and no new immunity. Remove abstract player attack/guard/special/dodge traces; weapon strokes represent actual arms, bow, club and blade. Goblin draws body/club loading, contact and recovery from its locked warning/swing, brief red club-local glint near impact. No floor warning for goblin only. Keep other enemy warnings until their distinct replacement is ready; do not silently remove readable warnings before animating them. Existing ability rules unchanged. Restore view from saved authoritative timing; no new save fields. Render genuine Windows frames, verify pose samples/input/restore and regress existing combat/cave/guild. Render QA is evidence, not yet human approval.

## D2 — combat resources (owner-approved addition)
See [08D2 resources](CARLOS_GODOT_08D2_RESOURCES.md). Establish stamina and mana before the combo, preserving movement and combat timing in this batch.

## D3 — sword mechanics
Three readable strike variants, short input buffer, actual impact timing synchronized to pose, modest attack movement slowdown, deterministic real-time cooldown, no auto-repeat. Reconcile actual hit timing, range, save/resume and regression tests. Tune concrete values using the prototype rather than treating them as approved.

## D4 — roll and hit response
Polish physical roll (direction, anticipation/landing), ability transitions, short visual flinch/recoil, sound; no extra mechanics or invulnerability without testing. Tune responsiveness and collision.

## D5 — goblin challenge and prototype acceptance
Readable windup, locked aim, follow-through and exploitable recovery; deliberate positioning, patterns, difficulty without artificial HP inflation. One complete playable encounter, rendered before/after, real input, performance and saved-game checks. Owner reviews the combined small prototype, not each intermediate patch. Revisit all choices based on gameplay feedback.

## D6+ — transfer
Only after acceptance, extend the same standard to other weapon families and enemy species including archer draw/release and local red bow glint, then return to advanced abilities and balancing. No final claim about visual quality, sound, difficulty or smoothness until verified with human play.
