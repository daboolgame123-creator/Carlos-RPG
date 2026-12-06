# GODOT-07B4 — صندوق الرحّال
Status: implementation candidate; CI and visual acceptance pending.

Base: 8912e122f03071112d024afef646c0534c7f153c, successful targeted run [47628622536](https://github.com/daboolgame123-creator/Carlos-RPG/actions/runs/47628622536), archer 45/45. One agent, no Codex, no interim owner install or playtest.

## Design evidence
- Tang and Kirman (2025), [Designing for curiosity: Understanding player engagement with treasure chest mechanics in open-world games](https://doi.org/10.1016/j.ijhcs.2025.103575): placement, timing and balancing reward/discovery matter; excess chests can lead to fatigue. Their findings guide a single recognizable chest, not a repeated loot treadmill.
- Adam Robinson-Yu (2021), [Crafting a tiny open world](https://blog.playstation.com/2021/08/05/crafting-a-tiny-open-world-a-look-behind-the-scenes-at-the-creation-of-a-short-hike/): developer experience encouraging the less-traveled path and rewarding curiosity. Not a controlled study.
- Ryan and Sheng (2023), [Optimal Sequencing in Single-Player Games](https://doi.org/10.1287/mnsc.2022.4665): theoretical model links reward and difficulty sequencing; motivates a reward after the eastern encounter, without claiming it validates this cave balance.

## Scope and balance
One finite sword, wayfarer_blade, at local (880,224) in the existing eastern wing. Chest must be approached within E reach and line of sight with the player alive, and the existing archer must have an actually spawned, defeated generation. Exit and normal corpse loot retain priority. No mandatory quest, added enemy, new floor or progression currency. A reward of 3 base damage, 42 range and 0.40s cooldown vs long sword 3/46/0.44 and starter 2/39/0.32. Provisional tuning, not human-tested balance. The existing sword family mastery applies; no auto-equip or additional XP. Sell 7, buy 14 copper transferred through existing merchants, no minted cash.

Armory v2 adds exactly one unique identity, initially held by rock_cave. Old exact v1 rosters remain readable and upgrade after full validation, retaining every owner and equipped ID. The chest visual is derived from actual custody: player or merchant ownership means opened, including after sale/re-entry/reload. It never replenishes. Earlier executables cannot read v2 saves; backup before final installation.

Targeted checks cover remote/locked/repeated rejection, actual native damage settlement, possession, equip profile, absence of unrelated changes, old/new save validity, disk parity, finite merchant sale and open chest after selling. Existing cave, archer, discovery, combat, terrain, lifecycle, saves and armory contracts rerun. No package until full cave is ready.
