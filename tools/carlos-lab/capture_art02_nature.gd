extends SceneTree
## Run from a disposable project copy with APPDATA pointed to a scratch folder.
const GAME = preload("res://game.tscn")
const SITES := {
	"forest": [&"forest", Vector2(2098, 389)],
	"village": [&"oak", Vector2(377, 327)],
	"plateau": [&"wind", Vector2(548, -270)],
	"hollow": [&"hollow", Vector2(2428, 921)],
	"north": [&"forest", Vector2(2436, 90), &"willow", KEY_W, 123],
	"south": [&"forest", Vector2(2036, 499), &"hollow", KEY_S, 118],
	"cover": [&"forest", Vector2(1755, 133)],
	"grass": [&"oak", Vector2(394, 340)],
}
var game: Node
var out: String
var shots := {}
var measurements: Array[Dictionary] = []
var grass_models: Array[Dictionary] = []

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 4 or DisplayServer.get_name() == "headless" or not args[3].is_absolute_path():
		quit(2)
		return
	var mode := args[0]
	var label := args[1]
	var style := args[2]
	out = args[3]
	if not SITES.has(label) or DirAccess.make_dir_recursive_absolute(out) != OK:
		quit(3)
		return
	var site: Array = SITES[label]
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1280, 720)
	game = GAME.instantiate()
	game.boot_mode = &"fresh"
	game.persistence_enabled = false
	game.character_id = "art02-lab"
	root.add_child(game)
	current_scene = game
	if not game.stream.ensure_region(site[0]) or (site.size() > 2 and not game.stream.ensure_region(site[2])):
		quit(4)
		return
	game.player.position = site[1]
	game.player.reset_physics_interpolation()
	game._activate_player_camera()
	game._update_context(false)
	game.clock.hours = 11.0
	game._update_environment()
	game.hud._toast_card.hide()
	if mode == "perf":
		await _measure(style)
	elif site.size() > 2:
		await _cross(site)
	elif label == "cover":
		await _cover()
	elif label == "grass":
		await _grass_contact()
	else:
		for tier in range(3):
			game._set_slice_quality(tier)
			await _frames(32)
			await _shot("quality-%d" % tier)
	var report := {"site": label, "mode": mode, "style": style,
		"adapter": RenderingServer.get_video_adapter_name(),
		"driver": RenderingServer.get_current_rendering_driver_name(),
		"viewport": [root.size.x, root.size.y], "shots": shots, "samples": measurements}
	var file := FileAccess.open(out.path_join("result.json"), FileAccess.WRITE)
	if file == null:
		quit(5)
		return
	file.store_line(JSON.stringify(report))
	print("CARLOS_ART02_CAPTURE ", label, " ", mode, " ", style)
	game.queue_free()
	await process_frame
	quit()

func _cross(site: Array) -> void:
	game._set_slice_quality(2)
	await _frames(28)
	await _shot("01-approach")
	_key(site[3], true)
	for step in site[4]:
		await _frames(1)
		if step in [21, 41, 60, 81]:
			await _shot("walk-%03d" % step)
	_key(site[3], false)
	await _frames(12)
	await _shot("02-arrival")
	if game.stream.region_at(game.player.position).id != site[2]:
		push_error("Walk did not cross the region edge")

func _cover() -> void:
	var actor: Node2D
	for candidate in game._actors.get_children():
		if candidate is CharacterBody2D and candidate != game.player and candidate.visible:
			actor = candidate
			break
	if actor != null:
		actor.global_position = game.player.global_position + Vector2(14, -13)
		actor.reset_physics_interpolation()
		actor.set_physics_process(false)
	for hour in [11.0, 23.0]:
		game.clock.hours = hour
		game._update_environment()
		await _frames(30)
		await _shot("behind-%02d" % int(hour))
		_key(KEY_SPACE, true)
		await _frames(6)
		_key(KEY_SPACE, false)
		await _shot("attack-%02d" % int(hour))

func _grass_contact() -> void:
	await _frames(24)
	game.set_process(false)
	game.set_physics_process(false)
	var target := Vector2(400, 354)
	RenderingServer.global_shader_parameter_set(&"art02_breeze", Vector4(5.0, 2.0, -1000.0, -1000.0))
	await _shot("grass-away")
	RenderingServer.global_shader_parameter_set(&"art02_breeze", Vector4(5.0, 2.0, target.x, target.y))
	await _shot("grass-near")
	RenderingServer.global_shader_parameter_set(&"art02_breeze", Vector4(5.0, 0.0, target.x, target.y))
	await _shot("grass-low")

func _measure(style: String) -> void:
	Engine.max_fps = 0
	game.set_physics_process(false)
	if style == "cpu":
		for plants in game.get("_nature_art").values():
			var batch: MultiMeshInstance2D = plants.grass
			var transforms: Array[Transform2D] = []
			for i in batch.multimesh.instance_count:
				transforms.append(batch.multimesh.get_instance_transform_2d(i))
			batch.material = null
			grass_models.append({"node": batch, "base": transforms})
	var passes := [2, 2] if style == "cpu" else [0, 1, 2, 2, 1, 0]
	for tier in passes:
		game._set_slice_quality(tier)
		for i in 45:
			_advance_prototype()
			await RenderingServer.frame_post_draw
		var durations: Array[float] = []
		var calls: Array[float] = []
		var last := Time.get_ticks_usec()
		for i in 150:
			_advance_prototype()
			await RenderingServer.frame_post_draw
			var now := Time.get_ticks_usec()
			durations.append(float(now - last) / 1000.0)
			last = now
			calls.append(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		durations.sort()
		calls.sort()
		measurements.append({"tier": tier, "frames": 150, "p50_ms": durations[74],
			"p95_ms": durations[142], "max_ms": durations[-1], "draw_calls_p50": calls[74]})
	if style == "cpu":
		await _shot("cpu-lean")

func _advance_prototype() -> void:
	for item in grass_models:
		var node: MultiMeshInstance2D = item.node
		var time: float = game.get("_breeze_time")
		for i in item.base.size():
			var at: Transform2D = item.base[i]
			var world := node.to_global(at.origin)
			at.y.x = sin(time * 1.53 - world.dot(Vector2(0.011, 0.006))) * 0.16
			node.multimesh.set_instance_transform_2d(i, at)

func _frames(count: int) -> void:
	for i in count:
		await physics_frame
		await process_frame
		game.hud._toast_card.hide()

func _key(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = down
	Input.parse_input_event(event)

func _shot(label: String) -> void:
	await RenderingServer.frame_post_draw
	var path := out.path_join(label + ".png")
	var image := root.get_texture().get_image()
	if image.save_png(path) != OK:
		push_error("ART-02 capture failed: " + path)
		return
	var point: Vector2 = game.player.position
	shots[label] = {"position": [point.x, point.y], "region": game.stream.region_at(point).id,
		"sha256": FileAccess.get_sha256(path)}
