# GODOT-07A cave presentation evidence

Base: approved merge3d3a2555cf9b8cbef4ad35176b7fff64a37b035d.
Branch: feature/godot-07a-cave-identity. One agent; no merge or owner installation.
Local status: VERIFIED. Final CI result must be read for the published commit.

- `headless/cave.json`:779 successful targeted checks, including physical travel,
  three disk saves/resumes with exact state parity and correct first-frame light,
  an authentic unchanged F2 save, exterior/wall cases, five times of day, smooth
  threshold, relocation recovery and streamed region reload.
- `windows/cave.json`:805 successful checks, eight real viewport screenshots,
  and667 rendered traversal frames with a live x4 world. Capture IO and warmup
  are excluded from timing. Preview writes only isolated test data.
- `regions.log`:8137 collision samples and8 resident routes, zero failures.
- `saves.log`:86 existing save checks passed.
- `bake.log`:regenerated scenes retain the presentation node. Four terrain PNG
  files are identical to base; existing collision data is unchanged.
- `manifest.json`:SHA256 of raw output files and screenshots. Report/README are
  excluded from the raw-output manifest.

Run with Godot4.7.2 and an isolated APPDATA directory:

```powershell
$env:APPDATA = Join-Path $PWD '.cave-test-user'
& $GodotEditor --headless --fixed-fps 60 --path godot_game --script res://verify_cave.gd -- "--output=$PWD/cave-proof"
# Optional short Windows rendering/capture pass; use a separate test APPDATA.
& $GodotEditor --path godot_game --script res://verify_cave.gd -- --preview "--output=$PWD/cave-windows"
```

Traversal fixtures remove the existing entrance goblin through actual damage,
keeping resource conservation and terrain collision enabled. This isolates the
presentation/path proof; it is not an added adventure or new combat claim.
The sandboxed headless logs include a certificate-store read error from Godot
startup; tests use no network and exit0. The Windows preview uses the existing
automatic ANGLE fallback, with no script/runtime errors.
No local30/90-day reruns; the normal unchanged CI suites remain enabled, with
the short cave test and `Carlos-07A-cave-proof` artifact added.
