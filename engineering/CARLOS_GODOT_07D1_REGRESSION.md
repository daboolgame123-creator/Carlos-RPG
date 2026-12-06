# GODOT-07D1 — first targeted regression

Base expansion commit `d46df5ebd8e7582ac05775137c5f7f33144be055`.
[CI 47646336513](https://github.com/daboolgame123-creator/Carlos-RPG/actions/runs/47646336513) stopped in the original combat suite: `terrain blocks spawn goblin_cave`.

Passed before the failure: 70/70 cave interior, 86/86 saves, 8098/8098 exterior terrain physics samples, 196/196 cave combat including the actual goblin actor in the normally streamed region. The independent old combat fixture manually instantiated terrain at TERRITORIES[region].position. Since 07D1 separated the cave scene origin (8192,4096) from expanded bounds (7936,3712), its fixture displaced the cave geometry by (-256,-384), unlike RegionStream. Correct only that test setup to use Cave.ORIGIN for the interior; no spawn, runtime geometry, collision query, assertion or acceptance threshold altered.

Static check of the committed Rect2i/rock data independently counted 233 old and 616 new floor cells (2.6438×); all sampled segments of the intended geometry-test loop have 8px wall clearance at 2px sampling intervals. This is a static model check, not Godot physics execution. New expansion suite and later cumulative checks did not execute in the failed run. Re-run the full targeted workflow before admitting content. No install or merge.
