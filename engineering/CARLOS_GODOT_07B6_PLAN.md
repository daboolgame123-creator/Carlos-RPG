# GODOT-07B6 — قياس تجربة الكهف المتكاملة
Status: input-driven playtest implementation, results pending CI.

Base 58522437938b2409903205d5e4ddd9c3bdd832d2, [CI 47630826134](https://github.com/daboolgame123-creator/Carlos-RPG/actions/runs/47630826134) succeeded, guardian 42/42, armory 155/155, treasure 33/33, lifecycle 102/102, 8098 exterior physics samples.

## Evidence and methodology
- [A Comprehensive Model of Automated Evaluation of Difficulty in Platformer Games, ACM Games 2025](https://doi.org/10.1145/3705013): automated evaluation can help assess progression and difficulty; different genre from Carlos.
- [Dungeons & Replicants, IEEE CoG 2020](https://doi.org/10.1109/COG47356.2020.9231958): optimal or super-human agents are not representative of actual players; balancing requires human feedback. No claim that this deterministic fixture predicts satisfaction.
- [It might be balanced, but is it actually good? Rupp et al. 2024](https://arxiv.org/abs/2407.11396): human perception can differ from heuristic estimates. Retain one final owner playtest.

Test two real-time routes, same fresh 8HP character, no attribute/mastery spending or potions. Start fixture at the actual surface gate. All subsequent movement through ordinary input and physics; attacks and interactions use game's normal queued actions; earned blade equip uses existing combat/equipment contract. No teleporting, health reset, privileged damage, disabled combat, artificial time advancement, resource grant. Safe recovery uses existing elapsed game physics.

- Starter sword: goblin, inscription, guardian, exit, save/resume; 250 XP/2 ore expected.
- Earned blade: goblin, archer, chest, equip, inscription, guardian, exit, save/resume; 310 XP/3 ore expected.
- Capture per encounter time, accepted attack requests, warnings, damage and HP, end inventory and audit. Finite timeouts and explicit failures for stuck movement or defeat.
- Script can inspect threat state and choose inputs deterministically; it is a repeatable synthetic controller, not a human or visual playtest. A failure may be a route/controller error rather than an unfair encounter. Diagnose before changing gameplay. No stats changed in this commit.

Run cumulative targeted suites plus both routes. After reviewing results, tune only proven issues, then full Windows regression and endurance (including old-save compatibility, export and installer). Do not install intermediate candidates. The owner requested one installed-app update when the cave is ready; no manual ZIP or intermediate acceptance.
