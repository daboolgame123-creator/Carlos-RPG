# GODOT-08D3 — sword combo timing prototype

Baseline: `0cca40cdbfcfffa0ce69eb995dcc29f8943999eb` (08D2, successful targeted CI). This is a draft, deliberately not yet connected to live combat. No changes to the cave, economics, existing weapon damage or save schema.

## Provisional design
- Three physical sword strokes: first fast swing, reverse swing, heavier short-angle thrust/sweep. Q is a stronger prepared strike. Values are experiments, not release balance.
- The existing weapon profile cooldown is the base period, preserving the distinction between owned sword variants and handling upgrades. For a basic 0.32-second period, regular action durations are 0.32 / 0.352 / 0.416 seconds, contact at 0.080 / 0.1056 / 0.15808 seconds. Focus duration 0.64 seconds, contact at 0.352 seconds.
- Movement factors: 0.78 / 0.74 / 0.68 / 0.42. Damage factors: 1 / 1 / 1.25 / 1.75; final integer rounding and the actual damage path still need integration. Existing stamina costs: 8 per committed normal stroke, 22 focus.
- One buffered press, accepted only after contact and during the last 0.16 seconds of strokes 1 or 2. Spending occurs when a stroke starts, not on buffering. No automatically queued fourth strike; no focus/normal overlap. A gameplay caller must reject key echo, modal input and incompatible actions.
- One elapsed timer drives contact and the body/hand/weapon pose. The persisted timeline stores only committed action, aim, elapsed and period. An uncommitted input is not restored. A completed contact is inferred from elapsed so it is never repeated on restore. Actual snapshot integration and historical in-flight save migration are still required.
- Keep the existing melee range, cone, obstacle, progression, loot, guard, dodge and resource rules when connecting this. The old Q circle behavior must be replaced deliberately, with compatibility for old saves and an explicit shared-cooldown decision. Do not silently bypass old tests by keeping a different gameplay path for direct API calls.
- Next: wire the model into `combat.gd`, `game.gd`, `actor.gd`/weapon view, `snapshot.gd` and input. Update only assertions whose intended combat contract actually changes; preserve safety/ownership/collision regression assertions. Add real-game hit, wall, save, input, movement and 1/2/4 speed verification plus actual rendered frames before considering 08D3 complete.

## Research
- https://doi.org/10.1109/TG.2021.3072241 — game feel: physicality, feedback and support for intent.
- https://www.gamedeveloper.com/production/art-design-deep-dive-using-a-3d-pipeline-for-2d-animation-in-i-dead-cells-i- — prioritize animation and fast timing iteration.
- https://www.jacobfernandez.dev/projects/combat-system — timing-driven contact and bounded buffering as a concrete developer implementation. Values above are not copied from these games.

## 08D3 normal-sword integration candidate
This follow-up connects normal sword attacks through the same live and direct combat path. Q remains the older special until a separately verified focus integration. _attack_cooldown is a derived compatibility mirror while a sword stroke is active; the elapsed sword timeline is authoritative. Old saves without the optional extension retain the legacy pending/effect timing. New saves do not replay an already elapsed contact or persist an uncommitted key press. Sprinting is suppressed during committed normal strokes and movement is reduced but not frozen. No dodge cancellation or hit feedback changes yet.

Tests expecting old instant damage now assert no pre-contact damage and check the same damage/range/XP at the new contact. The long-sword test checks the intentionally changed late-buffer behavior and does not accept early spending or damage. The original cave completion regression remains required. CI must pass before calling this candidate verified.

## Focused sword integration
New Q input for swords uses the same authoritative timeline as normal attacks (move 4), at the equipped sword's existing period times two. Basic sword: 0.640 s total, 0.352 s contact, 42% walking speed, 22 stamina, 1.75x ordinary damage rounded to integer (2 -> 4). Focus has a forward cone of 0.65 and no added physical range or armor piercing. These are provisional design values, not accepted balance. Shared three-second Q recovery remains in the existing special model, with no second active hit timer. Axe Q is unchanged. A save of the historical circular sword Q is still resumed through its original special clock; only new inputs use the directional focus. No new speed-variant test matrix has been added; the existing regression timing checks remain intact. Future time acceleration policy is undecided and outside combat scope.
