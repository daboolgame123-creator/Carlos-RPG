---
name: carlos-motion-reference
description: Research and analyze real motion references for Carlos RPG creature locomotion, attacks and character animation.
---

# carlos-motion-reference

Read docs/DECISION_LOG.md, docs/ART_PRODUCTION_ROADMAP.md and docs/ART_DIRECTION.md at the task revision; resolve conflicts using the latest explicit owner decision. Inspect existing assets and code before changing them. Keep Godot 2D and Blender 3.6 compatible. Use the existing Carlos RPG - Art Production root, preserve sources, and do not merge or change gameplay without approval. No paid services or unreviewed external scripts. Report missing access honestly.

Prefer credible animal anatomy, real footage and published gait studies; record source URL, license or viewing-only status, camera and timestamps. Identify support sequence, contact, weight shift, body compression, strike and recovery. Distinguish observed motion from inferred depth; never call generated video measured mocap. Keep a small take ledger and selected reference. For wolves compare walk, trot and gallop rather than imposing a human gait. Use local or public viewing references first; do not download or redistribute restricted media. Record uncertainty when limbs are obscured. Provide timing in seconds and frame equivalents.

For each motion, annotate the support or airborne interval and the observed contact surface, with camera angle and sampling rate or source timestamp. Compare diagonal pairs in trot, the support sequence in walk and suspension in gallop. Translate these observations into a testable support schedule; distinguish measured sole vertices from inferred motion when a paw is hidden. The reference gait and its measured source timing describe the motion, while Godot's authoritative physics and damage events determine in-game contact. Treat recoil, stagger, and fictional falling timing as authored interpretations unless measured evidence exists.
