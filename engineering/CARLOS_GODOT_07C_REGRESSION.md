# GODOT-07C — authentic-save regression gate

Integration base: `78e4e16a5fdb374bf3dd3eb4b0afa4c305b4600f`, draft [PR #219](https://github.com/daboolgame123-creator/Carlos-RPG/pull/219).
Full [run 47633600115](https://github.com/daboolgame123-creator/Carlos-RPG/actions/runs/47633600115) failed at the progression suite, reporting exactly `06 reset05 core: combat`. Earlier steps passed: import/export, terrain, original combat, interior (70), cave combat (196), discovery (46), archer (46), treasure (33), guardian (42), both input-driven routes (45). The later full regressions, endurance and release validation did not execute, so no Windows release is approved.

The original 05 fixture predates the authorized 07B1 relocation of the same goblin from hollow to rock_cave. The progression suite compared the entire core to the pre-migration state. Inspection identified three further full-gate suites with the same outdated expectation: combat repairs, guild saves, village livelihood. They are preventive adjustments, not observed failures in this run.

Test-only helper `test_cave_migration_contract.gd` independently constructs the expected core from a deep copy: only the exact legacy goblin's location/region/home, transient attack fields and unloaded actor pose change; its identity, HP, loot and every other core field remain unchanged. For extensions it applies the already separately verified append-only roster and armory expectations. All original core comparisons remain, all original save fixtures remain untouched, all ownership, progression, guild, economic and disk roundtrip checks remain. Existing combat-repair presentation normalization is unchanged. No runtime code, thresholds, production migration or workflow gate changed.

The diagnosis remains subject to the next full CI. Do not claim successful release until all jobs pass. No merge or owner installation.
