---
name: carlos-blender-animation
description: Rig, weight, animate or refine Carlos RPG characters and creatures in Blender for directional 2D sprite export.
---

# carlos-blender-animation

Read docs/DECISION_LOG.md, docs/ART_PRODUCTION_ROADMAP.md and docs/ART_DIRECTION.md at the task revision; resolve conflicts using the latest explicit owner decision. Inspect existing assets and code before changing them. Keep Godot 2D and Blender 3.6 compatible. Use the existing Carlos RPG - Art Production root, preserve sources, and do not merge or change gameplay without approval. No paid services or unreviewed external scripts. Report missing access honestly.

Inventory existing rig, Actions, constraints, weights, frame ranges and export settings; preserve approved clips. Test extreme poses and deformed mesh contact, not bones alone. For quadrupeds inspect all four paws, shoulder motion, spine, hips, jaw, tail and fur attachment. Block support, anticipation, impact and recovery before secondary motion. Record FPS, duration and contact times in seconds; distinguish loop endpoint from duplicated frame. Check normal playback after reopening. Preview side and diagonal at normal and slow speed before eight-direction export. Preserve fixed anchors and separate shadows; no runtime 3D skeleton required. Test fur intersections, volume loss, foot sliding and loop seams. Use Blender 3.6 Actions, not newer slot APIs.

For foot-contact checks, evaluate the mesh after armature and other relevant deform modifiers. Identify a repeatable group of sole vertices on each foot in rest space, and track those same vertex identities on the evaluated surface. Sample support intervals and transitions at a recorded rate, including between keys and around the loop seam. Use a shared ground plane, declared units, and comparable W02/W03 sampling; include signed height/penetration, horizontal drift during planted support, peak and P95. Remove the declared stride translation for an in-place comparison, and keep that result separate from projected engine slip. Track both favorable and unfavorable changes. Inspect fur and other body-ground intersections separately. Use the failed interval to focus the correction and re-render just the affected clips.
