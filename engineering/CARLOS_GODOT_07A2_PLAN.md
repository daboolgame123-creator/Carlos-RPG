# GODOT-07A2 — نموذج كهف مستقل

Status: IMPLEMENTED_CANDIDATE / RUNTIME_AND_OWNER_ACCEPTANCE_PENDING.
Branch: feature/godot-07a-interior-prototype, based on reviewed but visually rejected 07A at d8ce69d9. Keep PR217 unmerged.

## Research before implementation
- [Marples, Gledhill, Carter (2020), I3D](https://doi.org/10.1145/3384382.3384527): 134 participants navigating virtual mazes; subtle lighting and auditory cues affected navigation and interacted with other cues. This supports testing lighting as a directional cue; it does not establish which palette our players prefer.
- [GDC 2018 expert roundtable](https://www.gamedeveloper.com/design/gdc-2018-level-design-workshop-an-expert-roundtable-q-a): contrast, recognizable landmarks and path surfaces; the Pig Eat Ball developer reports navigation feedback from a top-down 2D game.
- [Godot stable 2D lighting](https://docs.godotengine.org/en/stable/tutorials/2d/2d_lights_and_shadows.html): CanvasModulate sets ambient color; PointLight2D adds local textured light. Use cached radial texture, no dynamic shadows. Measure on the owner's machine.
- Owner's 07A playtest: exterior remains visible, and night and cave feel alike. Collision, save and combat functionally passed. These are qualitative owner observations, not general player preferences.

## Scope
A detached scene and spatial region at (8192,4096), with its own solid tile geometry, warm torches, cold crystal landmarks, fixed ambient lighting and camera limits. E at the existing stone arch enters; E at the illuminated inner gate exits; brief fade. Unload all surface terrain/views inside while the same world models, economy, guild and clock advance. Preserve all previous exterior encounters and resources: the old walk-in rock recess remains the surface antechamber; its guard is NOT copied or relocated. No new monsters, boss, loot, puzzles, or combat balancing in this visual prototype.

No extra save root/extension; existing coordinates encode the interior. Validate interior player positions separately; do not relax caravan, horse or resident coordinates. Old exterior saves retain their original state. Interior saves require the new reader; preserve old executable and saves before installing. An owned ridden horse is safely dismounted at its actual position before entry; following pauses in the surface location, not teleported. Exterior atlas shows the gate marker while inside. No new economic rules.

## Acceptance
Targeted tests for actual entry/exit, sole loaded region, camera bounds, day/night independence, collision and walking, horse position and follow restrictions, world clock/audit, disk save and restoration, legacy save parity and return on defeat. Usual CI stays enabled. This environment has no Godot executable; do not claim runtime, Windows graphics or performance verification until actual results. Owner must judge the visual distinction and readability before adding encounters. No merge or installation without approval.
