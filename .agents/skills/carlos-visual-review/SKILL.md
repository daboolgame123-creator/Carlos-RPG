---
name: carlos-visual-review
description: Review Carlos RPG art, animation, VFX or scenes using controlled native Godot evidence and separate technical and artistic acceptance.
---

# carlos-visual-review

Read docs/DECISION_LOG.md, docs/ART_PRODUCTION_ROADMAP.md and docs/ART_DIRECTION.md at the task revision; resolve conflicts using the latest explicit owner decision. Inspect existing assets and code before changing them. Keep Godot 2D and Blender 3.6 compatible. Use the existing Carlos RPG - Art Production root, preserve sources, and do not merge or change gameplay without approval. No paid services or unreviewed external scripts. Report missing access honestly.

Compare baseline and candidate with identical camera, route, lighting and settings; use 0.68x, 1x, 2x and day/night. Review normal gameplay before slow-motion close-ups. Inspect actual captures, not just counters; stills cannot prove motion. Check contacts, seams, interruptions, silhouettes, Y-sort, anchors, shadows and readability as applicable. Use production code paths in isolated labs. Record hardware, renderer, resolution, quality, sample count, warmup, frame-time mean/P95 and visible workload; do not extrapolate studio FPS to the full world. Correct visible defects and recheck. Report source revision, comparison images/videos, limitations and owner acceptance separately.

Use two named benchmark lanes. In the draw-only lane count visible sprites and verify that the test copies do not run AI, collision or combat. In the gameplay lane report loaded actors, actors actually in the encounter, visible actors when measured, collisions and active logic. Match renderer, machine, resolution, zoom, lighting, scene, and scripted route across versions; record warmup, repeats, chronological frame times, mean and P95. Label shared texture residency and avoid assigning process memory to one atlas when both sets were loaded. Review a fixed night comparison at 0.68× and 2× alongside the higher-resolution source. Report failed checks and reproduce suspected inherited failures on an untouched baseline.
