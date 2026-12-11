# P4C asset provenance — 11 December 2026

## P4C-2 authored derivatives

`bake_p4c2.gd` is the editable source for `ground-day.png`, `ground-night.png`, and `key-poses.png`. The pass keeps the original source atlases below. It reduces their terrain material to low-amplitude texture and authors the flagstone threshold, shoreline, tuft placement, and separate day/night palettes. The runtime uses the baked terrain and draws only the ripples each frame.

The pose atlas uses two rows of seven 64×64 cells. Five cells capture lowering, tuck, turn, landing, and rising. The two remaining cells are hit-to-ground poses. Key points define shoulders, hips, knees, boots, hands, sword tip, and cloak hem per frame. The hero and raider share the pose layout and have separate cloth and mantle palettes. `actor_view.gd` maps these rows to the same physics clock and documents the per-frame foot anchors for the original walk and attack art. Foot anchoring, silhouettes, and the sword hand are inspected in native pixels and in the recorded encounter.

With the isolated engine prepared by `run.ps1`, bake from the repository root and reimport before running the scene:

```powershell
& .pixel-qa/p4c/engine/Godot_v4.7.2-stable_win64_console.exe --headless --path godot_game --script res://p4c/bake_p4c2.gd
```

The authored pass demonstrates repeatable terrain materials and a second actor skin through the same layout. A distinct rig, run cycle, and front/back combat sprite set still need their own authored poses and review. The moving-walk and attack source remains the generated sheet described below; using foot anchors does not correct all proportion drift within that sheet.

## Original P4C source atlases

All three source atlases were generated specifically for this experiment with the built-in OpenAI image generation tool. No marketplace packs, downloaded game art, named-artist references, extracted game sprites, third-party audio, or unknown-license assets were introduced. These are AI-generated project materials supplied to the owner; they are not represented as third-party CC0 assets, hand-painted production art, or proof of exclusive copyright. Keep this provenance and the prompts with future derivatives.

- `assets/source-atlas.png`: first generation; environment props and initial character studies; 1536×1024. Generation tool call: 48.7 seconds.
- `assets/source-animation.png`: second generation; 4×4 walk/attack layout for hero and representative hostile; actual output 1254×1254. Generation tool call: 52.2 seconds. Actual output dimensions are read by the baker; requested dimensions are not assumed.
- `assets/source-ground.png`: third generation; 2×2 grass/path/paving/water materials; actual output 1254×1254. Generation tool call: 46.6 seconds.

Timings are observed tool-call wall times, not artist labor estimates or guarantees for another asset. The second call demonstrates an additional asset set on the same style template, not a production-ready eight-direction animation pipeline. No manual cleanup time was measured. Clothes, faces and weapon positions still drift between generated frames.

`bake_assets.gd` performs deterministic engine import processing: source-cell extraction, alpha threshold 0.5, tight bounds for props, nearest resampling, 56×56 animation cells and 96×96 material cells. It does not repaint source content. Runtime pixels use nearest filtering and a 640×360 viewport. Ground texture data is baked once at scene creation. Separate trunk/pillar/rock colliders and shadow casters are authored in GDScript.

`surface_audio.gd` synthesizes original stone/grass steps and a preparation cue. Existing `combat_audio.gd` supplies the native hit sounds. No external sound recording is included. FFmpeg, if used to transcode the recording, is an evidence tool and is not a game dependency or game asset.

## Exact generation prompts

### Props and first character studies

Create a production sprite atlas PNG on TRANSPARENT background for an original medieval action RPG. Semi-realistic highly detailed pixel art, natural proportions, restrained natural colors, top down 3/4 camera (not isometric), crisp pixel clusters, light from upper left. Layout EXACTLY 3 columns x 2 rows equal cells with generous transparent margins; NO text labels, no UI, no ground plane, no cast shadows on ground. Each object must be fully isolated and fit inside its cell. Top left: one large mature oak with organic irregular foliage crown, twisting trunk visible below, rich olive and sage leaves. Top middle: weathered ancient stone ruined archway with broken ends, moss, carved ashlar blocks, natural scale and thickness, tall passable opening. Top right: cluster of three weathered grey limestone boulders with lichen. Bottom left: dense fern and wild grass clump with small ivory wildflowers. Bottom middle: ONE full body human medieval adventurer facing three-quarter right, natural adult proportions seven heads high, brown leather boots, teal blue tunic, dark trousers, weathered brown cloak, steel longsword held to right side, no helmet, neutral standing pose. Bottom right: ONE full body hostile human sized raider facing three-quarter left, natural seven heads proportions, rust red cloth over chainmail, leather boots, steel short sword, grim silhouette. Same coherent pixel art style throughout, intricate texture with clear forms. Objects unconnected, no overlapping between cells, transparent negative space, NOT a screenshot and NOT a concept painting. 1536x1024 canvas.

### Animation

Original game-ready animation sprite atlas, TRANSPARENT background, exact 1024x1024 pixels, EXACT 4 columns x 4 rows equal 256x256 cells, 16 isolated full-body sprites. Top-down 3/4 RPG camera looking down at 35 degrees, semi-realistic detailed pixel art natural adult proportions seven heads tall, crisp clustered pixels, muted natural palette. Each sprite same scale 180 pixels tall and feet baseline at 228 within its own cell, generous transparent margins, NO text NO shadow ground. HERO rows 1 and 2: same male adventurer brown shoulder length hair brown cloak TEAL BLUE tunic dark trousers brown boots steel longsword. Facing three-quarter right. Row1 four consecutive WALK CYCLE frames left leg forward, passing, right leg forward, passing. Row2 four SWORD ATTACK phases idle guard, strong overhead windup, forward sword cut with extended arm, recovery lowered blade. ENEMY rows3 and4: same human proportion raider RUST RED tunic over chainmail brown boots short sword, facing three-quarter LEFT. Row3 four consecutive WALK CYCLE frames left leg forward, passing, right leg forward, passing. Row4 four SWORD ATTACK phases idle guard, very clear pulled back overhead weapon anticipation with crouched knees, extended cut, recovery. Keep head/body proportions and clothing exactly consistent across each character's frames. Keep weapon inside every cell. No duplicate sprites within cells, no scene background, not concept art, usable modular animation frames.

### Ground materials

Game texture atlas, exact four equal quadrants in a square 1024x1024 image. Original highly detailed semi-realistic pixel art flat top-down ground materials, natural restrained desaturated olive palette, NO horizon NO trees NO architecture NO objects NO shadows NO UI NO text. Each quadrant is a seamless repeating square ground tile filling entire quadrant edge to edge. Top left: rich meadow grass, tiny varied olive and sage grass clusters, subtle dark soil gaps, several sparse tiny clover leaves, organic fine texture with gentle low contrast, no large directional features. Top right: worn earthy sandy footpath ground, scattered tiny grey limestone chips and gravel, muted warm grey brown, organic varied pebble clusters, low contrast. Bottom left: old weathered stone cobble pavement flat top-down, irregular fitted medieval pale limestone stones, moss in narrow crevices, subtle surface scratches and chips, no walls. Bottom right: shallow clear stream bed teal water over small pebbles, mild ripples. Crisp deliberate pixel clusters at game resolution, no photographic grain, coherent with medieval mossy ruins and oak forest, not vector.
