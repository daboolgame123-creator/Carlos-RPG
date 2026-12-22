---
name: carlos-material-production
description: Create or refine Blender materials, textures and pixel-rendered surfaces for Carlos RPG architecture and creatures.
---

# carlos-material-production

Read docs/DECISION_LOG.md, docs/ART_PRODUCTION_ROADMAP.md and docs/ART_DIRECTION.md at the task revision; resolve conflicts using the latest explicit owner decision. Inspect existing assets and code before changing them. Keep Godot 2D and Blender 3.6 compatible. Use the existing Carlos RPG - Art Production root, preserve sources, and do not merge or change gameplay without approval. No paid services or unreviewed external scripts. Report missing access honestly.

Preserve geometry for material-only work. Match approved reference and Style B semi-realistic art; prioritize silhouette and readable material clusters at gameplay scale. Use natural stone, wood, clay and fur variation rather than random noise. Check UV seams, texel density, color/data color spaces and normal orientation when relevant. Retopology or baking only when justified by deformation or render cost; preserve high-detail source. Compare high-resolution render with final pixel export to isolate material versus downsampling defects. Reuse current camera, lighting, transparency and shadow pipeline; R128 is provisional for characters, not buildings. Document licenses and test day/night in Godot.

For dark silhouettes at game zoom, compare the same pose, palette, lighting, sampler and background at day/night and at 0.68×, 1× and 2×. Isolate material, render and pixel-processing changes before editing the rig or texture set. Record the exact contrast adjustment and preserve the original editable material. WOLF-03's lower-silhouette lift improved some poses at 2×; leg separation remained limited at 0.68× at night. Keep that trade-off as a review observation rather than a universal palette rule.
