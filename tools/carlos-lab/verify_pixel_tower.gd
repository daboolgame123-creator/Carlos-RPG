extends SceneTree

const Arena = preload("res://combat_tower.gd")
const Weapons = preload("res://weapons.gd")
const Guardian = preload("res://guardian_tactics.gd")
const Attack = preload("res://attack_contract.gd")
const STEP := 1.0 / 60.0

var checks := 0
var failed := 0

func _initialize() -> void:
	run.call_deferred()

func expect(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		push_error(message)

func run() -> void:
	var game: Node = load("res://game.tscn").instantiate()
	game.boot_mode = &"fresh"
	game.persistence_enabled = false
	root.add_child(game)
	current_scene = game
	if "--pixel-tower" not in OS.get_cmdline_user_args():
		expect(game._tower == null and game.combat.tower_attack_speed == 1.0, "ordinary mode has no gate, panel, or rate change")
		finish()
		return
	var tower: Node = game._tower
	expect(is_instance_valid(tower) and game.world_definition == null, "editor trial in original pixel world")
	if not is_instance_valid(tower):
		finish()
		return
	await physics_frame
	await process_frame
	game.player.position = tower.GATE
	game.player.hp -= 2
	game.combat.resources.spend_stamina(23.0)
	game.combat.resources.spend_mana(14.0)
	var gate: Vector2 = tower.GATE
	var before: Dictionary = game._snapshot.capture(game)
	expect(not game.player.test_move(game.player.global_transform, Vector2.ZERO), "gate player body is clear")
	game._interact()
	expect(tower.active() and tower.arena.floor_index == 0 and tower.remaining() == 1, "enter by the pixel-world gate")
	if not tower.active():
		finish()
		return
	expect(game.save_now().error == "TOWER_SESSION", "manual saving blocked in the tower")
	game._save_async()
	expect(game._save_thread == null, "autosaving blocked in the tower")
	for family: StringName in Weapons.IDS:
		expect(game.armory.preferred_item(family) != &"", "temporary ownership %s" % family)
	var combat: Node = game.combat
	expect(combat.tower_attack_speed == 1.0 and combat._tower_encounter.tell_scale == 1.0 and combat._tower_encounter.recovery_scale == 1.0, "baseline timing defaults")
	game.set_physics_process(false)
	var times := {}
	for family: StringName in Weapons.IDS:
		times[family] = []
		for index in range(4):
			tower._options[0].select(index)
			tower._apply()
			await physics_frame
			await process_frame
			tower._equip(family)
			expect(combat.weapon_id == family, "equipped %s" % family)
			var enemy: Dictionary = combat.tower_enemies[0]
			var actor: Node2D = enemy.actor
			var start_hp: int = enemy.hp
			var gap := 48.0 if family in [&"spear", &"bow"] else 22.0
			game.player.position = actor.position + Vector2(0.0, gap)
			combat.test_enemy_attacks = true
			combat.attack(Vector2.UP)
			var hit_frame := 0
			for frame in range(1, 65):
				combat.tick(STEP)
				if enemy.hp < start_hp:
					hit_frame = frame
					break
			times[family].append(hit_frame)
			expect(hit_frame > 0, "%s hits at speed index %d" % [family, index])
			combat.test_enemy_attacks = false
		var results: Array = times[family]
		expect(results[3] >= results[0], "%s timing is monotonic from 100%% to 85%%" % family)
	print("PLAYER_HIT_FRAMES ", times)
	tower._options[0].select(0)
	tower._options[1].select(2)
	tower._options[2].select(2)
	tower._apply()
	await physics_frame
	await process_frame
	var foe: Dictionary = combat.tower_enemies[0]
	var ai: RefCounted = combat._tower_encounter
	game.player.position = foe.actor.position + Vector2(0.0, 20.0)
	ai._begin(combat, foe, ai.BITE, Vector2.DOWN, STEP)
	expect(is_equal_approx(foe.windup, 0.38 * 1.25) and foe.actor.attack_phase == Attack.WINDUP, "tell and animation use 125 percent")
	expect(is_equal_approx(foe.attack.cooldown, 0.56 * 1.20), "recovery plan uses 120 percent")
	var hp: int = game.player.hp
	var first_hit := 0
	for frame in range(1, 70):
		combat.tick(STEP)
		if game.player.hp < hp:
			first_hit = frame
			break
	expect(first_hit >= ceili(0.38 * 1.25 / STEP) and first_hit < 55, "no hit during slowed tell and damage during execution")
	ai._begin(combat, foe, ai.BITE, Vector2.DOWN, STEP)
	ai.stunned(foe)
	expect(foe.windup == 0.0 and foe.lunge == 0.0 and foe.actor.attack_phase == Attack.IDLE, "interrupt clears tell and animation")
	print("ENEMY_FIRST_HIT_FRAME ", first_hit)

	for duel in range(3):
		expect(tower.arena.floor_index == 0 and combat.tower_enemies[0].tower_role == Arena.DUELS[duel], "sequential duel %d" % duel)
		finish_floor(game)
		expect(tower.remaining() == 0, "duel counts defeated enemy")
		game.player.position = Arena.ORIGIN + Arena.STAIRS
		game._interact()

	expect(tower.arena.floor_index == 1 and tower.remaining() == 3, "group floor via stairs")
	await physics_frame
	await process_frame
	var wall: Rect2 = tower.arena.blockers[0]
	var wall_segment := Vector2(0.0, wall.size.y)
	expect(combat._blocked(wall.get_center() - wall_segment, wall.get_center() + wall_segment), "group wall blocks line of sight")
	var original_positions: Array = combat.tower_enemies.map(func(entry: Dictionary) -> Vector2: return entry.home)
	tower.reset_encounter()
	expect(combat.tower_enemies.map(func(entry: Dictionary) -> Vector2: return entry.home) == original_positions, "reset repeats positions")
	finish_floor(game)
	game.player.position = Arena.ORIGIN + Arena.STAIRS
	game._interact()

	expect(tower.arena.floor_index == 2 and tower.remaining() == 1, "boss floor via stairs")
	var boss: Dictionary = combat.tower_enemies[0]
	expect(ai._plan(boss, 20.0).mode == Guardian.SWEEP, "boss opens in phase one")
	combat.damage_threat(boss, boss.actor, boss.hp - Guardian.ESCALATION_HP, &"")
	expect(ai._plan(boss, 20.0).mode == Guardian.CHARGE, "boss charges in phase two")
	game.player.hp = 0
	game._physics_process(STEP)
	expect(game.player.hp == game.player.max_hp and tower.arena.floor_index == 2 and tower.remaining() == 1, "death retries current floor at full health")
	finish_floor(game)
	game.player.position = Arena.ORIGIN + Arena.FIRE
	game.player.hp = 1
	combat.resources.spend_stamina(20.0)
	game._interact()
	expect(game.player.hp == game.player.max_hp and combat.resources.full(), "cleared floor offers rest")
	game.player.position = Arena.ORIGIN + Arena.STAIRS
	game._interact()
	await tower.tree_exited
	var restored: Node = current_scene
	expect(restored != game and not restored._tower.active(), "exit returns to the world")
	var after: Dictionary = restored._snapshot.capture(restored)
	for key in [&"armory", &"progression", &"combat_resources"]:
		expect(before.extensions.get(key) == after.extensions.get(key), "restored extension %s" % key)
	var old_world: Dictionary = before.extensions[&"lifecycle"]
	var new_world: Dictionary = after.extensions[&"lifecycle"]
	for key in ["lives", "created", "discarded", "enemy_shots", "speed"]:
		expect(old_world[key] == new_world[key], "unchanged world lifecycle %s" % key)
	expect(before.player.hp == after.player.hp and restored.player.position == gate, "restored HP and arrival")
	expect(restored.combat.tower_attack_speed == 1.0 and restored.combat.tower_enemies.is_empty(), "vanilla combat after exit")
	finish.call_deferred()

func finish_floor(game: Node) -> void:
	for enemy: Dictionary in game.combat.tower_enemies:
		game.combat.damage_threat(enemy, enemy.actor, enemy.hp, &"")

func finish() -> void:
	print("CARLOS_PIXEL_TOWER ", "PASS" if failed == 0 else "FAIL", " ", checks - failed, "/", checks)
	quit(int(failed != 0))
