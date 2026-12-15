extends SceneTree

const GAME := preload("res://game.tscn")
const PREVIEW := preload("res://world_authoring/forest_bridge_test.tscn")
const AREA := preload("res://world_authoring/forest_bridge_test.gd")
const PATCH := "res://world/owner/forest_bridge_east.tscn"
const START := Vector2(2648, 465)
const SENTINELS := [
	"user://saves/world.carlos",
	"user://saves/world.backup.carlos",
	"user://saves/characters/1234567890abcdef1234567890abcdef/world.carlos",
	"user://slice-graphics.cfg",
	"user://controller.cfg",
]
var _checks := 0
var _errors: Array[String] = []
var _warnings := PackedStringArray()

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty() or not args[0].is_absolute_path() or DirAccess.make_dir_recursive_absolute(args[0]) != OK:
		quit(2)
		return
	var source_hash := FileAccess.get_sha256(PATCH)
	var minimum := 20
	if "--render" in args:
		minimum = 3
		await _render(args[0])
	elif "--owner-copy" in args:
		minimum = 4
		await _owner_scenario()
	else:
		await _verify()
	_expect(not source_hash.is_empty() and FileAccess.get_sha256(PATCH) == source_hash, "owner scene bytes preserved")
	await process_frame
	var report := {"checks": _checks, "errors": _errors, "editor_warnings": _warnings, "owner_sha256": source_hash}
	var file := FileAccess.open(args[0].path_join("result.json"), FileAccess.WRITE)
	if file != null:
		file.store_line(JSON.stringify(report))
	print("CARLOS_P8_WORLD_PREVIEW ", JSON.stringify(report))
	call_deferred("quit", 0 if file != null and _checks >= minimum and _errors.is_empty() else 1)

func _verify() -> void:
	var scene := load(PATCH) as PackedScene
	var patch = scene.instantiate()
	var rock: Node2D = patch.get_node("Props/Rock")
	var previous := rock.position
	_expect(patch._get_configuration_warnings().is_empty() and patch.is_valid(), "committed patch is valid")
	rock.position = Vector2(patch.editable_bounds.position.x + 1, patch.editable_bounds.get_center().y)
	var warned: PackedStringArray = patch._get_configuration_warnings()
	_expect(warned.size() == 1 and warned[0].contains("Rock"), "warning identifies the offending collider")
	_expect(patch.editable_bounds.has_point(rock.position) and not patch.is_valid() and patch.footprints().is_empty(),
		"actual footprint, including corners, is checked even with anchor inside")
	_expect(patch._inspect_geometry().outside.size() == 1, "editor receives the offending footprint for red outline")
	rock.position = previous
	_expect(patch._get_configuration_warnings().is_empty() and patch.footprints().size() == 3, "moving back clears the warning")
	patch.get_node("EditorReference/BakedGround").position += Vector2(-624, -191)
	_expect(patch._get_configuration_warnings().size() == 1 and patch.is_valid(), "offset reference warns independently of runtime colliders")
	patch.free()

	var regular = GAME.instantiate()
	regular.force_boot_menu = true
	regular.persistence_enabled = false
	root.add_child(regular)
	_expect(ProjectSettings.get_setting("application/run/main_scene") == "res://game.tscn" and regular.session_menu.is_open(),
		"main scene keeps the ordinary launch menu")
	_expect(regular.player.position == Vector2(306, 306) and regular.save_directory == "user://saves",
		"ordinary spawn and save path unaffected")
	regular.queue_free()
	await process_frame

	for path in SENTINELS:
		if FileAccess.file_exists(path):
			_expect(false, "fresh, dedicated user directory required: " + path)
			return
	for path in SENTINELS:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir()))
		var file := FileAccess.open(path, FileAccess.WRITE)
		if file == null:
			_expect(false, "could not prepare safe test sentinel")
			return
		file.store_string("P8-WORLD-01R isolation sentinel")
	var hashes := {}
	for path in SENTINELS:
		hashes[path] = FileAccess.get_sha256(path)

	var launch := PREVIEW.instantiate()
	root.add_child(launch)
	var game = _session(launch)
	_expect(game.player.position == START and game.current_region == &"forest" and game.session_started,
		"F6 scene starts immediately in the real forest")
	_expect(game._authored_patches.has(&"forest") and game._authored_patches[&"forest"].position == Vector2(1536, 0),
		"mounted patch retains its original world origin")
	_expect(game.hero_kit.enabled and game.combat.momentum.enabled and game._camera.is_current(),
		"preview uses the real player, combat and camera")
	_expect(game.save_directory == AREA.SAVE_DIRECTORY and not game._uses_profiles() and
		game.controller_settings_path == AREA.CONTROLLER_SETTINGS, "preview has separate save and controller paths")
	var hp: int = game.player.hp
	for frame in 90:
		await physics_frame
	_expect(game.player.hp == hp, "the live road encounter does not hit the player at the initial marker")
	Input.action_press(&"move_right")
	for frame in 12:
		await physics_frame
	Input.action_release(&"move_right")
	_expect(game.player.position.x > START.x + 5.0, "ordinary input moves the player in the preview")
	for frame in 12:
		await physics_frame
	game.set_physics_process(false)
	game.clock.set_process(false)
	var foot: Vector2 = game._authored_patches[&"forest"].get_node("Props/Fence").global_position
	_expect(game.combat._blocked(foot - Vector2(0, 17), foot + Vector2(0, 17)), "native combat sees placed terrain")
	var saved_hour: float = game.clock.hours
	game.clock.hours = 11.0
	game._update_environment()
	var daylight: Color = game._light.color
	game.clock.hours = 23.0
	game._update_environment()
	_expect(game._light.color.r < daylight.r, "real clock drives daytime and night lighting")
	game.clock.hours = 7.5
	game._update_environment()
	_expect(game._light.color.r < daylight.r and game.clock.daylight() == daylight, "native mist changes daylight in the preview")
	game.clock.hours = saved_hour
	game._update_environment()

	game.persistence_enabled = true
	game.test_persistence_override = true
	var saved_point: Vector2 = game.player.position
	var saved: Dictionary = game.save_now()
	_expect(saved.ok and FileAccess.file_exists(AREA.SAVE_DIRECTORY.path_join("world.carlos")),
		"normal save command writes into the preview directory: " + saved.get("error", ""))
	var quality := InputEventKey.new()
	quality.physical_keycode = KEY_F7
	quality.keycode = KEY_F7
	quality.pressed = true
	var old_tier: int = game._slice_quality
	game._unhandled_input(quality)
	_expect(game._slice_quality != old_tier, "preview supports live quality switching")
	game._session_action(&"continue")
	game = _session(launch)
	_expect(game != null and game.load_result.ok and game.player.position.is_equal_approx(saved_point)
		and game.save_directory == AREA.SAVE_DIRECTORY, "resume reads the isolated test save")
	game._session_action(&"new")
	game = _session(launch)
	_expect(game != null and game.player.position == START and game.hero_kit.enabled and game.save_directory == AREA.SAVE_DIRECTORY,
		"new session returns to the preview start and keeps its isolated save path")
	for path in SENTINELS:
		_expect(FileAccess.get_sha256(path) == hashes[path], "ordinary data unchanged: " + path)
	launch.queue_free()

