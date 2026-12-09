extends SceneTree
# Carlos Developer Lab / LAB-01: isolated WORLD-02C diagnostic. No shipped gameplay changes or owner saves.
const Game = preload("res://game.tscn")
const OAK = Vector2(850, 307)
const WIND = Vector2(640, -411)
var world: Node
var folder := ""
var errors: Array[String] = []
var samples: Array[Dictionary] = []
var cycles: Array[Dictionary] = []

func _initialize() -> void: call_deferred("run")

func place(id: StringName, point: Vector2) -> bool:
	if not world.stream.ensure_region(id):
		errors.append("ensure " + str(id))
		return false
	world.player.position = point
	world.player.reset_physics_interpolation()
	for i in range(180):
		world.stream.update_position(point)
		var ready := true
		for wanted in world.stream._wanted:
			if not world.stream.loaded.has(wanted): ready = false
		if ready:
			world._update_context()
			world._update_environment()
			world._activate_player_camera()
			world.hud._toast_card.hide()
			for j in range(8): await RenderingServer.frame_post_draw
			return true
		await process_frame
	errors.append("settle " + str(id))
	return false

func monitors() -> Dictionary:
	return {"objects": Performance.get_monitor(Performance.OBJECT_COUNT),
		"nodes": Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
		"resources": Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT),
		"orphans": Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT),
		"static_bytes": Performance.get_monitor(Performance.MEMORY_STATIC),
		"loaded": str(world.stream.loaded.keys()), "activation_max_ms": world.stream.activation_max_ms}

func view(label: String, id: StringName, point: Vector2, thumbnail := true) -> void:
	if not await place(id, point): return
	var intervals := PackedFloat64Array()
	var draw_total := 0.0
	var last := Time.get_ticks_usec()
	for i in range(60):
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		intervals.append(float(now - last) / 1000.0)
		last = now
		draw_total += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
	var row: Dictionary = world.probe._summary(intervals)
	row["view"] = label
	row["draw_calls_mean"] = draw_total / 60.0
	row["monitors"] = monitors()
	samples.append(row)
	print("CARLOS_WIND_VIEW ", JSON.stringify(row))
	var shot := root.get_texture().get_image()
	if shot.save_png(folder.path_join(label + ".png")) != OK:
		errors.append("capture " + label)
	if thumbnail:
		shot.resize(640, 360, Image.INTERPOLATE_NEAREST)
		print("CARLOS_WIND_THUMB ", label, " ", Marshalls.raw_to_base64(shot.save_jpg_to_buffer(0.76)))

func run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="): folder = arg.trim_prefix("--output=")
	if folder.is_empty() or DisplayServer.get_name() == "headless":
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(folder)
	Engine.max_fps = 0
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1280, 720)
	world = Game.instantiate()
	world.boot_mode = &"fresh"
	world.persistence_enabled = false
	root.add_child(world)
	world.set_process(false)
	world.set_physics_process(false)
	world.clock.set_process(false)
	# Render the real game scene at controlled checkpoints. Fixture placement
	# is not a travel or live-combat benchmark.
	await view("01-oak-baseline", &"oak", OAK)
	await view("02-main-road", &"wind", Vector2(955, -210))
	await view("03-watchtower", &"wind", Vector2(510, -246))
	await view("04-lookout", &"wind", WIND)
	await view("05-east-exit", &"wind", Vector2(1506, -270))
	await view("06-private-clue", &"wind", Vector2(340, -266), false)
	# Repeat separated locations after warmup; compare same-location counts.
	# Resource caches may retain memory; do not treat every increase as a leak.
	for i in range(8):
		if not await place(&"oak", OAK): break
		if world.stream.loaded.has(&"wind"):
			errors.append("wind retained at separated oak checkpoint")
		var oak := monitors()
		if not await place(&"wind", WIND): break
		if world.stream.loaded.has(&"oak"):
			errors.append("oak retained at separated wind checkpoint")
		var wind := monitors()
		var cycle := {"cycle": i + 1, "oak": oak, "wind": wind}
		cycles.append(cycle)
		print("CARLOS_WIND_CYCLE ", JSON.stringify(cycle))
	var result := {"samples": samples, "cycles": cycles, "errors": errors,
		"adapter": RenderingServer.get_video_adapter_name(),
		"method": "real game viewport, frozen simulation, controlled positions, repeated separated stream mounts, not human play or hardware FPS guarantee"}
	var file := FileAccess.open(folder.path_join("profile.json"), FileAccess.WRITE)
	if file == null: errors.append("profile file")
	else:
		file.store_string(JSON.stringify(result, "\t"))
		file.close()
	print("CARLOS_WIND_REVIEW ", JSON.stringify(result))
	world.free()
	world = null
	for i in range(4): await process_frame
	quit(0 if errors.is_empty() and cycles.size() == 8 and samples.size() == 6 else 1)
