# GODOT-08 — Deferred owner playtest register

Status: pending human acceptance; do not block development on computer availability. Run after 08D3–08D5 are combined and a verified Windows build is available. Do not mark human tests passed based on CI.

| ID | Check | Expected observation | State |
| --- | --- | --- | --- |
| D3-H01 | Single click, deliberate clicks, fast repeated clicks | Immediate visible preparation; three distinct strokes; no unwanted automatic attack or runaway queued input | Pending |
| D3-H02 | Move in different directions while attacking | Movement remains controllable at reduced speed; aim and visible contact agree; no wall clipping | Pending |
| D3-H03 | Sword variants and stamina | Distinct weight/reach; each committed stroke costs once; no free spam; walking remains useful | Pending |
| D3-H04 | Q focused strike after integration | Clear longer preparation and stronger payoff; greater resource cost, directional readable contact; not a drawn circle | Pending |
| D3-H05 | Save during preparation and after impact | Resumes the committed strike without repeating damage, XP, or payment | Pending |
| D4-H01 | Strike normal, armored, and heavy foes | Visible brief reaction to actual damage; distinguish normal and heavy hits without depending on damage numbers | Pending |
| D4-H02 | Receive enemy hits and roll | Clear player reaction, sensible displacement, no accidental immunity or terrain penetration | Pending |
| D4-H03 | Evaluate flash, recoil, particles, short hitstop, audio and selective camera shake | Use only effects that improve readability and weight; no blinding flashes or excessive shaking; visual recoil need not become physical stun | Pending |
| D5-H01 | Fight the redesigned goblin using stamina, normal/focus strikes and defenses | Fair anticipation, meaningful attack opportunities, readable recovery, no input-reading or unfair simultaneous attacks | Pending |

Owner feedback on 2026-12-06: vary enemy hit color/flash and reaction opposite the strike; investigate stronger alternatives if appropriate. Effects are design goals, not instructions to copy every effect literally. Keep 08D4 separate from combo timing. Physical knockback/stagger changes must be distinguished from purely visual feedback and must preserve collision, world time and save rules.

Owner clarification on 2026-12-06: world time acceleration ×1/×2/×4 was primarily built to test the independent simulation. Do not expand combat testing at accelerated rates. New owner-facing combat playtests use ×1. Retain existing regression safeguards without designing around accelerated combat. Future use as a waiting/travel feature, possible player movement lock at higher rates and forced return to normal on danger are proposals, not approved changes.

08D4A candidate: compare ordinary hit, combo finisher, focused Q, armor/guard and incoming hit. Evaluate directional recoil, tint fading, spark scale, distinct placeholder audio and roll compression. Physical hitboxes should remain in place during visual recoil. Check repeated impacts are readable and not irritating. True hitstop, physical displacement/stagger and camera shake remain undecided; avoid treating placeholders as final assets. Owner computer available, but request human acceptance only once a substantial integrated combat slice is ready.

08D4B candidate: at x1 test rolling during preparation (rejected) and late recovery (accepted), ordinary sword and Q, simultaneous attack and roll, and low stamina. The successful roll must discard the next uncommitted combo strike without refunding spent stamina or resetting Q recovery. Judge responsiveness and whether the 78%/82% thresholds feel fair; these are provisional. Do not request a separate small owner test before the integrated slice is ready.

08D5A candidate: at x1 fight a fresh goblin in the cave and on the surface. Compare quick vs raised-club heavy tell, try side-stepping instead of rolling, deliberately miss an attack and recover stamina, exploit the goblin's short recovery, observe close retreat/side-step and chase. Verify the goblin does not turn its attack mid-swing, cannot phase through walls, and does not require waiting for invulnerability. Observe the feel of strike feedback, sound, normal/focused attacks and roll together. Two nearby goblins should coordinate their new attack starts; only that species is covered. Balance and visual/audio feel remain pending owner acceptance.

08D5A verified at dca966d4a2da83d09e6ffc881d2596d36079d917 (CI 47674129103). Owner test now appropriate: see GODOT-08D5-owner-playtest.md. Windows packaging is a separate delivery-only check; no acceptance until the owner actually plays.

Owner local update 2026-12-06: the Windows export completed but the full embedded CARLOS_VERIFY rejected the old HUD budget and two pre-combo animation-field assertions. The application and saves were not replaced because update-local.ps1 gates installation on that check. Correct the compact HUD, update the verification contract to authoritative combo pose and real contact outcomes, and make CI run the actual local updater before recommending installation. Owner acceptance still pending.