func _owner_scenario() -> void:
	var scene := load(PATCH) as PackedScene
	var patch = scene.instantiate()
	_warnings = patch._get_configuration_warnings()
	var geometry: Dictionary = patch._inspect_geometry()
	_expect(geometry.outside.size() == 3 and not patch.is_valid(), "owner's three displaced footprints are detected")
	_expect(_warnings.size() == 4 and _warnings[-1].contains("624") and _warnings[-1].contains("191"),
		"owner's displaced terrain reference is detected")
	patch.free()
	var launch := PREVIEW.instantiate()
	root.add_child(launch)
	var game = _session(launch)
	_expect(game.player.position == START and game.session_started and game.current_region == &"forest",
		"the world starts at the true region even with an invalid layout")
	_expect(not game._authored_patches.has(&"forest"), "invalid placements are not mounted as live terrain")
	launch.queue_free()

func _render(out: String) -> void:
	if DisplayServer.get_name() == "headless":
		_expect(false, "render proof needs a display")
		return
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1280, 720)
	var launch := PREVIEW.instantiate()
	root.add_child(launch)
	var game = _session(launch)
	game.persistence_enabled = false
	_expect(game.player.position == START and game.current_region == &"forest", "render uses the F6 entry scene")
	for hour in [11.0, 23.0]:
		game.clock.hours = hour
		game._update_environment()
		game._update_context(false)
		for frame in 9:
			await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		_expect(image != null and image.save_png(out.path_join("preview-%02d.png" % int(hour))) == OK,
			"rendered preview at %02d:00" % int(hour))
	launch.queue_free()

func _session(launch: Node) -> Node:
	for node in launch.get_children():
		if node.has_method("save_now"):
			return node
	return null

func _expect(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_errors.append(message)
		printerr("P8-WORLD-01R: ", message)
