# Carlos Developer Lab — LAB-01 / WORLD-02C

10 December 2026 (Iraq). Development-only, no MCP, no paid server, no product changes, no merge. The first scope is rendering and streaming diagnostics in the real game scene. Video and active combat are later, separately measured lab scenarios.

## Run contract

- Source: `tools/carlos-lab/profile_wind.gd`, copied into the disposable Godot checkout by `.github/workflows/godot-world-02c-review.yml`. It is outside the shipped game.
- On the review branch, a push changing the workflow or this source triggers one Windows job with pinned Godot 4.7.2. Manual dispatch can be exposed after the workflow exists on the default branch; do not merge just to enable it.
- Fresh isolated session, no player saves, persistence disabled. Controlled checkpoint placement with frozen simulation is deliberately NOT a physical travel, active combat or human playtest.
- Six native viewport PNGs, five JPEG previews encoded in the job log (secret excluded from log previews), profile JSON, source/runner metadata, full verbose logs. Timing samples are taken before each capture, never during video encoding. Artifact retention: seven days.
- Read structured `CARLOS_WIND_VIEW`, `CARLOS_WIND_CYCLE`, `CARLOS_WIND_REVIEW` lines and decode `CARLOS_WIND_THUMB <label> <base64 JPEG>` directly for visual review. Full-resolution files remain in the run artifact. The artifact includes a spoiler; do not display it to the owner before playtest. Keep evidence private to the repository access policy; do not publish to public image hosts.
- Success requires six captures, eight completed separated region cycles, no recorded diagnostic errors and a non-headless renderer. A green run does not mean zero engine warnings, no leaks, human acceptance, or a target hardware FPS guarantee.

## Verified initial proof (before extraction into reusable source)

Source commit: `4bfb3d3fe84a299a57cc647031f4bb3e789d3253`, product baseline `46736276f817e88eba9d7c0bb5f2cb45a19580a2`. [Run 48424162948](https://github.com/daboolgame123-creator/Carlos-RPG/actions/runs/48424162948) succeeded; [artifact 16342723650](https://github.com/daboolgame123-creator/Carlos-RPG/actions/runs/48424162948/artifacts/16342723650), 717326 bytes, ZIP SHA256 536e95e8021d44e533197946fea73b9963fe314d6770acd9c996bceed2f21d0f. Five actual JPEG viewport previews were recovered and visually inspected through job logs; the sixth image is the private cache clue and intentionally not previewed.

Frozen simulation, software Microsoft Basic Render Driver via ANGLE. 60 presented frames per checkpoint, uncapped: oak baseline 115.64 FPS, main road 117.83, tower 116.34, lookout 116.70, eastern exit 117.65, private clue 109.02. p95 frame times 9.11–11.13 ms. Maximum observed region activation CPU time 1.67 ms (not total I/O or seam latency). No reported stalls in these short samples. Across eight repeated cycles, same-location node/object/resource counts remained constant (oak 480/3211/135, wind 434/3142/115); measured static bytes increased by 18472 and 18504 respectively from cycle 1 to 8. This does not prove absence or presence of a runtime leak. Exit verbose logs identify three leaked instances including a Node, one remaining script resource res://combat_audio.gd; investigate separately, not by speculative streaming rewrites.

Visual observations: roads and tower are readable, terrain shows greater depth than old village; east seam has abrupt texture/color and road-edge change; tall tower can partly overlap HUD at one checkpoint. Existing player sprite contrasts with the richer terrain style. Static screenshots did not establish live enemies, combat clarity, discoverability or subjective quality. Prior physical routes and encounters passed separately. Do not change terrain or combat before owner review merely to polish indefinitely.

## Next gate

Verify the reusable workflow on its own SHA. Then if useful, build LAB-02 with a short deterministic actual-input travel clip and active combat clip using a bounded capture budget, frame/video artifact and representative stills. Never measure FPS during movie recording. Real-device Windows playtest remains required for WORLD-02C. No new map, magic, armor, MCP or new production dependencies in this batch.
