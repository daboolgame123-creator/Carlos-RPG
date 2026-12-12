# P8B2 environment sample — design and source record

This is a presentation overlay for the existing forest bridge and its approaches, not new terrain. Coordinates use the original forest scene (local x316–1407, y0–575). The prior x1090 edge was moved out of the focal view and replaced with a gradual material taper; old terrain returns only outside this bounded trial. All 56 tree and seven stone sprites use the centers of matching collision shapes already in `world/regions/forest.tscn`. No collision shape, bridge path, save record, habitat, encounter or terrain source image was modified. The ruins arch keeps the center aperture clear, with its supports above the two existing ruin blockers at (459.5, 412.5) and (540, 414.5); it is decorative, not a new entry or collision.

- Ground: `tools/bake_p8_bridge.py` reads the old forest PNG, baked bridge palettes, authored river boundaries and the render script's anchor list. It validates that every removed tree/stone has a matching existing footprint before doing the bake. Indexed output preserves single-world-pixel clusters. Soft painted shadow/contact, noisy color falloff, sparse sedge/gravel, and a subdued wet-fringe transition are computed once. The visible river continues to follow the original blocked channel.
- Water and canopy: existing shader paths, nearest filtering, no postprocessing and no new light sources. One mask contains ripples and fades them before shore/rail. One-pixel wind updates only visible covers plus pending fades. Shadows are part of the ground bitmap, not per-tree lights or polygons. Night uses the same two shadowless bridge lamps, existing forest day/night clock and same exposure. The upper occlusion treatment remains foot-anchored.
- Forest vegetation and rocks: the original project-only P8B atlas was retained outside the running asset tree as `Carlos-P8B-Source-Atlas.png`, SHA-256 `4fe98af2d87f357a531048d453447d379bfd5eda4c4f5f620db83d96bb93209d`, 1254×1254. The compressed game-ready oak, alder and stone sprites are byte-identical to P8B. See [P8B provenance](P8B_ART_SAMPLE_20261212.md).
- Masonry: project-generated P4C asset `godot_game/p4c/assets/arch.png` from pinned commit `df42f8f2f101bdf4ddeeaaca6ff5bc02378b94eb`, SHA-256 `6d36b95011168b11397daa5a71c520cfac68e8e2bb377d862085742dbc32c322`. Original 169×164 RGBA, resized to 140×109, weakly color-corrected to match the bridge stone and remounted using original ruin feet. [P4C sources, generation prompts and provenance limitations](https://github.com/daboolgame123-creator/Carlos-RPG/blob/df42f8f2f101bdf4ddeeaaca6ff5bc02378b94eb/godot_game/p4c/ASSET_PROVENANCE.md). No third-party license or exclusive-ownership claim is inferred from generation.

Rebuild outside the shipped game (`Pillow 12.1+` development-only; engine has no dependency):

```bash
git show df42f8f2f101bdf4ddeeaaca6ff5bc02378b94eb:godot_game/p4c/assets/arch.png > /tmp/p4c-ruins-arch.png
python tools/bake_p8_bridge.py --source-atlas /path/to/Carlos-P8B-Source-Atlas.png --ruins-source /tmp/p4c-ruins-arch.png
(cd godot_game/assets/p8_bridge && sha256sum -c SHA256SUMS.txt)
```

Only the ready-to-render derivatives and their Godot import settings are in the game directory. The bake method, original atlas and P4C master remain outside the export set. Visibility culling and file sizes are implementation facts, not evidence of frame rate on any target computer; native displayed verification is a separate review gate.
