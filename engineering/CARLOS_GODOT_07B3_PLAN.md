# GODOT-07B3 — تنويع القتال: رامٍ في الجناح الشرقي
Status: IMPLEMENTATION CANDIDATE; targeted CI and cumulative playtest required.

Base: f9940b39a4719cb359b7e8a08f0b591d8077cea0 (07B2; owner liked inscription, CI 47625042783 passed).
The owner requested no intermediate app updates/playtests until the cave is complete.
Use one agent in ChatGPT and existing GitHub CI; no Codex.

## Design sources and decision
- [Game Developer: Level design for melee combat systems](https://www.gamedeveloper.com/design/level-design-for-melee-combat-systems): experienced designers recommend introducing an enemy's distinctive behavior before escalating combinations.
- [Game Developer: The Art and Science of Pacing and Sequencing Combat Encounters](https://www.gamedeveloper.com/design/the-art-and-science-of-pacing-and-sequencing-combat-encounters): different roles and encounter pacing; avoid overwhelming the player.
- [Scientific Reports 2025](https://doi.org/10.1038/s41598-025-14628-2): intermediate difficulty, expectations, success matter across the studied puzzle/racing/platformer data, not a direct validation of Carlos.
- [IJHCS 2025](https://doi.org/10.1016/j.ijhcs.2025.103502): objective and perceived difficulty only partly match; test human experience at the final cave acceptance.

Reuse existing archer species (6HP, 60XP, 1 iron ore), existing visible windup and collision-aware projectile, one new ID cave_archer, home local (848,380) in the existing east wing. Original goblin, gate, inscription, geometry, lights, exterior enemies and resources remain unchanged. The archer's first life is a accounted renewable source, activated by existing lifecycle rules, not created on save load. No mandatory fight, forced gate lock, boss, chest, new weapon or new terrain here. Player can retreat.

## Save contract
The old exact two-extra roster remains readable and validated against the old templates; only after full validation append a dormant life and empty progression encounter, with due=current saved hour. No new save field, retroactive XP, free loot or changed existing generations. New saves contain 3 extras and the new archer's projectiles have the correct owner and cave coordinate space. Earlier executables will not read the new roster; preserve backups on final install. Old non-lifecycle saves still initialize through their existing migration.

## Evidence gate
Targeted CI: existing cave, terrain, saves, original and cave combat, lifecycle, inscription, eastern archer and migration/projectile/loot tests. The new AI fixture exercises warnings and projectiles using actual simulation; reward checks use the native damage settlement method. Local visual play and balance not verified in this chat. Intermediate CI does not export an extra Windows package or install; final cave build and cumulative checks required.
