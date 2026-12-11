# Carlos RPG — P4C art proof

Standalone experiment scene using the repository's Godot/GDScript Actor, Combat, PlayerDodge, stamina, sword contact and hostile behavior implementations. The representative red raider is a visual skin over the existing goblin profile, not a new enemy design. No save writer, economy, main-game boot or personal character is instantiated.

## Run on Windows

From the repository root, with Godot 4.7.2 installed at the existing Carlos Tools path:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File godot_game/p4c/run.ps1 -ImportAssets
```

For a different engine location append `-Godot 'C:/path/Godot_v4.7.2-stable_win64_console.exe'`. Keep both the console launcher and its sibling engine executable available. The launcher copies them to ignored `.pixel-qa/p4c/engine`, enables a local portable editor directory, and isolates APPDATA/LOCALAPPDATA for the child process. It restores the calling environment afterwards. It does not replace the installed game.

WASD/arrows move, Shift runs, mouse aims, left click or Space attacks, and V or right click rolls. Tab switches A/B, N changes day/night, R resets the encounter, and Esc exits. A uses projected silhouettes and a painted pool around the gate lantern. B keeps the silhouettes and adds limited shadow-casting light. The lantern replaces the previous pond light. Both modes share geometry, hitboxes, attacks, detection, damage and resources. Day/night changes presentation within the proof.

Open `p4c/p4c.tscn` and use F6 to run this scene in the editor. The project's normal main scene is unchanged.

## Reproduce checks

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File godot_game/p4c/run.ps1 -Verify -Headless
powershell -NoProfile -ExecutionPolicy Bypass -File godot_game/p4c/capture_evidence.ps1 -OutputDirectory .pixel-qa/p4c/p4c2-final
powershell -NoProfile -ExecutionPolicy Bypass -File godot_game/p4c/regression.ps1
```

Run performance measurements without the regression runner or movie encoding running at the same time. The rendered verifier collects fixed-state A/B comparison, real GPU captures and integer-output pixel checks. The separate `verify_live.gd` measures running combat at the existing 60 FPS cap; invoke it with the same isolated engine and user directories used by the launcher. Outputs go under `.pixel-qa/p4c/evidence`.

After the launcher has prepared the isolated engine, `capture_evidence.ps1` runs rendered checks, live performance and Movie Maker sequentially, with process-memory sampling. It preserves unknown native exit codes as null on affected Windows PowerShell 5 hosts and requires engine completion markers and absence of script errors.

`record.gd` supplies 540 frames of scripted inputs to the playable runtime. For Movie Maker, pass `--fixed-fps 30 --write-movie C:/absolute/output/p4c.avi --script res://p4c/record.gd`. The 18-second video covers a walk behind an oak, a run through the gate, the reverse walk at night, and combat with a roll. Cuts fall at 0, 4, 8, and 12 seconds. Performance is measured separately in the realtime render loop.

See [asset sources and bake instructions](ASSET_PROVENANCE.md), the [first P4C report](../../docs/P4C_ART_PROOF_20261211.md), and the [P4C-2 owner review](../../docs/P4C_2_ART_CORRECTION_20261211.md).
