# GODOT-07B3 — review of first targeted run

Source candidate: `2b6ffdb5b5108b0799538905b13aa36fbba11617`.

[CI 47627449358](https://github.com/daboolgame123-creator/Carlos-RPG/actions/runs/47627449358) failed in the new archer test: 30 of 32 checks passed. The cave (70), saves (86), original combat, cave combat (196), lifecycle (101), and discovery (46) passed. The archer test reported exactly "migration changed unrelated state" and "new source not conserved".

The existing successful five authentic 07B1 migration cases already checked unrelated sections, unchanged XP, loot, and the old surface actor removal. The new test additionally compared the relocated goblin's serialized presentation (pose) as if it were still loaded in the exterior. Its expected pose now explicitly reflects the unloaded actor and the full-state comparison reports the first difference. The other assertion assumed only one dormant source could activate per world tick. The expected source counter now derives from every independently observed generation transition, requires each to be 0 or 1, compares the full source bag, checks conservation, and repeats the same tick to detect duplicate creation. The new archer must still transition -1 to 0, with one actual loot reserve, without retroactive XP.

This change only adjusts verification and records the rationale. It does not change the game, relax runtime validation, remove resource checks, or claim the new expectations have passed. Re-run the same cumulative targeted CI before proceeding to rewards. No package or installation is requested until cave completion.
