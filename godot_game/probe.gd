extends Node

const WINDOW_SIZE := 300
const STALL_MS := 33.4
const MIB := 1048576.0

var _frames := PackedFloat64Array()
var _next_frame := 0
var _previous_draw := 0
var _changes := PackedFloat64Array()
var _logic_changes := PackedFloat64Array()
var _game: Node

func _ready() -> void:
	RenderingServer.frame_post_draw.connect(_frame_finished)

func configure(game: Node, arguments: PackedStringArray) -> void:
	_game = game
	if "--verify" in arguments:
		_run_verification.call_deferred()
	elif "--benchmark" in arguments:
		_benchmark.call_deferred(arguments)

func _run_verification() -> void:
	var test: Node = load("res://verification.gd").new()
	add_child(test)
	await test.run(_game)

func _frame_finished() -> void:
	var now := Time.get_ticks_usec()
	if _previous_draw > 0:
		var elapsed := (now - _previous_draw) / 1000.0
		if _frames.size() < WINDOW_SIZE:
			_frames.append(elapsed)
		else:
			_frames[_next_frame] = elapsed
			_next_frame = (_next_frame + 1) % WINDOW_SIZE
	_previous_draw = now

func performance_text() -> String:
	var values := _summary(_frames)
	if values.is_empty():
		return "قياس الإطارات…"
	var text := "%.1f FPS  |  P95 %.1f ms  |  >33.4 ms: %d" % [
		values.fps, values.p95_ms, values.stalls]
	var memory := OS.get_static_memory_usage()
	if memory > 0:
		text += "\nGodot %.1f MiB" % (memory / MIB)
	return text

func _summary(values: PackedFloat64Array) -> Dictionary:
	if values.is_empty():
		return {}
	var sorted := values.duplicate()
	sorted.sort()
	var total := 0.0
	var stalls := 0
	for value in values:
		total += value
		stalls += int(value > STALL_MS)
	return {
		"fps": snappedf(1000.0 * values.size() / total, 0.01),
		"p95_ms": snappedf(_percentile(sorted, 0.95), 0.01),
		"max_ms": snappedf(sorted[-1], 0.01),
		"stalls": stalls,
		"frames": values.size(),
		"duration_sec": snappedf(total / 1000.0, 0.001)
	}

func _percentile(sorted: PackedFloat64Array, percentile: float) -> float:
	return sorted[ceili(sorted.size() * percentile) - 1]

