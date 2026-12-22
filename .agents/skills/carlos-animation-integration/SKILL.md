---
name: carlos-animation-integration
description: Integrate directional sprites and animation timing with existing Carlos RPG Godot movement, AI and combat.
---

# carlos-animation-integration

Read docs/DECISION_LOG.md, docs/ART_PRODUCTION_ROADMAP.md and docs/ART_DIRECTION.md at the task revision; resolve conflicts using the latest explicit owner decision. Inspect existing assets and code before changing them. Keep Godot 2D and Blender 3.6 compatible. Use the existing Carlos RPG - Art Production root, preserve sources, and do not merge or change gameplay without approval. No paid services or unreviewed external scripts. Report missing access honestly.

Inspect existing controller, animation selection, attack clocks, collision and save behavior. Gameplay owns movement and damage; visual root motion must not move actors twice. Advance locomotion phase from actual post-collision travel and measured stride; match support phase when changing gait or direction where possible. Precompute phase metadata, avoid per-frame searches. Bind visual contact to authoritative attack events, suppress canceled events and prevent duplicate damage. Test turns, blocked movement, stop/start, interruptions, death, save/load and real encounters. Preserve speeds, damage, cadence and collision; verify unchanged code or values with hashes and regressions. Do not introduce 3D runtime animation APIs for sprite playback.

Observe the authoritative physics tick at resolution of the hit, not a render-frame poll or a timer inferred from a clip. Record gameplay event tick/ID, HP delta, chosen visual frame and anchor; show the contact pose at the first available draw of that resolved event. Keep the presentation hook read-only with respect to gameplay. A launch, whiff, or interruption is not an additional damage event. Test cancellation before contact, one contact without duplicates, death from different prior states, and mismatch between render cadence and fixed physics. Derive gait phase from actual post-collision displacement. Report any presentation-only offset or cadence cap and compare projected drift separately from visible sprite quantization.
