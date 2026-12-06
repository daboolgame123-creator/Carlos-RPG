# GODOT-07E — expanded cave release candidate

## Verified input

- Candidate parent: bd1dc2363697604207fb0e02df774e408064a3d6; stable Godot prototype baseline: 3d3a2555cf9b8cbef4ad35176b7fff64a37b035d. Comparison: 29 ahead, 0 behind. PR #219 remains an unmerged earlier candidate; the release branch carries its changes plus the complete 07D expansion. No main or prototype branch modification.
- [Targeted CI 47651277383](https://github.com/daboolgame123-creator/Carlos-RPG/actions/runs/47651277383), exact parent, completed success. Godot 4.7.2 stable. All cumulative steps passed.
- Integrated adventure: 84 checks, no errors; 2690 scripted frames, 44.833 simulated seconds, 20 attacks, 3 total damage, lowest HP 6, 5 defeated enemies, 440 XP, 5 iron, 3 acquired weapons, exact mid-vault/exit disk resume, persistent caches and discovery on return visit, world audit true. Elapsed world clock 2.2417 hours with resident movement. Guardian with earned blade: 3.9667 seconds, 6 attacks, modes 1 and 3, zero damage to the scripted controller. Prior starter-sword route saw all three modes. This is input-driven mechanical evidence, not a human playtime/difficulty estimate.
- Expansion: 2681 checks, 1728 collision samples, 654 connected floor cells vs 233; full physical loop. Wings 54/54, secret 32/32, rumors 27/27, guardian 56/56, original two routes 45/45.

## Release gate

One full CI run on a new cumulative release branch. Add eleven existing cave suites to the full Windows workflow, each with separate APPDATA; retain the existing detached-cave suite, region/combat, progression, armory, lifecycle, economy, guild, save compatibility, mount and follow, exported executable verification and local updater/backup behavior. Retain 30-day-from-collapse/90-day fresh economy audit and all four 90-day village scenario jobs. Keep the pinned Godot, BUILD.json and SHA256SUMS provenance. No runtime, artwork, balancing, fixture, save schema, economy, installation or merge changes in this integration commit. No tests skipped or thresholds lowered. No duplicate targeted run on this branch.

Acceptance requires exact HEAD with all five jobs successful, nonexpired Windows artifact/manifest, owner updating the existing installed application after save backup and testing the full expansion (visual style, movement, hidden room, ownership, dialogue, combat, difficulty, performance, old saves). Automated tests do not establish human enjoyment or device performance. If a regression fails, diagnose before shipping; if owner requests changes, test the revised candidate before approval. Keep draft until explicit merge approval. Earlier draft #219 is superseded as the delivery candidate only; not merged or closed in this step. No work outside this release gate.
