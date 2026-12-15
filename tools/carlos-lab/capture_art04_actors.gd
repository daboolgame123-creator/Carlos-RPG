extends SceneTree
## Matched live-scene renders at the ART-03 canopy location. The pose
## matrix samples native presentation clocks with physics stopped.
const Game := preload("res://game.tscn")
const Sword := preload("res://sword_combo.gd")
const COVER_POINT := Vector2(1755, 133)
const WOLF_OFFSET := Vector2(14, -13)
const AIM := Vector2.LEFT
const FRAMES := 150
var world: Node
var wolf: CharacterBody2D
var output := ""
var frames := {}
var samples: Array[Dictionary] = []
var errors: Array[String] = []

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 2 or not args[1].is_absolute_path() or not args[0] in ["visual", "perf"] \
			or DisplayServer.get_name() == "headless" or OS.get_environment("CARLOS_ART04_TEST") != "1" \
			or DirAccess.dir_exists_absolute(ProjectSettings.globalize_path("user://saves")):
		quit(2)
		return
	output = args[1]
	if DirAccess.make_dir_recursive_absolute(output) != OK:
		quit(3)
		return
	world = Game.instantiate()
	world.boot_mode = &"fresh"
	world.persistence_enabled = false
	world.character_id = "art04-review"
	root.add_child(world)
	current_scene = world
	world.set_physics_process(false)
	world.clock.set_process(false)
	if not world.stream.ensure_region(&"forest"):
		quit(4)
		return
	for threat in world.combat.threats:
		if threat.id == &"wolf_road":
			wolf = threat.actor
			break
	if not is_instance_valid(wolf):
		quit(5)
		return
	world.player.set_physics_process(false)
	wolf.set_physics_process(false)
	world.player.face_aim(Vector2.RIGHT)
	wolf.face_aim(AIM)
	world.player.position = COVER_POINT
	wolf.position = COVER_POINT + WOLF_OFFSET
	world.player.reset_physics_interpolation()
	wolf.reset_physics_interpolation()
	world._activate_player_camera()
	world._update_context(false)
	world.hud._toast_card.hide()
	_set_hour(23.0)
	for frame in 35:
		await process_frame
	var region_art: Node2D = world._nature_art[&"forest"]
	var wolf_key := str(wolf.get_instance_id())
	var overlapping: Array = region_art.covers.filter(func(cover: Node2D) -> bool:
		return cover.slots.has(wolf_key))
	if overlapping.is_empty():
		errors.append("ART-03 fixture needs an active wolf canopy slot")
	# Confirm the wider/recentered slot can be used with unchanged foot order.
	var cover_data: Array[Dictionary] = []
	for cover in overlapping:
		var slot: Dictionary = cover.slots[wolf_key]
		var sample_point: Vector2 = cover.to_local(wolf.position + Vector2(-12, -18))
		cover_data.append({"tree":str(cover.position), "radius":slot.radius,
			"center_alpha":cover.alpha_at(slot.center), "head_alpha":cover.alpha_at(sample_point)})
	var original: Dictionary = world._snapshot.capture(world)
	for tier in [0, 1, 2]:
		world._set_slice_quality(tier)
		if world._snapshot.capture(world) != original:
			errors.append("quality affects the save snapshot")
	if args[0] == "perf":
		Engine.max_fps = 0
		for tier in [0, 1, 2, 2, 1, 0]:
			await _measure(tier)
	else:
		await _visual()
	var viewport := root.get_texture().get_image().get_size()
	var report := {"mode":args[0], "adapter":RenderingServer.get_video_adapter_name(),
		"driver":RenderingServer.get_current_rendering_driver_name(), "engine":Engine.get_version_info().string,
		"viewport":[viewport.x, viewport.y], "shots":frames, "samples":samples,
		"cover":cover_data, "errors":errors}
	var file := FileAccess.open(output.path_join("report.json"), FileAccess.WRITE)
	if file == null:
		quit(6)
		return
	file.store_line(JSON.stringify(report))
	file.close()
	print("CARLOS_ART04_PROBE ", JSON.stringify(report))
	world.free()
	quit(0 if errors.is_empty() else 1)

func _set_hour(hour: float) -> void:
	world.clock.hours = hour
	world._update_context(false)
	world._update_environment()
	world._update_p8_review_presentation(0.25)

func _pose(warning: float, swing: float, sword_progress: float) -> void:
	wolf.show_warning(warning, 0.28, AIM)
	wolf.attack_facing = AIM
	wolf.swing = swing
	wolf.queue_redraw()
	world.player.set_sword_combo_presentation(1, sword_progress, Vector2.RIGHT)

func _visual() -> void:
	var contact: float = Sword.MOVES[0].contact
	for hour in [11.0, 23.0]:
		_set_hour(hour)
		world.player.set_sword_combo_presentation(0, 0.0, Vector2.ZERO)
		wolf.show_warning(0.0, 0.28, AIM)
		wolf.swing = 0.0
		wolf.queue_redraw()
		await _shot("idle-%02d" % int(hour))
		_pose(0.12, 0.0, contact * 0.5)
		await _shot("prepare-%02d" % int(hour))
		_pose(0.0, 0.24, contact)
		await _shot("strike-%02d" % int(hour))
		_pose(0.0, 0.08, contact + 0.27)
		await _shot("recover-%02d" % int(hour))

func _shot(label: String) -> void:
	for frame in 4:
		await process_frame
		await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var file := output.path_join(label + ".png")
	if image.is_empty() or image.save_png(file) != OK:
		errors.append("cannot capture " + label)
	else:
		frames[label] = FileAccess.get_sha256(file)

func _measure(tier: int) -> void:
	world._set_slice_quality(tier)
	var intervals: Array[float] = []
	var calls: Array[float] = []
	var last := Time.get_ticks_usec()
	for frame in range(-45, FRAMES):
		_pose(0.10, 0.0, 0.10) # Drawing work is identical on each profile.
		await RenderingServer.frame_post_draw
		var current := Time.get_ticks_usec()
		if frame >= 0:
			intervals.append(float(current - last) / 1000.0)
			calls.append(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		last = current
	intervals.sort()
	calls.sort()
	samples.append({"tier":tier, "frames":FRAMES, "p50_ms":intervals[74],
		"p95_ms":intervals[142], "draw_calls_p50":calls[74]})
