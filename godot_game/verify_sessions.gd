extends SceneTree

var _errors: Array[String] = []
var _checks := 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var slot := "user://saves/tests/session-%d" % OS.get_process_id()
	var game = load("res://game.tscn").instantiate()
	game.force_boot_menu = true
	game.test_persistence_override = true
	game.save_directory = slot
	root.add_child(game)
	_expect(game.session_menu.is_open() and not game.session_started, "startup did not offer New/Continue")
	var hour: float = game.clock.hours
	await _frames(20)
	_expect(game.clock.hours == hour and game.player.position == game.SPAWN, "startup menu advanced the world")
	game = game._replace_session(&"fresh")
	_expect(game != null and game.session_started and not game.session_menu.is_open(), "new game failed")
	if game == null:
		_finish_checks()
		return
	await _camera_and_guild_walk(game)
	game._open_session_menu()
	game.session_menu._new.pressed.emit()
	_expect(game.is_inside_tree() and game.session_menu._confirm_new, "unsaved active world was replaced without an explicit New confirmation")
	game._open_session_menu()
	game.player.position = Vector2(585, 235)
	game.clock.hours = 9.0
	game.economy.set_player_presence(game.player.position)
	game.economy.advance(9.0)
	game.guild.advance(9.0)
	game.economic_recovery.advance(9.0)
	game._update_context()
	_expect(game.economy.begin_player_work(&"mine", 9.0, true), "pending work fixture")
	var initial_ore: int = game.trade.player[&"iron_ore"]
	var saved: Dictionary = game.save_now()
	_expect(saved.ok and game._save_store.has_save(), "manual save failed: %s" % saved.get("error", ""))
	var read: Dictionary = game._save_store.read()
	_expect(read.ok, "manual save could not be read: %s" % read.get("error", ""))
	if not saved.ok or not read.ok:
		_finish_checks()
		return
	var old_game: Node = game
	var result: Node = game._replace_session(&"resume", {})
	_expect(result == null and is_instance_valid(old_game) and old_game.is_inside_tree(), "bad save replaced the active session")
	game = game._replace_session(&"resume", read.state)
	_expect(game != null and game.load_result.ok, "Continue did not construct a valid replacement world")
	if game == null:
		_finish_checks()
		return
	_expect(root.get_camera_2d() == game._camera, "Continue lost the current player camera")
	game._open_session_menu()
	_expect(game.player.position.distance_to(Vector2(585, 235)) < 0.01 and game.clock.hours == 9.0,
		"Continue lost player position or advanced closed-world time")
	_expect(not game.economy.player_job.is_empty() and game.trade.player[&"iron_ore"] == initial_ore,
		"restoring pending work already produced its reserved output")
	await _frames(15)
	_expect(game.clock.hours == 9.0, "paused resume caught up real elapsed time")
	game.clock.hours = 10.1
	game.economy.advance(10.1)
	game.guild.advance(10.1)
	game.economic_recovery.advance(10.1)
	_expect(game.trade.player[&"iron_ore"] == initial_ore + 2 and game.economy.player_job.is_empty(),
		"restored job did not settle exactly once after its actual deadline")
	game.economy.advance(10.1)
	_expect(game.trade.player[&"iron_ore"] == initial_ore + 2 and game.world_audit().valid, "duplicate job completion after resume")
	game._resume_session()
	game._autosave_elapsed = game.AUTOSAVE_SECONDS
	for frame in range(300):
		await process_frame
		if game._last_save_result.get("ok", false) and game._save_thread == null and game._autosave_elapsed < 1.0:
			break
	game._finish_save()
	_expect(game._last_save_result.get("ok", false), "periodic background save did not finish")
	_expect(game._save_store.has_backup(), "second save did not preserve a verified backup")
	game._open_session_menu()
	var newer: Dictionary = game._save_store.read()
	_expect(newer.ok, "autosave invalid: %s" % newer.get("error", ""))
	if not newer.ok:
		_finish_checks()
		return
	game = game._replace_session(&"resume", newer.state)
	_expect(game != null and game.world_audit().valid and game.trade.player[&"iron_ore"] == initial_ore + 2,
		"autosave resume changed world assets")
	if game == null:
		_finish_checks()
		return
	_expect(root.get_camera_2d() == game._camera, "autosave Continue lost the current player camera")
	game._open_session_menu()
	game.persistence_enabled = false
	game.queue_free()
	await process_frame
	_exit_processes(slot + "-exit")
	_finish_checks()

func _camera_and_guild_walk(game) -> void:
	await _frames(2)
	_expect(root.get_camera_2d() == game._camera, "New lost the current player camera")
	var before: Vector2 = game._camera.get_screen_center_position()
	var start: Vector2 = game.player.position
	Input.action_press(&"move_right")
	Input.action_press(&"run")
	for frame in range(240):
		if game.player.position.x >= 797.0:
			break
		await physics_frame
	Input.action_release(&"move_right")
	Input.action_release(&"run")
	Input.action_press(&"move_up")
	for frame in range(60):
		if game.player.position.distance_to(Vector2(800, 254)) <= 24.0:
			break
		await physics_frame
	Input.action_release(&"move_up")
	await _frames(2)
	_expect(game.player.position.x - start.x > 400.0, "player did not walk along the road to the guild")
	_expect(root.get_camera_2d() == game._camera and game._camera.get_screen_center_position().x > before.x + 40.0,
		"active camera did not follow actual player movement")
	game._toggle_guild()
	_expect(game.guild_panel.is_open(), "guild board could not be opened after walking to the hall")
	game.guild_panel.close()
	for actor in game.guild_views._views.values():
		var label: Label = actor.get_node_or_null("Nameplate")
		_expect(label != null and absf(label.position.x + label.size.x * 0.5) < 0.1
			and absf(label.position.y + label.size.y + 34.0) < 0.1 and not label.is_layout_rtl(),
			"guild nameplate is not centered above its actor")

func _finish_checks() -> void:
	if _errors.is_empty():
		print("CARLOS_SESSIONS PASS checks=", _checks)
	else:
		for message in _errors:
			printerr(message)
	quit(0 if _errors.is_empty() else 1)

func _exit_processes(slot: String) -> void:
	for mode in ["write", "read"]:
		var output: Array = []
		var status := OS.execute(OS.get_executable_path(), PackedStringArray([
			"--headless", "--path", ProjectSettings.globalize_path("res://"),
			"--script", "res://session_exit_probe.gd", "--", "--case=" + mode, "--slot=" + slot]), output, true)
		_expect(status == 0, "normal-exit persistence subprocess %s failed: %s" % [mode, output])

func _frames(count: int) -> void:
	for frame in count:
		await process_frame

func _expect(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_errors.append(message)
