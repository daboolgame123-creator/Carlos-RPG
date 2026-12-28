extends SceneTree

const Play = preload("res://world/oak_spring/play.tscn")
const Arena = preload("res://combat_tower.gd")

var game: Node
var trial: Node
var failures: Array[String] = []
var checks := 0
var capture_directory := ""


func _initialize() -> void:
	run.call_deferred()


func expect(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures.append(message)
		push_error(message)


func frames(count: int) -> void:
	for index in count:
		await physics_frame
		await process_frame


func place(local_point: Vector2) -> void:
	game.player.position = Arena.ORIGIN + local_point
	game.player.velocity = Vector2.ZERO
	game.player.reset_physics_interpolation()
	game._activate_player_camera()


func capture(name: String) -> void:
	if capture_directory.is_empty():
		return
	await RenderingServer.frame_post_draw
	var screenshot := root.get_texture().get_image()
	expect(screenshot.save_png(capture_directory.path_join(name + ".png")) == OK, "screenshot " + name)


func f10() -> void:
	var key := InputEventKey.new()
	key.physical_keycode = KEY_F10
	key.pressed = true
	game._input(key)


func run() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--tower-capture="):
			capture_directory = argument.trim_prefix("--tower-capture=")
	game = Play.instantiate()
	game.boot_mode = &"fresh"
	game.test_persistence_override = true
	game.save_directory = "user://saves/tests/combat-tower-%d" % OS.get_process_id()
	root.add_child(game)
	current_scene = game
	await frames(6)
	trial = game._tower
	if not "--combat-test" in OS.get_cmdline_user_args():
		expect(trial == null, "ordinary mode has no tower portal or tools")
		finish()
		return
	expect(trial != null and trial.available(), "Oak Spring test portal available")
	if trial == null or not trial.available():
		finish()
		return
	var original_armory: Dictionary = game.armory.state.duplicate(true)
	game.player.hp -= 1
	var original_hp: int = game.player.hp
	f10()
	expect(game._combat_test_panel.is_open(), "F10 opens the owner panel")
	game._combat_test_panel._tower_access.pressed.emit()
	await frames(3)
	expect(trial.near_gate(), "F10 quick access lands beside the Oak Spring portal")
	await capture("01-oak-gate")
	game._interact()
	await frames(3)
	expect(trial.active(), "normal interaction enters tower")
	if not trial.active():
		finish()
		return
	expect(game.player.hp == game.player.max_hp, "trial supplies full health")
	expect(not game.player.ground_motion.is_valid(), "arena uses 2D arena colliders")
	expect(not game.save_now().ok, "arena position and temporary loadout cannot be saved")
	expect(game.combat.tower_enemies.size() == 1, "first floor starts with a solo opponent")
	var points := [Vector2(284, 260), Vector2(284, 253), Vector2(284, 233)]
	for index in 3:
		expect(trial.arena.floor_index == index, "entered floor %d" % (index + 1))
		if trial.arena.floor_index != index:
			break
		expect(game.combat.tower_enemies.size() == Arena.ROSTERS[index].size(), "correct encounter roster")
		place(points[index])
		await frames(3)
		await capture("0%d-floor-%d" % [index + 2, index + 1])
		place(Arena.STAIRS)
		game._interact()
		expect(trial.active() and trial.arena.floor_index == index, "stairs stay closed while enemies live")
		trial.reset_encounter()
		await frames(2)
		expect(game.player.position.distance_to(Arena.ORIGIN + Arena.ARRIVAL) < 1.0, "reset returns to the fire landing")
		expect(game.combat.tower_enemies.size() == Arena.ROSTERS[index].size(), "reset restores the original roster")
		trial.equip_weapon(&"spear")
		expect(game.combat.weapon_id == &"spear", "tower equip spear")
		trial.equip_weapon(&"axe")
		expect(game.combat.weapon_id == &"axe", "tower equip hammer")
		trial.equip_weapon(&"sword")
		expect(game.combat.weapon_id == &"sword", "tower equip sword")
		if index == 0:
			place(Vector2(96, 187))
			Input.action_press(&"move_right")
			await frames(20)
			Input.action_release(&"move_right")
			expect(game.player.position.x < Arena.ORIGIN.x + 116.0, "player cannot walk through the arena wall")
			f10()
			expect(game._combat_test_panel._tower_controls.visible, "F10 shows tower controls inside")
			game._combat_test_panel._tower_choice.select(1)
			game._combat_test_panel._spawn_selected()
			expect(game.combat.tower_enemies.size() == 2, "F10 spawns a warrior into the existing encounter")
			await capture("05-f10")
			trial.reset_encounter()
			game._combat_test_panel.close()
			await frames(2)
			expect(game.combat.tower_enemies.size() == 1, "reset removes manually spawned enemies")
		# The AI and player suites exercise real damage. Here the defeat fixture
		# isolates portal gating from the difficulty of fighting with scripted input.
		for threat: Dictionary in game.combat.tower_enemies:
			threat.actor.hp = 0
			threat.hp = 0
		await frames(2)
		expect(trial.arena.cleared, "defeating all threats unlocks the portal")
		if index == 0:
			place(Arena.FIRE)
			game.player.hp -= 2
			game._interact()
			expect(game.player.hp == game.player.max_hp, "rest fire restores the player")
		place(Arena.STAIRS)
		game._interact()
		await frames(3)
	expect(not trial.active() and trial.near_gate(), "boss completion returns to Oak Spring")
	expect(game.combat.tower_enemies.is_empty(), "tower actors are cleared on return")
	expect(game.player.hp == original_hp and game.armory.state == original_armory, "surface health and ownership restored")
	expect(game.player.ground_motion.is_valid(), "Oak Spring drive is restored")
	finish()


func finish() -> void:
	print("CARLOS_P9_COMBAT_TOWER %s (%d checks, %d failures)" % [
		"PASS" if failures.is_empty() else "FAIL", checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
