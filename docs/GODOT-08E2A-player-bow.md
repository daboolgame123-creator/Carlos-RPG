# GODOT-08E2A — Player bow identity

Precondition: 08E1C passed at e378cebf47eadbf58f381f2f4f6071e9cf4c3774 (167 resource checks, 499 balance checks, Windows build and full combat green).

Design reference: [Supergiant developer reply on Hades bow timing](https://steamcommunity.com/app/1145360/discussions/0/2632849318068749431/) and [official High Speed Update](https://www.supergiantgames.com/blog/hades-high-speed-update-patch-notes/). Readable preparation and a payoff for commitment, with explicit trade-offs. These are design references, not copied assets or numbers.

- Normal LMB/Space retains 0.18s preparation, 0.47s period, 2 base damage, 254 range, 340 speed, 8 stamina. While drawing the player moves at 65% walk speed and keeps the committed aim; sprint cannot overlap.
- Q (existing movement/facing direction convention) commits a focused single shot: 0.65s stationary draw, 0.25s release recovery, shared 3s Q cooldown, +2 damage (base 4), +24 range, speed 460, 20 stamina. No target lock, penetration, multishot or enemy changes. Still uses the same swept projectile collision and bow mastery. Normal attacks do not consume the Q cooldown; focus cannot bypass it after switching.
- Derived two-arm nocking, string pull and release use the existing clocks, gold accent and heavier arrow, existing local bow sounds. No lights, imported assets or separate hit timer. Enemy archer pose sampling is unchanged.
- Persistence retains the existing shot shape: exact speed distinguishes the new focused arrow from the original. Validate both ranges and damage against authoritative progression, including normal legacy arrows. Active charge and release are represented using existing special/effect/attack state. No retroactive resource cost or reset.
- Tests: fixed x1/x2/x4 timing, real queued input and cost, collision with wall and first monster, save/restore during charge and airborne, forged arrow rejection, Q cooldown after equipment switch, rendered frames. All provisional balance and appearance await human play. No magic.

## Verification correction

Initial CI at 9ee793138248b8f04ff5bfd46603f1cc55918140: player bow 81/81, progression 171/171, resources 167/167, Windows build, visual preview and combat repair suite passed. The full regression stopped on the old movement expectation (32.4 units in 18 ticks at full walking speed) at all three rates. This conflicts with the intentional bow-draw movement penalty. The updated contract requires 10 pre-contact ticks, release on tick 11, 12.87 units walked during the 11 draw ticks (108 * .65 * 11/60), 12.6 units in seven full-speed ticks after release, and 25.47 total. All original cross-rate equivalence and pause assertions remain. The world-speed check now runs before expensive rendered diagnostics, without duplicate execution. No runtime behavior changed in this correction; final regression must pass before the next weapon.
