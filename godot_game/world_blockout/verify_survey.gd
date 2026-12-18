extends SceneTree

const Surface = preload("res://world_blockout/surface.tscn")
const Oak = preload("res://world_blockout/authoring/oak_patch.tscn")
const DELTA := 1.0 / 60.0
const FULL_SPEED := 3600.0

var world: Node2D
var plan: RefCounted
var failures: Array[String] = []
var checks := 0
var regions := {}
var distance := 0.0
var slowest_tick_ms := 0.0
var tick_times: Array[float] = []
var stream_stalls := 0
var fast_frames := 0
var resident_peak := 0
var memory_peak := 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	if OS.get_environment("CARLOS_BLOCKOUT_TEST") != "1":
		push_error("Use CARLOS_BLOCKOUT_TEST=1 with disposable user data.")
		quit(2)
		return
	world = Surface.instantiate()
	root.add_child(world)
	world.set_physics_process(false)
	plan = world.stream.plan
	var oak: Vector2 = plan.site_position("oak")
	await _prepare_at(oak)
	_check(plan.bounds.size == Vector2(75000, 75000) and plan.sites.size() == 149, "approved extent and inventory")
	_check(not world.developer_mode and world.developer_multiplier() == 1.0, "ordinary startup")
	var start: Vector2 = world.player.position
	var vigor: float = world._stamina.state.stamina
	await physics_frame
	world.step(Vector2.RIGHT, false, DELTA)
	_check(absf(world.player.position.x - start.x - 108.0 * DELTA) < 0.01, "ordinary 108 unit walk")
	start = world.player.position
	await physics_frame
	world.step(Vector2.RIGHT, true, DELTA)
	_check(is_equal_approx(world.player.position.x - start.x, 180.0 * DELTA), "ordinary 180 unit sprint")
	_check(world._stamina.state.stamina < vigor, "ordinary sprint spends stamina")
	_check(world.save_checkpoint().ok, "ordinary checkpoint writes")
	var checkpoint: Vector2 = world.player.position
	var saved: Dictionary = world.store.read().state
	var stamina: float = world._stamina.state.stamina

	_key(KEY_M, true)
	_check(world._map.visible, "map opens with logical M")
	_key(KEY_ESCAPE, false)
	_check(not world._map.visible, "map closes with physical escape")
	await process_frame
	var button: Vector2 = world._map_button.get_global_transform_with_canvas() * (world._map_button.size * 0.5)
	_mouse(MOUSE_BUTTON_LEFT, button)
	_check(world._map.visible, "visible button opens atlas through viewport input")
	_check(not world.request_landing(Vector2(50000, 27000)), "ordinary mode denies map travel")
	var plot: Control = world._map._plot
	var plot_transform: Transform2D = plot.get_global_transform_with_canvas()
	var local := plot.size * 0.5
	var focus: Vector2 = world._map.plot_to_world(local)
	_mouse(MOUSE_BUTTON_WHEEL_UP, plot_transform * local)
	_check(world._map.map_zoom > 1.0 and world._map.plot_to_world(local).is_equal_approx(focus), "map wheel keeps cursor anchored")
	var drag_from: Vector2 = plot_transform * local
	_mouse_button(MOUSE_BUTTON_LEFT, true, drag_from)
	var motion := InputEventMouseMotion.new()
	motion.position = drag_from + Vector2(35, 20)
	motion.relative = Vector2(35, 20)
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(motion, true)
	_mouse_button(MOUSE_BUTTON_LEFT, false, motion.position)
	_check(world._map.plot_to_world(local).distance_to(focus) > 100, "map drag pans")
	world._map.reset_view()
	_check(world._map.map_zoom == 1.0 and world._map.plot_to_world(local).is_equal_approx(plan.bounds.get_center()), "map resets to world extent")
	_key(KEY_ESCAPE, false)
	world._diagnostics = true
	world._next_overlay_refresh_ms = 0
	world._refresh_ui()
	await process_frame
	_check(world._label.autowrap_mode == TextServer.AUTOWRAP_WORD_SMART
		and Rect2(Vector2.ZERO, root.get_visible_rect().size).encloses(world._hud.get_global_rect()),
		"Arabic diagnostics wrap within the game viewport")
	var wheel := Vector2(root.size) * Vector2(0.74, 0.65)
	for i in 24:
		_mouse(MOUSE_BUTTON_WHEEL_DOWN, wheel)
	_check(is_equal_approx(world.camera.target_zoom, 0.15), "camera reaches 15 percent")
	_check(world.camera.zoom.x > world.camera.target_zoom, "zoom target changes before view")
	for i in 120:
		world.camera._process(DELTA)
	_check(is_equal_approx(world.camera.zoom.x, 0.15), "camera settles at minimum")
	for i in 40:
		_mouse(MOUSE_BUTTON_WHEEL_UP, wheel)
	_check(is_equal_approx(world.camera.target_zoom, 2.50), "camera reaches 250 percent")
	_key(KEY_HOME, false)
	_check(is_equal_approx(world.camera.target_zoom, 0.68), "Home restores normal camera")
	_check(world.stream.loaded.size() <= 9, "camera zoom does not allocate colliders in distant tiles")
	var editable = Oak.instantiate()
	_check(editable.is_valid() and editable.footprints().size() == 6, "Oak patch uses validated authored instances")
	var editable_tree := editable.get_node("Props/TreeEast") as Node2D
	editable_tree.position += Vector2(55, 35)
	var moved_footprint: PackedVector2Array = editable.footprints()[1]
	_check(Geometry2D.is_point_in_polygon(editable_tree.position, moved_footprint),
		"moving a scene instance moves its collision footprint")
	editable_tree.position = Vector2(10000, 12)
	_check(not editable.is_valid(), "editor rejects footprints outside patch")
	editable.free()

	_key(KEY_F8, false)
	_check(not world.developer_mode, "editor stop key is available to Godot")
	await process_frame
	var developer_button: Vector2 = world._developer_button.get_global_transform_with_canvas() * (world._developer_button.size * 0.5)
	_mouse(MOUSE_BUTTON_LEFT, developer_button)
	_check(world.developer_mode, "visible developer button enables survey")
	for i in [0, 1, 2, 3]:
		_key(KEY_1 + i, false)
		_check(world.developer_multiplier() == [1.0, 5.0, 10.0, 20.0][i], "speed preset %d" % i)
	world.developer_speed_4 = 19.5
	_check(world.developer_multiplier() == 19.5, "survey preset is tunable independently")
	world.developer_speed_4 = 20.0
	_check(not world.save_checkpoint().ok and not world.interact(), "survey cannot save or record towers")
	_check(not world.request_landing(Vector2.INF), "nonfinite landing refused")
	_check(not world.request_landing(Vector2(2500, 26000)), "sea landing refused")
	_check(not world.request_landing(Vector2(42039, 38092)), "lake landing refused")
	_check(not world.request_landing(plan.gate), "closed gate footprint refuses landing")
	world._show_map(true)
	var prop: Vector2 = oak + Vector2(470, 180)
	_check(world.request_landing(prop), "static author collision checked after preparation")
	await _resolve_teleport()
	_check(world.player.position.is_equal_approx(checkpoint) and world._map.visible, "author footprint prevents teleport")
	var target := Vector2(46000, 50800)
	_mouse(MOUSE_BUTTON_LEFT, plot_transform * world._map.world_to_plot(target))
	await _resolve_teleport()
	_check(world.player.position.distance_to(target) < 2.0 and not world._map.visible, "map click lands through streamed physics")
	_check(world.stream.contains_loaded_point(world.player.position), "landed chunk remains mounted")
	await physics_frame
	world.step(Vector2.ZERO, false, DELTA)
	_check(not is_instance_valid(world.stream._oak_patch), "Oak authoring patch streams out")
	world._show_map(true)
	_check(world.request_landing(oak + Vector2(120, 0)), "valid pending request")
	world._show_map(false)
	await _resolve_teleport()
	_check(world.player.position.distance_to(target) < 2.0, "closing map cancels pending relocation")

	var mount_before: int = world.stream.mounted_count
	var evict_before: int = world.stream.evicted_count
	var memory_before := OS.get_static_memory_usage()
	var started := Time.get_ticks_usec()
	for id in ["west_east", "south", "east", "coast", "meadows"]:
		await _drive_path(id, plan.routes[id])
	for id in plan.secret_routes:
		await _drive_path(id, plan.secret_routes[id])
	await _drive_path("north", plan.routes.north.slice(1))
	var fast_ms := (Time.get_ticks_usec() - started) / 1000.0
	_check(regions.size() == 5, "maximum speed drives through five regions")
	_check(world.stream.mounted_count - mount_before > 100 and world.stream.evicted_count - evict_before > 100,
		"continuous high-speed movement loads and unloads")
	_check(resident_peak > 9 and resident_peak <= 13 and world.stream.max_builds_per_update <= 2,
		"speed-aware streaming expands beyond the ordinary window within budget")
	_check(stream_stalls == 0, "predictive streaming prevents travel pauses")
	_check(is_equal_approx(world._stamina.state.stamina, stamina), "maximum speed spends no stamina")

	var gate: Vector2 = plan.gate
	await _prepare_at(gate + Vector2.DOWN * 160.0)
	await _ram(Vector2.UP)
	var wall_side: float = world.player.position.y - plan.wall_y(world.player.position.x)
	_check(wall_side > 34.0 and world.player.get_slide_collision_count() > 0,
		"high-speed swept motion slides along the south side of the closed gate")
	var lake := Vector2(54868, 68487)
	await _prepare_at(lake + Vector2.RIGHT * 2060.0)
	await _ram(Vector2.LEFT)
	_check(world.player.position.x > lake.x + 1750.0, "high-speed swept motion blocks lake")
	var cliff := Vector2(53289, 22303)
	await _prepare_at(cliff + Vector2.LEFT * 790.0)
	await _ram(Vector2.RIGHT)
	_check(world.player.position.x < cliff.x - 625.0, "high-speed swept motion blocks cliff")

	_key(KEY_D, false, true)
	_check(not world.developer_mode and world.player.position.is_equal_approx(checkpoint), "survey restores ordinary position")
	_check(world.store.read().state == saved and world.towers.is_empty(), "survey leaves save and gate progress unchanged")
	await _prepare_at(checkpoint)
	await physics_frame
	var resumed: Vector2 = world.player.position
	world.step(Vector2.RIGHT, true, DELTA)
	_check(is_equal_approx(world.player.position.x - resumed.x, 180.0 * DELTA)
		and world._stamina.state.stamina < stamina, "ordinary sprint rules restored")

	tick_times.sort()
	var metrics := {"checks": checks, "errors": failures, "fast_frames": fast_frames,
		"fast_units": roundi(distance), "fast_wall_ms": fast_ms, "regions": regions.keys(),
		"active_tiles_peak": resident_peak, "max_builds": world.stream.max_builds_per_update,
		"loads": world.stream.mounted_count - mount_before, "unloads": world.stream.evicted_count - evict_before,
		"blocked_by_pending_tiles": stream_stalls, "max_tile_mount_ms": world.stream.activation_max_ms,
		"step_p95_ms": tick_times[floori((tick_times.size() - 1) * 0.95)] if not tick_times.is_empty() else -1.0,
		"step_max_ms": slowest_tick_ms, "memory_start_bytes": memory_before, "memory_peak_bytes": memory_peak}
	print("CARLOS_P9_SURVEY ", "PASS" if failures.is_empty() else "FAIL", " ", JSON.stringify(metrics))
	quit(0 if failures.is_empty() else 1)

