extends SceneTree

const Scene = preload("res://labs/elevation/elevation_lab.tscn")
const Quality = preload("res://presentation/p8d_slice_quality.gd")
const DT := 1.0 / 60.0
const TIERS := ["low", "balanced", "full"]
const ROUTE: Array[Vector2] = [
	Vector2(218, 97), Vector2(411, 97), Vector2(411, 268),
	Vector2(218, 268), Vector2(218, 97),
]

var lab: Node2D
var route_index := 0
var frames := 0
var crossings := 0
var _last_floor := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var output := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):
			output = arg.trim_prefix("--output=")
	if output.is_empty() or DisplayServer.get_name() == "headless":
		push_error("Use a graphical display and supply --output=/absolute/directory")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(output)
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1280, 720)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	lab = Scene.instantiate()
	root.add_child(lab)
	lab.set_physics_process(false)
	var results: Array[Dictionary] = []
	for tier in [Quality.LOW, Quality.BALANCED, Quality.FULL]:
		lab._reset()
		lab.set_quality(tier)
		await physics_frame
		lab.course.place(lab.player, Vector2(218, 220), lab.course.LOW)
		lab.course.place(lab.combat.threats[0].actor, Vector2(257, 258), lab.course.LOW)
		lab.combat.test_enemy_motion = true
		lab.combat.test_enemy_attacks = true
		lab._update_status()
		for i in range(8):
			await RenderingServer.frame_post_draw
		if not await _capture(output.path_join(TIERS[tier] + ".png")):
			quit(1)
			return
		route_index = 0
		frames = 0
		crossings = 0
		_last_floor = lab.course.level(lab.player)
		lab.player.test_no_death = true
		physics_frame.connect(_step)
		await create_timer(1.2).timeout
		var start_physics := frames
		var start_crossings := crossings
		var samples: Array[float] = []
		var draw_calls: Array[int] = []
		var last := Time.get_ticks_usec()
		var began := last
		while Time.get_ticks_usec() - began < 8_000_000:
			await RenderingServer.frame_post_draw
			var now := Time.get_ticks_usec()
			samples.append(float(now - last) / 1000.0)
			draw_calls.append(int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
			last = now
		physics_frame.disconnect(_step)
		if crossings - start_crossings < 2:
			push_error("Benchmark failed to cross both passages")
			quit(1)
			return
		samples.sort()
		draw_calls.sort()
		results.append({
			"tier": TIERS[tier], "frames": samples.size(),
			"median_ms": samples[samples.size() / 2],
			"p95_ms": samples[ceili(0.95 * samples.size()) - 1],
			"fps": samples.size() / ((last - began) / 1_000_000.0),
			"median_draw_calls": draw_calls[draw_calls.size() / 2],
			"physics_frames": frames - start_physics,
			"crossings": crossings - start_crossings,
		})
		await physics_frame
		if tier == Quality.FULL:
			# Capture actual draw order with the player just in front of the east face
			# and one wolf standing beside the top of the stairs.
			lab._reset()
			await physics_frame
			lab.course.place(lab.player, Vector2(414, 161), lab.course.HIGH)
			lab.course.place(lab.combat.threats[0].actor, Vector2(478, 204), lab.course.LOW)
			lab.player.facing = Vector2.UP
			lab.player.queue_redraw()
			lab._update_status()
			if not await _capture(output.path_join("upper-stairs.png")):
				quit(1)
				return
	var evidence := {
		"godot": Engine.get_version_info().string, "os": OS.get_name(),
		"cpu": OS.get_processor_name(), "adapter": RenderingServer.get_video_adapter_name(),
		"renderer": RenderingServer.get_current_rendering_method(), "resolution": [1280, 720],
		"vsync": "disabled", "max_fps": Engine.max_fps, "results": results,
	}
	var file := FileAccess.open(output.path_join("performance.json"), FileAccess.WRITE)
	if file == null:
		quit(1)
		return
	file.store_string(JSON.stringify(evidence, "\t") + "\n")
	file.close()
	print("CARLOS_P9_ELEVATION_RENDER ", JSON.stringify(evidence))
	quit()


func _capture(path: String) -> bool:
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	return not image.is_empty() and image.save_png(path) == OK


func _step() -> void:
	var next: Vector2 = ROUTE[route_index]
	var offset: Vector2 = next - lab.player.global_position
	if offset.length() < 4.0:
		route_index = (route_index + 1) % ROUTE.size()
		offset = ROUTE[route_index] - lab.player.global_position
	lab.step_player(offset.normalized(), false, false, false, Vector2.ZERO, DT)
	lab._update_status()
	frames += 1
	var new_floor: int = lab.course.level(lab.player)
	if new_floor != _last_floor:
		crossings += 1
		_last_floor = new_floor