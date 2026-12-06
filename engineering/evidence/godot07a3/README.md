# GODOT-07A3 evidence

Exact base:35aac2a95ce340b011205fe7d5f5ccfe560ee4b9.
Branch:feature/godot-07a3-cave-style. One agent, targeted checks only.

- `targeted/cave.json`:60 checks passed; real character collision at both gates,
  E transitions, interior atlas and click/zoom, lighting, outside horse, world
  accounting, exact disk restoration and compatibility.
- `baseline/`:an archive of exact35aac2a9 ran the same capture helper under a
  separate APPDATA. `interior.carlos` is its authentic native save, subsequently
  restored byte-for-byte by the07A3 reader. Seven original screenshots.
- `final/`:seven corresponding07A3 screenshots and a validated native save.
  `preview.json` records positions, light colors and image-write results.
- `regions.txt`:8098 physics samples passed. `saves.txt`:86 existing save checks.
- `manifest.json`:SHA256 of the captured images, saves, JSON and logs.

Run with Godot4.7.2 and an isolated user directory:

```powershell
$env:APPDATA = Join-Path $PWD '.cave-07a3-user'
& $GodotEditor --headless --fixed-fps 60 --path godot_game --script res://verify_cave.gd -- "--output=$PWD/cave-proof"
& $GodotEditor --headless --path godot_game --script res://world/verify_regions.gd
& $GodotEditor --headless --fixed-fps 60 --path godot_game --script res://verify_saves.gd
& $GodotEditor --path godot_game --script res://preview_cave_style.gd -- "--output=$PWD/cave-images"
```

The screenshot helper pauses simulation and relocates only its isolated player;
it is a material comparison, not a travel/performance claim. Temporary discovery
toasts are hidden by the helper. The gameplay collision/E checks use real movement.
Windows captures run sequentially with separate user directories on IntelHD4000
ANGLE; final logs contain no runtime/script errors. Sandboxed headless startup
reports a certificate-store read error; these tests need no network and exit0.
No owner saves, installation, long simulations, or full regression runs were used.
CI uses only `godot-cave-targeted.yml`; the previous full workflow is unchanged
and does not match the07a3 branch name.
