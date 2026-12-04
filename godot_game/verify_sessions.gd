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
	game._open_session_menu()
	game.session_menu._new.pressed.emit()
	_expect(game.is_inside_tree() and game.session_menu._confirm_new, "unsaved active world was replaced without an explicit New confirmation")
	game._open_session_menu()
	game.player.position = Vector2(585, 235)
	game.clock.hours = 9.0
	game.economy.set_player_presence(game.player.position)
	game.economy.advance(9.0)
	game._update_context()
	_expect(game.economy.begin_player_work(&"mine", 9.0, true), "pending work fixture")
	var initial_ore: int = game.trade.player[&"iron_ore"]
	var saved: Dictionary = game.save_now()
	_expect(saved.ok and game._save_store.has_save(), "manual save failed: %s" % saved.get("error", ""))
	var read: Dictionary = game._save_store.read()
	_expect(read.ok, "manual save could not be read")
	var old_game: Node = game
	var result: Node = game._replace_session(&"resume", {})
	_expect(result == null and is_instance_valid(old_game) and old_game.is_inside_tree(), "bad save replaced the active session")
	game = game._replace_session(&"resume", read.state)
	_expect(game != null and game.load_result.ok, "Continue did not construct a valid replacement world")
	game._open_session_menu()
	_expect(game.player.position.distance_to(Vector2(585, 235)) < 0.01 and game.clock.hours == 9.0,
		"Continue lost player position or advanced closed-world time")
	_expect(not game.economy.player_job.is_empty() and game.trade.player[&"iron_ore"] == initial_ore,
		"restoring pending work already produced its reserved output")
	await _frames(15)
	_expect(game.clock.hours == 9.0, "paused resume caught up real elapsed time")
	game.clock.hours = 10.1
	game.economy.advance(10.1)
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
	_expect(newer.ok, "autosave invalid")
	game = game._replace_session(&"resume", newer.state)
	_expect(game != null and game.world_audit().valid and game.trade.player[&"iron_ore"] == initial_ore + 2,
		"autosave resume changed world assets")
	game._open_session_menu()
	game.persistence_enabled = false
	game.queue_free()
	await process_frame
	_exit_processes(slot + "-exit")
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
