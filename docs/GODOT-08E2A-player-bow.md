# GODOT-08E2A — Player bow identity

Precondition: 08E1C passed at e378cebf47eadbf58f381f2f4f6071e9cf4c3774 (167 resource checks, 499 balance checks, Windows build and full combat green).

Design reference: [Supergiant developer reply on Hades bow timing](https://steamcommunity.com/app/1145360/discussions/0/2632849318068749431/) and [official High Speed Update](https://www.supergiantgames.com/blog/hades-high-speed-update-patch-notes/). Readable preparation and a payoff for commitment, with explicit trade-offs. These are design references, not copied assets or numbers.

- Normal LMB/Space retains 0.18s preparation, 0.47s period, 2 base damage, 254 range, 340 speed, 8 stamina. While drawing the player moves at 65% walk speed and keeps the committed aim; sprint cannot overlap.
- Q (existing movement/facing direction convention) commits a focused single shot: 0.65s stationary draw, 0.25s release recovery, shared 3s Q cooldown, +2 damage (base 4), +24 range, speed 460, 20 stamina. No target lock, penetration, multishot or enemy changes. Still uses the same swept projectile collision and bow mastery. Normal attacks do not consume the Q cooldown; focus cannot bypass it after switching.
- Derived two-arm nocking, string pull and release use the existing clocks, gold accent and heavier arrow, existing local bow sounds. No lights, imported assets or separate hit timer. Enemy archer pose sampling is unchanged.
- Persistence retains the existing shot shape: exact speed distinguishes the new focused arrow from the original. Validate both ranges and damage against authoritative progression, including normal legacy arrows. Active charge and release are represented using existing special/effect/attack state. No retroactive resource cost or reset.
- Tests: fixed x1/x2/x4 timing, real queued input and cost, collision with wall and first monster, save/restore during charge and airborne, forged arrow rejection, Q cooldown after equipment switch, rendered frames. All provisional balance and appearance await human play. No magic.
