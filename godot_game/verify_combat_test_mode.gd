extends SceneTree

const Game = preload("res://game.gd")
const PLAY = preload("res://world/oak_spring/play.tscn")
const ORIGIN := Vector2(3000, 3000)
const ROAD := Vector2(3500, 808)

var game: Game
var checks := 0
var failures: Array[String] = []
var metrics := {}


func _initialize() -> void:
	run.call_deferred()


func expect(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		push_error(label)


func frames(count: int) -> void:
	for i in count:
		await physics_frame
		await process_frame


func place(local: Vector2) -> void:
	game.player.position = ORIGIN + local
	game.player.velocity = Vector2.ZERO
	game.player.reset_physics_interpolation()


func walk(action: StringName, count: int) -> float:
	var start := game.player.position
	Input.action_press(action)
	await frames(count)
	Input.action_release(action)
	return game.player.position.distance_to(start)


func f10() -> void:
	var key := InputEventKey.new()
	key.physical_keycode = KEY_F10
	key.pressed = true
	game._input(key)


func sword_sample() -> Dictionary:
	place(ROAD)
	await frames(3)
	var start := game.player.position
	Input.action_press(&"move_right")
	game._attack_direction = Vector2.RIGHT
	game._attack_pending = true
	await frames(6)
	Input.action_release(&"move_right")
	var figure := game.player.get_node("AuthoredFigure")
	return {"elapsed": game.combat.sword_combo.state.elapsed, "period": game.combat.sword_combo.state.period,
		"distance": game.player.position.distance_to(start), "pose": figure._sprite.region_rect,
		"mana": game.combat.resources.state.mana, "stamina": game.combat.resources.state.stamina}


func run() -> void:
	var enabled := "--combat-test" in OS.get_cmdline_user_args()
	game = PLAY.instantiate()
	game.boot_mode = &"fresh"
	game.test_persistence_override = true
	game.save_directory = "user://saves/tests/combat-mode-%d" % OS.get_process_id()
	root.add_child(game)
	current_scene = game
	await frames(8)

	expect(game.session_started and game.hud.compact_gameplay, "central Oak Spring starts with its compact HUD")
	var patch = game._authored_patches.get(&"oak_spring")
	expect(patch != null and patch.get_node("Props/Home12").position == Vector2(1388, 313),
		"owner layout survives unchanged")
	var panel = game._combat_test_panel
	expect((panel != null) == enabled, "test feature is opt-in in the editor")
	if not enabled:
		f10()
		expect(game._combat_test_panel == null and not game.combat.resources.stamina_costs_paused,
			"ordinary input has no new panel or resource override")
		place(ROAD)
		await frames(2)
		var distance := await walk(&"move_right", 12)
		expect(distance > 19.0 and distance < 24.0, "normal walk remains at its original speed")
		var normal := await sword_sample()
		expect(normal.elapsed > 0.0 and normal.stamina < game.combat.resources.capacity.x,
			"ordinary sword timing and stamina cost remain active")
		finish()
		return
	if panel == null:
		finish()
		return

	expect(not panel.is_open(), "owner panel starts hidden")
	f10()
	expect(panel.is_open() and not game._modal_open(), "F10 opens a non-modal panel")
	place(ROAD)
	await frames(2)
	var standard := await walk(&"move_right", 12)
	expect(standard > 19.0 and standard < 24.0, "walking remains available with the panel visible")
	for index in range(1, panel.SPEEDS.size()):
		panel._speed_buttons[index].pressed.emit()
		place(ROAD)
		await frames(2)
		var distance := await walk(&"move_right", 12)
		var multiplier: int = panel.SPEEDS[index]
		metrics["walk_x%d" % multiplier] = distance
		expect(absf(distance - standard * multiplier) < 1.0, "actual walk uses multiplier ×%d" % multiplier)
	expect(not game.player.running, "fast walk preserves the walk pose")
	f10()
	expect(not panel.is_open() and panel.speed == 8, "F10 closes and retains settings for the session")

	await verify_collision()
	await verify_attack_and_resources(panel)
	place(ROAD)
	await frames(3)
	await verify_light_camera_save(panel)

	var capture := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture="):
			capture = arg.trim_prefix("--capture=")
	if not capture.is_empty() and DisplayServer.get_name() != "headless":
		place(Vector2(1090, 1115))
		f10()
		await frames(12)
		await RenderingServer.frame_post_draw
		expect(root.get_texture().get_image().save_png(capture) == OK, "save visual proof")
	finish()


func verify_collision() -> void:
	var wall := StaticBody2D.new()
	var body := CollisionShape2D.new()
	var box := RectangleShape2D.new()
	box.size = Vector2(2, 70)
	body.shape = box
	wall.add_child(body)
	wall.position = ORIGIN + ROAD + Vector2(32, 0)
	game.add_child(wall)
	place(ROAD)
	await frames(3)
	await walk(&"move_right", 12)
	expect(game.player.position.x > wall.position.x - 13.0 and game.player.position.x < wall.position.x - 6.0,
		"×8 stops at a two-unit static wall")
	wall.free()
	place(Vector2(1589, 935))
	await frames(2)
	await walk(&"move_right", 25)
	expect(game.player.position.x < ORIGIN.x + game.art_terrain.river_x(935.0) - 35.0,
		"×8 cannot cross the river beside a bridge")
	place(Vector2(1490, 2880))
	await frames(2)
	var crossed := await walk(&"move_right", 20)
	expect(crossed > 210.0 and game.player.position.x > ORIGIN.x + 1690.0, "×8 crosses the valley bridge")
	place(Vector2(4770, 1440))
	await frames(2)
	await walk(&"move_right", 15)
	expect(game.art_terrain.bounds.has_point(game.player.position), "×8 respects the region boundary")


func verify_attack_and_resources(panel: CanvasLayer) -> void:
	panel._speed_buttons[0].pressed.emit()
	var normal := await sword_sample()
	await frames(75)
	panel._speed_buttons[3].pressed.emit()
	panel._stamina_button.pressed.emit()
	var pool = game.combat.resources
	var before: float = pool.state.stamina
	var test := await sword_sample()
	expect(normal.elapsed > 0.0 and is_equal_approx(normal.elapsed, test.elapsed) and is_equal_approx(normal.period, test.period)
		and normal.pose == test.pose and absf(normal.distance - test.distance) < 0.05,
		"×8 leaves committed sword displacement, timeline and displayed pose unchanged")
	expect(normal.stamina < pool.capacity.x and is_equal_approx(before, test.stamina),
		"test stamina stops cost at the live sword action")
	expect(is_equal_approx(normal.mana, test.mana) and not pool.test_mana, "mana stays under the ordinary rules")
	pool.state.stamina = 3.0
	expect(pool.spend_guard_contact(10.0) and pool.state.stamina == 3.0,
		"stamina testing does not refill the pool or deduct guard cost")
	panel._stamina_button.pressed.emit()
	expect(not pool.spend_guard_contact(10.0) and pool.state.stamina == 0.0,
		"normal guard costs resume on toggle")
	await frames(75)
	var wolf = game.combat.threats[0].actor
	place(Vector2(2396, 1270))
	var start: Vector2 = wolf.position
	await frames(25)
	var distance: float = wolf.position.distance_to(start)
	expect(distance > 2.0 and distance < 46.0, "at ×8 the active wolf still pursues at ordinary speed")


func verify_light_camera_save(panel: CanvasLayer) -> void:
	var base_zoom := game._camera.zoom
	var start_hour := game.clock.hours
	panel._light_buttons[2].pressed.emit()
	expect(game._art_profile == 2 and game._lighting_hours() == 22.0, "night swaps the art profile immediately")
	await frames(5)
	expect(game.clock.hours > start_hour and game.clock.hours < start_hour + 0.1, "world simulation clock continues under the visual override")
	panel._light_buttons[1].pressed.emit()
	expect(game._art_profile == 0 and game._lighting_hours() == 12.0, "day swaps the art profile immediately")
	panel._light_buttons[0].pressed.emit()
	expect(game._lighting_hours() == game.clock.hours, "the natural cycle is available as its own control")
	for i in 12:
		panel._zoom_in.pressed.emit()
	expect(is_equal_approx(game._camera.zoom.x, base_zoom.x * panel.MAX_ZOOM), "zoom in remains capped")
	for i in 12:
		panel._zoom_out.pressed.emit()
	expect(is_equal_approx(game._camera.zoom.x, base_zoom.x * panel.MIN_ZOOM), "zoom out remains capped")
	panel._reset_zoom()
	expect(game._camera.zoom.is_equal_approx(base_zoom) and panel.speed == 8, "camera reset is independent")
	panel._zoom_in.pressed.emit()
	panel._light_buttons[2].pressed.emit()
	panel._stamina_button.pressed.emit()
	var saved: Dictionary = game.save_now()
	var disk: Dictionary = game._save_store.read()
	expect(saved.ok and disk.ok, "ordinary save stays valid with every test option active")
	if disk.ok:
		var snapshot: Dictionary = disk.state
		expect(is_equal_approx(snapshot.clock.hours, game.clock.hours), "save stores natural time, not the lighting override")
		panel._reset_button.pressed.emit()
		expect(panel.speed == 1 and not game.combat.resources.stamina_costs_paused and game._lighting_hours() == game.clock.hours
			and game._camera.zoom.is_equal_approx(base_zoom), "one button restores all natural settings")
		panel._speed_buttons[3].pressed.emit()
		panel._stamina_button.pressed.emit()
		panel._light_buttons[2].pressed.emit()
		panel._zoom_in.pressed.emit()
		var replacement: Game = game._replace_session(&"resume", snapshot)
		expect(replacement != null and replacement.load_result.ok, "ordinary saved progress restores successfully")
		if replacement != null:
			game = replacement
			panel = game._combat_test_panel
			expect(not panel.is_open() and panel.speed == 1 and not panel.free_stamina
				and panel.light_mode == 0 and panel.zoom == 1.0, "test settings are absent after loading the save")
			await frames(2)


func finish() -> void:
	print("COMBAT_TEST_METRICS ", JSON.stringify(metrics))
	print("CARLOS_P9_COMBAT_TEST_MODE %s %d/%d" % ["PASS" if failures.is_empty() else "FAIL", checks - failures.size(), checks])
	quit(0 if failures.is_empty() else 1)
