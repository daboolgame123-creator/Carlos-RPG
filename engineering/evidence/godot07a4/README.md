# GODOT-07A4 facade evidence

Exact base:8e8a8f9ebd245e9a7ed05082baa08ac7b8a4c6d5.
Branch:feature/godot-07a4-rock-facade. One agent; targeted checks only.

- `baseline-hollow.png`:original surface texture extracted from the exact base.
- `targeted/cave.json`:70 passing checks. Five former floor/crystal samples are
  replaced; four image strips outside the facade are byte-identical. Includes
  the07A3 E gates, movement rejection, atlas, horse, lighting and save scenarios.
- `regions.txt`:8098 collision samples and8 resident routes passed.
- `saves.txt`:86 existing save checks passed. `bake.txt`:generation output.
- `windows/`:eight actual viewport captures and a validated native save.
  `surface-gate.png` matches the viewpoint of the inherited07A3 comparison;
  `surface-facade.png` offsets the camera to show the full rock formation.
- `parity.json`:SHA256 comparison against the committed07A3 captures/save.
- `manifest.json`:hashes of evidence bytes; text outputs use canonical LF.

The old painter runs before the final opaque facade to preserve its collider
positions and the RNG stream used for the rest of the grove. Scene files are
unchanged. Only hollow.png changes among the four terrain textures. The old
surface floor/crystal overlay is removed; the existing gate drawing remains.

Reproduce with Godot4.7.2 and a disposable APPDATA directory:

```powershell
$env:APPDATA = Join-Path $env:TEMP 'carlos07a4-isolated'
& $GodotEditor --headless --fixed-fps 60 --path godot_game --script res://verify_cave.gd -- "--output=$PWD/cave-proof"
& $GodotEditor --headless --path godot_game --script res://world/verify_regions.gd
& $GodotEditor --headless --fixed-fps 60 --path godot_game --script res://verify_saves.gd
& $GodotEditor --path godot_game --script res://preview_cave_style.gd -- "--output=$PWD/cave-images"
```

Captures pause the isolated simulation; movement/E and compatibility are tested
separately with real collision. Windows uses the existing ANGLE fallback; the
final capture exits0 without script/runtime errors. First shader warmup exceeded
the initial15-second launcher wait; the capture completed and the final cached
pass was checked with a45-second limit. Sandboxed headless logs include the
certificate-store read error; tests need no network and exit0.
No owner save/install, long simulation or full regression was run.