func _key(code: int, logical: bool, developer_shortcut := false) -> void:
	var event := InputEventKey.new()
	event.ctrl_pressed = developer_shortcut
	event.alt_pressed = developer_shortcut
	if logical:
		event.keycode = code
	else:
		event.physical_keycode = code
	event.pressed = true
	root.push_input(event, true)
	event = event.duplicate()
	event.pressed = false
	root.push_input(event, true)

func _mouse(button: int, point: Vector2) -> void:
	_mouse_button(button, true, point)
	_mouse_button(button, false, point)

func _mouse_button(button: int, pressed: bool, point: Vector2) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.pressed = pressed
	event.position = point
	event.global_position = point
	root.push_input(event, true)

func _resolve_teleport() -> void:
	for i in 15:
		await physics_frame
		world.step(Vector2.ZERO, false, DELTA)
		if not world._landing.is_finite():
			return

func _prepare_at(at: Vector2) -> void:
	world._set_position(at)
	for i in 10:
		await physics_frame
		world.stream.update_position(at)
	await physics_frame

func _drive_path(id: String, path: PackedVector2Array) -> void:
	if path.size() < 2:
		_check(false, "nonempty path " + id)
		return
	await _prepare_at(path[0])
	for i in range(1, path.size()):
		var goal := path[i]
		var limit := ceili(path[i - 1].distance_to(goal) / (FULL_SPEED * DELTA)) + 10
		for tick in limit:
			await physics_frame
			var before: Vector2 = world.player.position
			var offset := goal - before
			if offset.length() < 1.0:
				break
			var started := Time.get_ticks_usec()
			world.step((offset / (FULL_SPEED * DELTA)).limit_length(), true, DELTA)
			var elapsed := (Time.get_ticks_usec() - started) / 1000.0
			tick_times.append(elapsed)
			slowest_tick_ms = maxf(slowest_tick_ms, elapsed)
			var traveled: float = before.distance_to(world.player.position)
			distance += traveled
			fast_frames += 1
			if traveled < 0.05 and not world.stream.motion_ready(before, before.move_toward(goal, FULL_SPEED * DELTA)):
				stream_stalls += 1
			resident_peak = maxi(resident_peak, world.stream.loaded.size())
			memory_peak = maxi(memory_peak, OS.get_static_memory_usage())
			regions[plan.region_at(world.player.position)] = true
		_check(world.player.position.distance_to(goal) < 1.5, "fast swept route %s/%s" % [id, i])

func _ram(direction: Vector2) -> void:
	for i in 10:
		await physics_frame
		world.step(direction, true, DELTA)

func _check(passed: bool, label: String) -> void:
	checks += 1
	if not passed:
		failures.append(label)
		print("CHECK FAILED: ", label)
