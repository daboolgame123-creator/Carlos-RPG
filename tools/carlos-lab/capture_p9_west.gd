extends SceneTree

const Game := preload("res://game.tscn")
var output := ""
var bench_only := false
var production := false
var errors: Array[String] = []

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):
			output = arg.trim_prefix("--output=")
		elif arg == "--bench-only":
			bench_only = true
		elif arg == "--production":
			production = true
	if not output.is_absolute_path() or DirAccess.make_dir_recursive_absolute(output) != OK:
		quit(2)
		return
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(960, 540)
	Input.mouse_mode = Input.MOUSE_MODE_HIDDEN
	var game := Game.instantiate()
	game.boot_mode = &"fresh"
	game.character_id = "p9-west-capture"
	game.persistence_enabled = false
	root.add_child(game)
	game.clock.set_process(false)
	game.clock.hours = 9.5
	game.hud.hide()
	await process_frame
	var results: Array[Dictionary] = []
	for tier in 3:
		game._set_slice_quality(tier)
		results.append(await travel(game, tier, "oak-seam", Vector2(55, 306), 180))
		results.append(await travel(game, tier, "by-the-mill", Vector2(-444, 365), 120))
	if production:
		game.clock.hours = 21.0
		for tier in 3:
			game._set_slice_quality(tier)
			results.append(await travel(game, tier, "oak-seam-night", Vector2(55, 306), 180))
			results.append(await travel(game, tier, "by-the-mill-night", Vector2(-444, 365), 120))
	game.set_physics_process(false)
	if not bench_only:
		game._set_slice_quality(2)
		for hour: float in [9.7, 21.0]:
			game.clock.hours = hour
			game._update_environment()
			game.hud._toast_card.hide()
			game._aim.clear()
			for step in 650:
				game._west_life.advance(hour, game.clock.day, 1.0 / 60.0)
			var lighting := "day" if hour < 19.0 else "night"
			await picture(game, "overview-" + lighting, Vector2(-480, 288), 0.615)
			await picture(game, "mill-" + lighting, Vector2(-505, 375), 1.60)
			await picture(game, "glade-" + lighting, Vector2(-756, 139), 1.48)
			await picture(game, "oak-seam-" + lighting, Vector2(0, 303), 1.24)
			if production:
				await picture(game, "field-house-" + lighting, Vector2(-167, 145), 1.36)
				await picture(game, "meadow-path-" + lighting, Vector2(-580, 226), 1.38)
	var resolution: Vector2 = root.get_texture().get_size()
	var report := {"errors": errors, "movement": results, "graphics": RenderingServer.get_video_adapter_name(),
		"driver": RenderingServer.get_current_rendering_driver_name(), "viewport": [int(resolution.x), int(resolution.y)]}
	var evidence := FileAccess.open(output.path_join("moving-performance.json"), FileAccess.WRITE)
	evidence.store_line(JSON.stringify(report, "  "))
	evidence.close()
	print("CARLOS_P9_WEST_MEDIA ", JSON.stringify(report))
	game.player.position = Vector2(790, 306)
	game.stream.update_position(game.player.position)
	await frames(12)
	game.free()
	await process_frame
	quit(0 if errors.is_empty() else 1)

func pose(game: Node, point: Vector2, zoom: float) -> void:
	game.player.position = point
	game.player.velocity = Vector2.ZERO
	game.player.reset_physics_interpolation()
	game._camera.zoom = Vector2.ONE * zoom
	game._camera.reset_smoothing()
	game._camera.force_update_scroll()
	game._update_context(false)

func frames(count: int) -> void:
	for frame in count:
		await RenderingServer.frame_post_draw

func picture(game: Node, name: String, center: Vector2, zoom: float) -> void:
	pose(game, center, zoom)
	game.player.visible = name.begins_with("oak-seam")
	# Allow the running machinery, clock tint and camera interpolation to settle.
	await frames(12)
	if root.get_texture().get_image().save_png(output.path_join(name + ".png")) != OK:
		errors.append("Missing screenshot: " + name)

func travel(game: Node, tier: int, section: String, start: Vector2, frame_count: int) -> Dictionary:
	game.set_physics_process(false)
	pose(game, start, 1.0)
	game.stream.ensure_region(&"central_west")
	await frames(12)
	game.set_physics_process(true)
	var samples: Array[float] = []
	var last := Time.get_ticks_usec()
	var origin: Vector2 = game.player.position
	Input.action_press(&"move_left")
	for frame in frame_count:
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		samples.append((now - last) / 1000.0)
		last = now
	Input.action_release(&"move_left")
	var distance: float = origin.distance_to(game.player.position)
	if distance < 160.0 or (section == "oak-seam" and game.player.position.x >= 0):
		errors.append("Travel stalled on %s (quality %d, %.1f px)" % [section, tier, distance])
	samples.sort()
	return {"tier": tier, "section": section, "frames": samples.size(), "distance_px": snappedf(distance, 0.01),
		"p50_ms": samples[samples.size() / 2], "p95_ms": samples[ceili(samples.size() * 0.95) - 1],
		"peak_ms": samples[-1], "loaded_regions_peak": game.stream.max_loaded,
		"activation_peak_ms_since_start": game.stream.activation_max_ms}
