extends "res://capture_art02_nature.gd"
## Stage both capture scripts in a disposable copy. Use a real GL window.
const MONSTER = preload("res://monster_actor.gd")
const VIEWS := {
	"village": [&"oak", Vector2(377, 327)],
	"forge": [&"oak", Vector2(928, 281)],
	"willow": [&"willow", Vector2(1962, -274)],
	"forest": [&"forest", Vector2(2098, 389)],
	"bridge": [&"forest", Vector2(2288, 306)],
	"tower": [&"wind", Vector2(496, -310)],
	"plateau": [&"wind", Vector2(548, -270)],
	"hollow": [&"hollow", Vector2(2428, 921)],
	"cave": [&"hollow", Vector2(2656, 905)],
	"west-edge": [&"oak", Vector2(22, 306)],
	"south-edge": [&"oak", Vector2(490, 554)],
	"notch-edge": [&"oak", Vector2(1472, 548)],
	"oak-forest": [&"oak", Vector2(1448, 306), &"forest", KEY_D, 124],
	"oak-wind": [&"oak", Vector2(700, 63), &"wind", KEY_W, 110],
	"wind-willow": [&"wind", Vector2(1450, -270), &"willow", KEY_D, 123],
	"willow-forest": [&"forest", Vector2(2436, 90), &"willow", KEY_W, 123],
	"forest-hollow": [&"forest", Vector2(2036, 499), &"hollow", KEY_S, 118],
	"canopy": [&"forest", Vector2(1755, 133)],
}
var canopy_kind := ""

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 4 or DisplayServer.get_name() == "headless" or not args[3].is_absolute_path():
		quit(2)
		return
	var mode := args[0]
	var label := args[1]
	var style := args[2]
	out = args[3]
	if not VIEWS.has(label) or DirAccess.make_dir_recursive_absolute(out) != OK:
		quit(3)
		return
	var site: Array = VIEWS[label]
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1280, 720)
	game = GAME.instantiate()
	game.boot_mode = &"fresh"
	game.persistence_enabled = false
	game.character_id = "art03-lab"
	root.add_child(game)
	current_scene = game
	if not game.stream.ensure_region(site[0]) or (site.size() > 2 and not game.stream.ensure_region(site[2])):
		quit(4)
		return
	game.player.position = site[1]
	game.player.reset_physics_interpolation()
	game._activate_player_camera()
	game._update_context(false)
	game.clock.set_process(false)
	game.clock.hours = 11.0
	game._update_environment()
	game.hud._toast_card.hide()
	game._set_slice_quality(2)
	if mode == "perf":
		await _measure(style)
	elif site.size() > 2:
		await _cross(site)
		if game.stream.region_at(game.player.position).id != site[2]:
			quit(6)
			return
	elif label == "canopy":
		await _cover()
	else:
		for hour in [11.0, 23.0]:
			game.clock.hours = hour
			game._update_environment()
			await _frames(32)
			await _shot("hour-%02d" % int(hour))
	var camera: Camera2D = game.get("_camera")
	var report := {
		"site": label, "mode": mode, "style": style, "godot": Engine.get_version_info().string,
		"viewport": [root.size.x, root.size.y], "adapter": RenderingServer.get_video_adapter_name(),
		"driver": RenderingServer.get_current_rendering_driver_name(),
		"camera_limits": [camera.limit_left, camera.limit_top, camera.limit_right, camera.limit_bottom],
		"camera_center": Array([camera.get_screen_center_position().x, camera.get_screen_center_position().y]),
		"canopy_kind": canopy_kind,
		"shots": shots, "samples": measurements,
	}
	var file := FileAccess.open(out.path_join("result.json"), FileAccess.WRITE)
	if file == null:
		quit(5)
		return
	file.store_line(JSON.stringify(report))
	print("CARLOS_ART03_CAPTURE ", label, " ", mode, " ", style)
	game.queue_free()
	await process_frame
	quit()

func _cover() -> void:
	var creature: CharacterBody2D
	for candidate in game._actors.get_children():
		if candidate.get_script() == MONSTER and candidate.visible and candidate.kind == &"wolf":
			creature = candidate
			break
	if creature == null:
		push_error("ART-03 canopy proof needs a live forest wolf")
		quit(7)
		return
	canopy_kind = str(creature.get("kind"))
	for hour in [11.0, 23.0]:
		creature.global_position = game.player.global_position + Vector2(14, -13)
		creature.reset_physics_interpolation()
		creature.velocity = Vector2.ZERO
		game.clock.hours = hour
		game._update_environment()
		await _frames(10)
		await _shot("behind-%02d" % int(hour))
		_key(KEY_SPACE, true)
		await _frames(6)
		_key(KEY_SPACE, false)
		await _shot("attack-%02d" % int(hour))
