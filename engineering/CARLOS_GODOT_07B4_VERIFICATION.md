# GODOT-07B4 verification — original armory regression

Candidate `0bc62506f9d87a611a8da6d45c578d39150bc220`.

[CI 47629526769](https://github.com/daboolgame123-creator/Carlos-RPG/actions/runs/47629526769) passed the cave (70/70), save (86/86), cave combat (196/196), lifecycle (101/101), discovery (46/46), archer (45/45), and treasure (33/33) suites and the original combat suite. The original armory suite failed at one reported assertion: `authentic06AB reset core: combat`. The 06AB fixture predates the authorized 07B1 relocation of the existing cave goblin. Its core assertion compared against the old surface location without applying the existing migration.

The revised test compares every core section with the explicitly relocated expected snapshot, asserts the same monster identity, health and loot, and checks that the relocated actor is not rendered on the exterior. Its now-unloaded presentation is expected to be empty. Any other difference remains a failure, reported at the first differing field. Existing source-byte, progression, ownership and save round-trip assertions are unchanged. The new treasure and original runtime code are unchanged.

The cause is a static diagnosis supported by the previous successful 07B1 migration tests; the revised full CI must confirm it. Do not merge, begin the boss implementation, or install an intermediate build until this gate passes.
