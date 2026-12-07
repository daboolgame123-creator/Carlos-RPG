# GODOT-08E1B — Slow early melee damage growth

08E1A proved that a legitimately earned level-3 build (4 strength, 3 damage mastery, 1 handling) could one-shot the 18-HP guardian. The base build actually needed 6 normal hits, not 2. The owner agreed to address the progression formula before stamina or enemy health.

## Candidate change

- Keep all allocated ranks, experience, character level, ownership, health, XP contribution ledger and save schemas. No respec or migration. Melee growth is now base + 0.5 * (strength + damage mastery). Retain the precise runtime rating; round once at actual contact after any sword move multiplier. Ordinary and focused damage are integers; damage credited is still actual HP removed. The old formula was base + strength + damage mastery.
- Bow growth is intentionally unchanged (no stacked strength bonus); existing airborne arrow damage contracts stay compatible. Bow-specific progression and stamina are separate future batches. No changes to base damage, reach, timing, stamina, AI, enemy HP, reward values or economy.
- Arabic previews report the precise rating and the rounded ordinary damage. With low integer HP, a half-rank can leave ordinary damage unchanged; it still accumulates toward a later breakpoint and may change a sword combo/focus strike. Do not promise a visible +1 on every point.
- Expected wayfarer (normal/focus): base 3/5 -> 3/5; balanced 6/11 -> 5/8; damage build 10/18 -> 7/11. This prevents a fresh full-health guardian one-shot, but does not guarantee the second phase actually executes or establish final boss difficulty.
- Tests: all item definitions and 24 legal strength/mastery pairs, one-rounding boundary, real six-build-policy encounters, damage ledger/contact reconciliation, allocated disk roundtrip, authentic legacy progression and existing combat regression. Human balance is still required; no merge.

Design reference: [Theodore Fishman, Sucker Punch, Honoring the blade (2020)](https://blog.playstation.com/2020/11/25/honoring-the-blade-the-lethality-contract-and-combat-balance-in-ghost-of-tsushima/). Use a hits-to-kill matrix and preserve the value of progression; avoid making HP inflation the first resort. The candidate half-point formula is our own, not a value taken from that game.

## Verification correction

The first 08E1B CI run passed existing combat/world/save regressions, but the newly included older progression suite failed its two full-ledger comparisons. A fresh fixture has dormant extra encounters; combat.tick invokes lifecycle.advance before resolving attacks. The original fixture took its full-ledger baseline before initial activation. The revised test explicitly runs ordinary activation, requires the expected new encounter records and no changes to XP/mastery/other progression, then repeats the original strict full-ledger comparisons for air and wall attacks. No runtime changes in this correction. The CI result, not this diagnosis alone, determines acceptance.
