extends SceneTree
## Render the real world with repeatable input and isolated, unsaved starts.
## Fixed frame rate belongs to the capture command, not to this script.
const GAME = preload("res://game.tscn")
const COMBAT = preload("res://combat.gd")
const SCENES := {
	"village": [&"oak", Vector2(345, 306)],
	"bridge": [&"forest", Vector2(2244, 306)],
	"ruins": [&"forest", Vector2(2009, 408)],
	"wolf": [&"forest", Vector2(2549, 305)],
	"slime": [&"forest", Vector2(2700, 223)],
	"plateau": [&"wind", Vector2(415, -273)],
}
var game: Node
var output: String
var tick := 0
var evidence := {}

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var isolated := str(ProjectSettings.get_setting("application/config/custom_user_dir_name")).begins_with("CarlosRPG-P8R-QA-")
	if DisplayServer.get_name() == "headless" or not isolated or args.size() != 3 or not SCENES.has(args[0]) or not args[2].is_absolute_path():
		quit(2)
		return
	output = args[2]
	if DirAccess.make_dir_recursive_absolute(output) != OK:
		quit(3)
		return
	var sample: Array = SCENES[args[0]]
	game = GAME.instantiate()
	game.boot_mode = &"fresh"
	game.persistence_enabled = false
	game.character_id = "p8r-capture"
	root.add_child(game)
	current_scene = game
	if not game.stream.ensure_region(sample[0]):
		quit(4)
		return
	game.player.position = sample[1]
	game.player.velocity = Vector2.ZERO
	game.player.reset_physics_interpolation()
	game.clock.hours = 23.0 if args[1] == "night" else 11.0
	game._activate_player_camera()
	game._update_context(false)
	game._update_environment()
	game.hud._toast_card.hide()
	await frames(32)
	await shot("01-start")
	if args[0] in ["wolf", "slime"]:
		await encounter(StringName("wolf_road" if args[0] == "wolf" else "slime_spring"))
	elif args[0] != "ruins":
		await travel()
	else:
		await frames(48)
	var proof := FileAccess.open(output.path_join("capture.json"), FileAccess.WRITE)
	if proof == null:
		quit(5)
		return
	proof.store_line(JSON.stringify({"shots": evidence, "adapter": RenderingServer.get_video_adapter_name(),
		"joypads": Input.get_connected_joypads(), "frames": tick, "user_dir": OS.get_user_data_dir()}))
	print("P8R_CAPTURE ", args[0], " ", args[1], " frames=", tick)
	game.queue_free()
	await process_frame
	quit(0)

func travel() -> void:
	key(KEY_D, true)
	await frames(19)
	await shot("02-walk")
	key(KEY_SHIFT, true)
	await frames(17)
	await shot("03-run")
	key(KEY_SHIFT, false)
	key(KEY_V, true)
	await frames(5)
	await shot("04-roll")
	key(KEY_V, false)
	key(KEY_D, false)
	await frames(22)
	await shot("05-stand")

func encounter(id: StringName) -> void:
	var target: Dictionary = {}
	for threat in game.combat.threats:
		if threat.id == id:
			target = threat
			break
	if target.is_empty():
		return
	var previous := &""
	for i in 200:
		var actor: Node2D = target.actor
		if not is_instance_valid(actor): break
		var delta: Vector2 = actor.position - game.player.position
		var phase := COMBAT.ordinary_attack_phase(target)
		if phase in [&"windup", &"execution"] and phase != previous and not evidence.has(str(phase)):
			await shot(str(phase))
		previous = phase
		# Let the first cue and strike play through before responding.
		key(KEY_D, i < 30 and delta.x > 20.0)
		key(KEY_A, i < 30 and delta.x < -20.0)
		if i > 62 and i % 17 == 0 and target.hp > 0:
			click(actor.position)
		if target.hp <= 0:
			await shot("04-defeat")
			await frames(17)
			break
		await frames(1)
	key(KEY_D, false)
	key(KEY_A, false)
	await shot("05-settle")

func frames(count: int) -> void:
	for i in count:
		await physics_frame
		await process_frame
		tick += 1

func key(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = down
	Input.parse_input_event(event)

func click(world: Vector2) -> void:
	var event := InputEventMouseButton.new()
	event.position = game.get_canvas_transform() * (world + COMBAT.AIM_OFFSET)
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	Input.parse_input_event(event)
	event = event.duplicate()
	event.pressed = false
	Input.parse_input_event(event)

func shot(label: String) -> void:
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var file := output.path_join(label + ".png")
	if image.save_png(file) != OK:
		push_error("Capture failed: " + label)
		return
	var point: Vector2 = game.player.position
	evidence[label] = {"tick": tick, "point": [point.x, point.y], "hp": game.player.hp,
		"camera": [image.get_width(), image.get_height()], "sha256": FileAccess.get_sha256(file)}