func _benchmark(arguments: PackedStringArray) -> void:
	if "--world-speed=4" in arguments:
		_game.clock.rate = 4
		_game.hud.show_speed(4)
	if "--benchmark-mounted" in arguments or "--benchmark-follow" in arguments:
		# Disposable benchmark only; preserve the existing world cash total.
		_game.player.position = Vector2(354, 274)
		_game.residents[&"salma"].unbind()
		_game.residents[&"salma"].position = Vector2(354, 274)
		_game.trade.player[&"copper"] += 4
		_game.trade.villages[&"oak"].merchant_copper -= 4
		if not _game.mount.buy():
			get_tree().quit(2)
			return
		_game.player.position = _game.mount.HOME + Vector2(-28, 0)
		if not _game.mount.toggle():
			get_tree().quit(2)
			return
		_game.player.position = _game.SPAWN
		_game.mount.sync()
		if "--benchmark-follow" in arguments:
			if not _game.mount.toggle():
				get_tree().quit(2)
				return
	if DisplayServer.get_name() == "headless":
		printerr("Benchmark requires rendered frames.")
		get_tree().quit(2)
		return
	await get_tree().create_timer(2.0).timeout
	var capture_path := ""
	for argument in arguments:
		if argument.begins_with("--capture="):
			capture_path = argument.trim_prefix("--capture=")
	if not capture_path.is_empty():
		await RenderingServer.frame_post_draw
		var error := get_viewport().get_texture().get_image().save_png(capture_path)
		if error != OK:
			printerr("Could not write screenshot: ", error)
	for attempt in range(18):
		var action := &"move_right" if attempt % 6 < 3 else &"move_left"
		await _sample_change(action, true)
		await get_tree().create_timer(0.13 + (attempt % 5) * 0.013).timeout
		await _sample_change(action, false)
		await get_tree().create_timer(0.08).timeout

	var timings := PackedFloat64Array()
	var spikes: Array[Dictionary] = []
	var previous := 0
	var start := Time.get_ticks_msec()
	var visited: Array[StringName] = []
	var tour := PackedVector2Array([
		Vector2(1800, 306), Vector2(2436, 306), Vector2(2436, -270), Vector2(1890, -270),
		Vector2(2436, -270), Vector2(2436, 306), Vector2(2036, 306), Vector2(2036, 684),
		Vector2(1990, 740), Vector2(2074, 808), Vector2(2150, 876), Vector2(2312, 908),
		Vector2(2466, 882), Vector2(2656, 882), Vector2(2656, 796), Vector2(2696, 711),
		Vector2(2656, 796), Vector2(2656, 882), Vector2(2466, 882), Vector2(2312, 908),
		Vector2(2150, 876), Vector2(2074, 808), Vector2(1990, 740), Vector2(2036, 684),
		Vector2(2036, 306), Vector2(354, 306)])
	var waypoint := 0
	var riding_trial := "--benchmark-mounted" in arguments
	var remount_after_combat := false
	var combat_sample := {"damage_taken": 0, "defeats": 0}
	if riding_trial or "--benchmark-follow" in arguments:
		_game.player.damaged.connect(func(amount: int) -> void:
			combat_sample.damage_taken += amount
			if _game.player.hp == 0: combat_sample.defeats += 1)
	Input.action_press(&"run")
	while Time.get_ticks_msec() - start < 64000:
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		if previous > 0:
			var frame_ms := (now - previous) / 1000.0
			timings.append(frame_ms)
			if frame_ms > STALL_MS and spikes.size() < 10:
				spikes.append({"ms": snappedf(frame_ms, 0.01), "position": str(_game.player.position), "region": _game.current_region})
		previous = now
		if _game.current_region not in visited:
			visited.append(_game.current_region)
		if waypoint < tour.size() and _game.player.position.distance_to(tour[waypoint]) < 5.0:
			waypoint += 1
		var offset: Vector2 = tour[waypoint] - _game.player.position if waypoint < tour.size() else Vector2.ZERO
		if riding_trial:
			var closest: Dictionary = {}
			var distance := 100.0
			for threat in _game.combat.all_threats():
				if is_instance_valid(threat.actor) and threat.actor.hp > 0:
					var candidate: float = threat.actor.position.distance_to(_game.player.position)
					if candidate < distance and not _game.combat._blocked(_game.player.position, threat.actor.position):
						distance = candidate
						closest = threat
			if not closest.is_empty() and distance < 65.0 and _game.player.mounted:
				if _game.mount.toggle(): remount_after_combat = true
			if remount_after_combat and not _game.player.mounted:
				if not closest.is_empty():
					offset = closest.actor.position - _game.player.position
					if offset.length() < 38.0:
						_game.combat.attack(offset.normalized())
						offset = Vector2.ZERO
				else:
					offset = _game.mount.state.position - _game.player.position
					if offset.length() <= _game.mount.REACH:
						offset = Vector2.ZERO
						if _game.mount.toggle(): remount_after_combat = false
		for action in [&"move_left", &"move_right", &"move_up", &"move_down"]:
			Input.action_release(action)
		if absf(offset.x) > 2.0:
			Input.action_press(&"move_right" if offset.x > 0.0 else &"move_left")
		if absf(offset.y) > 2.0:
			Input.action_press(&"move_down" if offset.y > 0.0 else &"move_up")
		for threat in _game.combat.threats:
			if not _game.player.mounted and is_instance_valid(threat.actor) and threat.actor.hp > 0 and _game.player.position.distance_to(threat.actor.position) < 39.0:
				_game.combat.attack((threat.actor.position - _game.player.position).normalized())
	for action in [&"run", &"move_left", &"move_right", &"move_up", &"move_down"]:
		Input.action_release(action)
	var crossed := visited.size() == 4
	var returned := waypoint == tour.size()
	_changes.sort()
	_logic_changes.sort()
	var result := _summary(timings)
	result["godot"] = Engine.get_version_info().string
	result["world_speed"] = _game.clock.rate
	result["mounted"] = _game.mount.state.mounted
	result["horse_mode"] = _game.mount.state.mode
	result["horse_distance"] = snappedf(_game.player.position.distance_to(_game.mount.state.position),0.01)
	result["horse_plan_max_ms"] = snappedf(_game.mount.plan_max_ms,0.001)
	result["horse_follow_max_ms"] = snappedf(_game.mount.follow_max_ms,0.001)
	result["horse_detour_max_ms"] = snappedf(_game.mount.detour_max_ms,0.001)
	result["horse_motion_max_ms"] = snappedf(_game.mount.motion_max_ms,0.001)
	result["horse_leg_max_ms"] = snappedf(_game.mount.leg_max_ms,0.001)
	result["horse_sync_max_ms"] = snappedf(_game.mount.sync_max_ms,0.001)
	result["horse_iterations_max"] = _game.mount.follow_iterations_max
	result["final_position"] = str(_game.player.position)
	result["final_health"] = _game.player.hp
	result["waypoint"] = waypoint
	result["combat_sample"] = combat_sample
	result["renderer"] = RenderingServer.get_current_rendering_method()
	result["adapter"] = RenderingServer.get_video_adapter_name()
	result["window"] = str(get_viewport().get_window().size)
	result["refresh_hz"] = DisplayServer.screen_get_refresh_rate()
	var static_memory := OS.get_static_memory_usage()
	if static_memory > 0:
		result["godot_static_mib"] = snappedf(static_memory / MIB, 0.01)
		result["godot_static_peak_mib"] = snappedf(OS.get_static_memory_peak_usage() / MIB, 0.01)
	result["motion_samples"] = _logic_changes.size()
	result["rendered_change_samples"] = _changes.size()
	result["crossed_regions"] = crossed
	result["returned_to_oak"] = returned
	result["visited_regions"] = visited
	result["regions_loaded_peak"] = _game.stream.max_loaded
	result["activation_max_ms"] = snappedf(_game.stream.activation_max_ms, 0.01)
	result["economy_tick_max_ms"] = snappedf(_game.economy_tick_max_usec / 1000.0, 0.001)
	result["economy_audit_valid"] = _game.world_audit().valid
	result["save_capture_max_ms"] = snappedf(_game.save_capture_max_usec / 1000.0, 0.001)
	result["autosaves_completed"] = _game.autosaves_completed
	result["caravan_journeys"] = _game.economy.caravans.values().map(func(model): return model.journeys)
	result["spikes"] = spikes
	if not _logic_changes.is_empty():
		result["motion_logic_p50_ms"] = snappedf(_percentile(_logic_changes, 0.5), 0.01)
		result["motion_logic_p95_ms"] = snappedf(_percentile(_logic_changes, 0.95), 0.01)
	if not _changes.is_empty():
		result["next_draw_p50_ms"] = snappedf(_percentile(_changes, 0.5), 0.01)
		result["next_draw_p95_ms"] = snappedf(_percentile(_changes, 0.95), 0.01)
	print("CARLOS_BENCHMARK ", JSON.stringify(result))
	var mount_ok: bool = "--benchmark-mounted" not in arguments or _game.mount.state.mounted
	var follow_ok: bool = "--benchmark-follow" not in arguments or (_game.mount.state.mode == &"follow" and _game.player.position.distance_to(_game.mount.state.position) <= 50.0)
	get_tree().quit(0 if crossed and returned and mount_ok and follow_ok and _changes.size() == 36 and _logic_changes.size() == 36 else 1)

func _sample_change(action: StringName, moving: bool) -> void:
	var timestamp := Time.get_ticks_usec()
	if moving:
		Input.action_press(action)
	else:
		Input.action_release(action)
	if _game.player.moving == moving:
		return
	await _game.player.motion_changed
	_logic_changes.append((Time.get_ticks_usec() - timestamp) / 1000.0)
	await RenderingServer.frame_post_draw
	_changes.append((Time.get_ticks_usec() - timestamp) / 1000.0)
