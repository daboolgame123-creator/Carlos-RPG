# P8B2 | مصدر أصول اللاعب والذئب وطريقة إنتاجها

The P8B2 ranger and wolf are original presentation test materials only. The two
transparent 2172×724 source sheets were made for Carlos in this turn with the
built-in OpenAI image generator, without external artist, game, font, or image
references. No external asset license is asserted. They are not attributed as
hand drawn, not asserted CC0, and do not constitute an exclusive copyright
guarantee. Keep the sources with the project owner, outside the player package.

| Source master | SHA-256 | Runtime derivative |
|---|---|---|
| `hero-original.png` | `0a1698dbca395225d18b2bd82cba1cfe21f7be6ad7cfeb188d67a6b54487f287` | `ranger.png` |
| `wolf-original.png` | `91673138986cc81ae4b8f0e1c1c181eb6dc010a236bc0533bb3fffd963c6f050` | `wood-wolf.png` |

From repo root, with Pillow 13.0.0 and matching masters:

~~~sh
python tools/bake_p8b2_actors.py /path/to/hero-original.png /path/to/wolf-original.png
~~~

The authored deterministic recipe includes five isolated directional cells, crop
bounds fixed to the exact originals, 56×48 one-pixel cells, foot registration at
(28,43), alpha/quantization cleanup and mirrored diagonal/profile directions.
Animated walk and run feet are six discrete integer poses read from actual
movement distance. The inverse resampling of limbs avoids transparent holes
during leg motion. Player hand/weapon anchors follow the unchanged pose model;
the roll is drawn on the unchanged live joint progression. No clock, collision,
AI state, rescaling of the world, save field or attack definition is authored by
the baker. The wolf uses its already committed warning aim, windup, strike and
tail of strike; the design moves the form and accents the mane/muzzle without a
new floor cue. None of the source images is a recorded gameplay proof.

The runtime adapter gates appearance only through `use_bridge_figure`. The
world controller owns the sample lifetime and deliberate continuity across
the east edge; other forest wolves, other regions, NPCs and horses retain their
inherited drawing unless explicitly included by the small sample controller.

Local Godot 4.7.2 headless checks: `P8B2_ACTOR_PROOF` 56/56, including eight
held directions of both actual actors, walkthrough of gait frame indexes,
observed locked sword pose before/after opt-in, unchanged collider radius, roll
joint progression, and existing wolf warning/strike/recovery stage selection.
This did not prove visual readability, perceived animation quality or performance
on a real device. Use the integrated live recording for those reviewable parts.

## Source generation prompts

**Ranger**
Game asset, not an illustration. One source atlas: five views of the SAME unarmed brown-haired adult human ranger, slate-teal tunic, weathered brown hood folded behind neck, brown belt and boots, charcoal wool trousers. Natural proportions at about 6.5 heads, long legs, natural chest/shoulders, not chibi. 2d detailed medieval pixel art, restrained earth palette and light from upper left, actual visible clusters as if drawn at 30×39 px then nearest enlarged. Show five discrete full-body single stand poses, aligned in ONE ROW, in order camera-facing SOUTH, southeast angled, east profile, northeast angled away, north back, all top-down 3/4 camera 40 degrees. Feet centered beneath hips and all on baseline, fractional turn must be clear. Each sprite isolated with ample transparent gap and margin. No scenery, shadows, floor, weapon, labels, props, watermark. Truly transparent background. Exactly five subjects, same uniform colors and recognizable silhouette. Traditional low resolution game sprite texture with crisp pixels, not 3d painting, no outlines thicker than one native pixel. Focus on distinctive layered split cloak, strong directional shoulder and leg silhouette.

**Wood wolf**
Game asset source atlas: exactly five distinct views of the SAME natural slim grey-brown wolf standing alert, long muzzle, small ears, lean belly, proportionate elongated legs, grey-brown textured fur, cool underside and warm beige upper rim. Not cute, not giant-eyed, not geometric icon. Detailed 2D medieval pixel art, with crisp native pixel clusters as if 44×32 then nearest enlarged. Five standalone full-body sprites in ONE ROW in this order: southeast 3/4 side, east side profile, northeast 3/4 away, north away, south facing camera. Actual top-down 3/4 video game 40-degree camera, not isometric painting. Render all sprites of the same animal at the same scale, continuously consistent muted greys/light from upper left. Airy silhouettes, four legs and visible tail in side views. No scenery, words, shadows, base, objects, background or captions. Genuinely transparent background, generous margins between sprites. Finely textured pixel clusters but no antialias blur or gradients, adults' dark medieval forest game.
