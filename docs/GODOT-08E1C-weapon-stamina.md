# GODOT-08E1C — Weapon-specific stamina

08E1B was verified at 96961dc469dd71c34edcecab666e875d25f6ead5: 499 balance checks, 171 progression checks, full combat and Windows workflows green. The new batch addresses resource identity, not damage or monster HP.

| Family | Normal before | Normal candidate | Focus candidate |
| --- | ---: | ---: | ---: |
| Sword | 8 | 8 | 22 |
| Axe | 8 | 12 | 28 (was 22) |
| Bow | 8 | 8 | not implemented |
| Spear | 8 | 9 | not implemented |
| Dagger | 8 | 4 | not implemented |

Dagger is light and quick; axe is deliberate and heavy. The additional axe focus cost distinguishes the heavier existing guard-breaking strike from sword focus. Values are provisional tuning choices, not copied from another game. No new focused moves, weapons, or magic. The sword combo consumes the same 8 per actual normal commitment, including buffered follow-ups; guard, sprint, roll, regeneration, mana and all damage/timing stay unchanged.

A single resource cost contract supplies combat, sword combo, HUD affordability, equipment display and the balance diagnostic. Cost is paid once on commitment, not contact or resumption. No new save fields or retroactive charge. Prior partially committed actions retain the saved balance. Resource tests cover actual input for five families, insufficient stamina, repeated input, save/resume during the action, natural recovery, world audit and existing axe Q. Existing sword/guard/dodge tests retain their prior expectations. The new tests use isolated worlds, legacy axe/bow inventory fixtures, and real shop purchase for spear/dagger. Final tuning still needs human play. Stop before the magic stage pending owner design.

Reference approach: earlier 08E1 research on action RPG attack stamina and hits-to-kill. Compare cost per second and opportunity cost of remaining stamina for movement/defense; do not treat equal cost per strike as equal cost per playstyle.
