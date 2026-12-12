extends SceneTree
## Runs against both the published P8R tree and the ART-01 review tree.
const GAME = preload("res://game.tscn")
const SITES := {
	"bridge": [&"forest", Vector2(2210, 306), KEY_D, 152],
	"bend": [&"forest", Vector2(2214, 163), KEY_S, 46],
	"spring": [&"forest", Vector2(2697, 182), KEY_D, 37],
	"hollow": [&"hollow", Vector2(2352, 943), KEY_D, 55],
}
const HOURS := {"day": 11.0, "dusk": 18.5, "night": 23.0}
var game: Node
var output: String
var mode: String
var site: String
var profile: int
var style: String
var shots := {}
var samples: Array[Dictionary] = []

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var user_dir_name := str(ProjectSettings.get_setting("application/config/custom_user_dir_name"))
	if args.size() != 6 or DisplayServer.get_name() == "headless" or not user_dir_name.begins_with("CarlosRPG-ART01-QA-"):
		quit(2)
		return
	mode = args[0]
	site = args[1]
	profile = int(args[3])
	output = args[4]
	style = args[5]
	if not SITES.has(site) or not HOURS.has(args[2]) or not output.is_absolute_path() or not mode in ["capture", "perf"]:
		quit(2)
		return
	if DirAccess.make_dir_recursive_absolute(output) != OK:
		quit(3)
		return
	var route: Array = SITES[site]
	game = GAME.instantiate()
	game.boot_mode = &"fresh"
	game.persistence_enabled = false
	game.character_id = "art01-capture"
	root.add_child(game)
	current_scene = game
	if not game.stream.ensure_region(route[0]):
		quit(4)
		return
	game.player.position = route[1]
	game.player.velocity = Vector2.ZERO
	game.player.reset_physics_interpolation()
	game.clock.hours = HOURS[args[2]]
	game._activate_player_camera()
	game._update_context(false)
	game._update_environment()
	game.hud._toast_card.hide()
	game._set_slice_quality(profile)
	if style != "native":
		_set_prototype(game.stream.loaded[route[0]])
	if mode == "perf":
		Engine.max_fps = 0
		game.set_physics_process(false)
		await _measure(profile)
	else:
		await _frames(25)
		await _shot("01-approach")
		_key(route[2], true)
		var steps: int = route[3]
		var first_half := steps >> 1
		await _frames(first_half)
		await _shot("02-moving")
		await _frames(steps - first_half)
		_key(route[2], false)
		await _frames(15)
		await _shot("03-arrival")
		await _frames(112)
	var result := {
		"scene": site, "phase": args[2], "quality": profile, "style": style,
		"adapter": RenderingServer.get_video_adapter_name(), "driver": RenderingServer.get_current_rendering_driver_name(),
		"viewport": [root.size.x, root.size.y],
		"user_dir": OS.get_user_data_dir(), "shots": shots, "samples": samples,
	}
	var file := FileAccess.open(output.path_join("result.json"), FileAccess.WRITE)
	if file == null:
		quit(5)
		return
	file.store_line(JSON.stringify(result))
	print("ART01_WATER ", site, " ", style, " ", mode)
	game.queue_free()
	await process_frame
	quit()

func _measure(tier: int) -> void:
	var passes := [tier, tier, tier] if tier >= 0 else [0, 1, 2, 2, 1, 0]
	for quality in passes:
		game._set_slice_quality(quality)
		for i in 45:
			game._update_p8_review_presentation(1.0 / 60.0)
			await RenderingServer.frame_post_draw
		var last := Time.get_ticks_usec()
		var durations: Array[float] = []
		var calls: Array[float] = []
		for i in 150:
			game._update_p8_review_presentation(1.0 / 60.0)
			await RenderingServer.frame_post_draw
			var now := Time.get_ticks_usec()
			durations.append(float(now - last) / 1000.0)
			last = now
			calls.append(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		durations.sort()
		calls.sort()
		samples.append({"quality": quality, "frames": durations.size(), "p50_ms": durations[74],
			"p95_ms": durations[142], "worst_ms": durations[-1], "draw_calls_p50": calls[74]})

func _set_prototype(terrain: Node) -> void:
	var shader := load("res://art01_water_prototypes.gdshader") as Shader
	for node in terrain.find_children("WaterSurface*", "Sprite2D", true, false):
		var material := node.material as ShaderMaterial
		var flow_map: Texture2D = material.get_shader_parameter("flow_map")
		var moving_river: bool = material.get_shader_parameter("river")
		var origin: Vector2 = material.get_shader_parameter("ripple_origin")
		material.shader = shader
		material.set_shader_parameter("flow_map", flow_map)
		material.set_shader_parameter("river", moving_river)
		material.set_shader_parameter("ripple_origin", origin)
		material.set_shader_parameter("prototype", 0 if style == "strokes" else 1)

func _frames(count: int) -> void:
	for i in count:
		await physics_frame
		await process_frame
		# Omit the temporary discovery toast from matched art captures.
		game.hud._toast_card.hide()

func _key(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = down
	Input.parse_input_event(event)

func _shot(label: String) -> void:
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var path := output.path_join(label + ".png")
	if image.save_png(path) != OK:
		push_error("ART-01 capture failed: " + path)
		return
	var point: Vector2 = game.player.position
	shots[label] = {"position": [point.x, point.y], "sha256": FileAccess.get_sha256(path)}
