extends SceneTree
## Windowed capture and benchmark. Invoke from project with --script and -- mode output [variant].

const LAB := preload("lab.tscn")
const SIZE := Vector2i(1024, 1024)
const ZOOMS := [0.68, 1.0]
const FRAME_COUNT := 180
const WARMUP := 45

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 2 or DisplayServer.get_name() == "headless" or not args[1].is_absolute_path():
		quit(2)
		return
	var mode := args[0]
	var output := args[1]
	if DirAccess.make_dir_recursive_absolute(output) != OK:
		quit(2)
		return
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1280, 720)
	root.position = Vector2i(0, 0)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	if mode == "bake":
		var one := await _render_ground(false)
		var four := await _render_ground(true)
		var displaced := await _render_ground(true, Vector2(36352, 37376))
		var same := one.get_data() == four.get_data() and four.get_data() == displaced.get_data()
		if not same or not _has_materials(one) or one.save_png(output.path_join("baked.png")) != OK:
			push_error("Ground pixels differ between one rectangle, four rectangles, or translated partition")
			quit(1)
			return
		print("HYBRID_RENDER_SEAM PASS ", SIZE, " single / split / translated")
		quit()
		return
	if args.size() != 3 or args[2] not in ["hybrid", "baked"] or mode not in ["capture", "bench"]:
		quit(2)
		return
	var style := args[2]
	var lab := LAB.instantiate()
	lab.pilot_enabled = false
	if style == "baked":
		lab.get_node("Ground/Hybrid").free()
		lab.baked_image = Image.load_from_file(output.path_join("baked.png"))
		if lab.baked_image == null or lab.baked_image.get_size() != SIZE:
			lab.free()
			quit(3)
			return
	root.add_child(lab)
	var report: Array[Dictionary] = []
	for is_night in [false, true]:
		lab.set_lighting(is_night)
		for zoom in ZOOMS:
			lab.camera.zoom = Vector2.ONE * zoom
			if mode == "capture":
				_prepare_frame(lab, 0)
				for frame in 8:
					await process_frame
				await RenderingServer.frame_post_draw
				var shot := "%s-%s-%03d.png" % [style, _phase(is_night), roundi(zoom * 100)]
				if root.get_texture().get_image().save_png(output.path_join(shot)) != OK:
					quit(4)
					return
			else:
				report.append(await _measure(lab, is_night, zoom))
	if mode == "bench":
		var result := {
			"variant": style, "adapter": RenderingServer.get_video_adapter_name(),
			"driver": RenderingServer.get_current_rendering_driver_name(),
			"godot": Engine.get_version_info().string, "viewport": [root.size.x, root.size.y],
			"vsync": DisplayServer.window_get_vsync_mode(), "frames_per_case": FRAME_COUNT,
			"terrain_texture_rgba8_bytes": 2 * 512 * 512 * 4 if style == "hybrid" else 1024 * 1024 * 4,
			"cases": report,
		}
		var file := FileAccess.open(output.path_join("bench-%s-%d.json" % [style, OS.get_process_id()]), FileAccess.WRITE)
		if file == null:
			quit(5)
			return
		file.store_string(JSON.stringify(result, "  "))
	print("HYBRID_EVIDENCE PASS ", mode, " ", style)
	lab.free()
	quit()

func _render_ground(split: bool, origin := Vector2.ZERO) -> Image:
	var patch_script: Script = load("res://world_authoring/hybrid_lab/ground_patch.gd")
	var view := SubViewport.new()
	view.size = SIZE
	view.world_2d = World2D.new()
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	var camera := Camera2D.new()
	camera.process_callback = Camera2D.CAMERA2D_PROCESS_PHYSICS
	camera.position = origin + Vector2(SIZE) * 0.5
	view.add_child(camera)
	var count := 2 if split else 1
	for y in count:
		for x in count:
			var patch := Node2D.new()
			patch.set_script(patch_script)
			patch.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			patch.patch_size = Vector2(SIZE) / count
			patch.field_origin = origin
			patch.position = origin + Vector2(x, y) * patch.patch_size
			view.add_child(patch)
	for frame in 3:
		await process_frame
	await RenderingServer.frame_post_draw
	var image := view.get_texture().get_image()
	view.free()
	return image

func _has_materials(image: Image) -> bool:
	if image.get_size() != SIZE:
		return false
	var grass := image.get_pixel(411, 394)
	var road := image.get_pixel(440, 538)
	var river := image.get_pixel(748, 300)
	return grass.g > grass.r and road.r > road.g and river.b > river.r


func _measure(lab: Node2D, is_night: bool, zoom: float) -> Dictionary:
	var intervals := PackedFloat64Array()
	var previous := 0
	var memory_start := 0
	var memory_peak := 0
	for frame in range(-WARMUP, FRAME_COUNT):
		await process_frame
		_prepare_frame(lab, frame)
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		if frame >= 0:
			intervals.append(float(now - previous) / 1000.0)
			var used := OS.get_static_memory_usage()
			if frame == 0:
				memory_start = used
			memory_peak = maxi(memory_peak, used)
		previous = now
	var total := 0.0
	for interval in intervals:
		total += interval
	var sorted := intervals.duplicate()
	sorted.sort()
	var texture_memory := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED)
	return {
		"light": _phase(is_night), "zoom": zoom, "fps": 1000.0 * intervals.size() / total,
		"mean_ms": total / intervals.size(), "p50_ms": sorted[intervals.size() >> 1],
		"p95_ms": sorted[ceili(intervals.size() * 0.95) - 1], "engine_bytes_start": memory_start,
		"engine_bytes_peak": memory_peak, "reported_texture_bytes": texture_memory if texture_memory > 0 else null,
		"frame_ms": Array(intervals),
	}

func _prepare_frame(lab: Node2D, frame: int) -> void:
	var phase := TAU * float(frame) / FRAME_COUNT
	lab.player.position = lab.START + Vector2(68.0 * sin(phase), 46.0 * (1.0 - cos(phase)))
	lab.player.reset_physics_interpolation()
	lab.aim_camera()
	lab.camera.force_update_scroll()
	lab.present(1.0 / 60.0)

func _phase(night: bool) -> String:
	return "night" if night else "day"
