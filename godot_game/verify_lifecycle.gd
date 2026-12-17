extends SceneTree

const Codec = preload("res://save_codec.gd")
const Store = preload("res://save_store.gd")
const Progression = preload("res://progression.gd")
const Life = preload("res://monster_lifecycle.gd")
const Combat = preload("res://combat.gd")
const Weapons = preload("res://weapons.gd")
var _checks := 0
var _errors: Array[String] = []
var _directory := ""

func _initialize() -> void:
	call_deferred("_run")

func _game():
	var game = load("res://game.tscn").instantiate()
	game.boot_mode = &"fresh"
	root.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	game.clock.set_process(false)
	return game

func _hour(game, hour: float) -> void:
	# Isolate lifecycle deadlines. Unrelated models are advanced to a legal
	# save boundary here; small-step accelerated world equivalence is tested separately.
	game.clock.hours = hour
	game.economy.set_player_presence(game.player.position)
	game.economy.advance(hour)
	game.guild.advance(hour)
	game.economic_recovery.advance(hour)
	game.lifecycle.advance(hour, game.player.position)
	game._update_context()

func _run() -> void:
	_directory = "user://saves/tests/lifecycle-%d" % Time.get_ticks_usec()
	await _cycles()
	await _behaviors()
	var fixture := "res://../engineering/evidence/godot06d/legacy06c.carlos"
	_expect(FileAccess.get_sha256(fixture) == "4690d0aed3f5ef9c23bd1dd57c9ffa56d271566f4ebc3857d4848b7777f44a81", "06C fixture changed")
	await _legacy(fixture, "genuine06C")
	if "--owner-copies" in OS.get_cmdline_user_args():
		for name in ["world.carlos", "world.backup.carlos"]:
			await _legacy("res://../.test-preserved-06d/" + name, name)
	if _errors.is_empty(): print("CARLOS_LIFECYCLE PASS checks=%d" % _checks)
	else:
		for error in _errors: printerr(error)
	quit(0 if _errors.is_empty() else 1)

func _cycles() -> void:
	var game = _game()
	var wolf: Dictionary = game.combat.threats[0]
	game.lifecycle.advance(game.clock.hours, game.player.position)
	_expect(game.combat.threats.size() == 8 and game.combat.extra_threats.size() == 12 and game.combat.extra_threats[0].hp == 6, "current authored roster and archer activation")
	var opening_hide: int = game.lifecycle.state.created[&"hide"]
	_expect(game.world_audit().valid and game.lifecycle.state.created[&"iron_ore"] == 9 and opening_hide == 3,
		"opening new monster sources not explained")
	game.combat.damage_threat(wolf, wolf.actor, 32, &"sword")
	var death: float = game.clock.hours
	_expect(game.progression.state.total_xp == 60 and game.lifecycle.state.lives[wolf.id].due == death + Life.RESPAWN_HOURS, "kill reward or deadline")
	var before: Dictionary = game._snapshot.capture(game)
	_expect(not game.combat.damage_threat(wolf, wolf.actor, 32, &"sword") and game._snapshot.capture(game) == before, "corpse repeated reward/deadline")
	await _roundtrip(game, "dead-before-due")
	game.stream.ensure_region(&"forest")
	game.stream.ensure_region(&"oak")
	game.stream.ensure_region(&"forest")
	game.stream.ensure_region(&"oak")
	_expect(wolf.hp == 0 and game.lifecycle.state.lives[wolf.id].generation == 0, "region reload respawned enemy")
	_hour(game, death + Life.RESPAWN_HOURS - 0.01)
	_expect(wolf.hp == 0, "early respawn")
	game.player.position = wolf.home
	_hour(game, death + Life.RESPAWN_HOURS + 0.01)
	_expect(wolf.hp == 0, "respawned on player")
	game.player.position = wolf.home + Vector2(350, 0)
	game.lifecycle.advance(game.clock.hours, game.player.position)
	_expect(wolf.hp == 0, "respawned near player")
	game.combat.road_claims[wolf.id] = 918
	game.player.position = game.SPAWN
	game.lifecycle.advance(game.clock.hours, game.player.position)
	_expect(wolf.hp == 0, "respawned while encounter claimed")
	game.combat.road_claims.erase(wolf.id)
	game.lifecycle.advance(game.clock.hours, game.player.position)
	game.stream.ensure_region(&"oak")
	game._update_context()
	_expect(wolf.hp == 6 and game.lifecycle.state.lives[wolf.id].generation == 1 and game.progression.state.encounters[wolf.id].cycle == 1,
		"second life lacks independent identity")
	_expect(game.progression.state.total_xp == 60 and game.progression.state.archived_xp == 60 \
		and game.lifecycle.state.created[&"hide"] == opening_hide + 1 and game.lifecycle.state.discarded[&"hide"] == 1 and game.world_audit().valid,
		"respawn rewarded XP or lost expired/source loot accounting")
	await _roundtrip(game, "second-life")
	game.combat.damage_threat(wolf, wolf.actor, 32, &"bow")
	_expect(game.progression.state.total_xp == 120 and game.progression.attribute_points() == 2 and game.progression.state.masteries[&"bow"].xp == 60,
		"second kill failed independent XP/points")
	game.player.position = wolf.position
	game.stream.ensure_region(&"forest")
	await physics_frame
	await physics_frame
	game._update_context()
	_expect(game.combat.collect_loot() and not game.combat.collect_loot() and game.trade.player[&"hide"] == 1, "second life duplicated or lost loot")
	game.player.position = game.SPAWN
	game.stream.ensure_region(&"oak")
	_hour(game, game.lifecycle.state.lives[wolf.id].due + 0.01)
	_expect(wolf.hp == 6 and game.lifecycle.state.lives[wolf.id].generation == 2 and game.lifecycle.state.discarded[&"hide"] == 1 \
		and game.world_audit().valid, "third life duplicated collected loot")
	await _roundtrip(game, "third-life")
	var saved: Dictionary = game._snapshot.capture(game)
	for mutation in ["generation", "due", "source", "xp", "speed", "extra"]:
		var bad := saved.duplicate(true)
		match mutation:
			"generation": bad.extensions[&"lifecycle"].lives[wolf.id].generation += 1
			"due": bad.extensions[&"lifecycle"].lives[wolf.id].due = 0.0
			"source": bad.extensions[&"lifecycle"].created[&"copper"] = 1
			"xp": bad.extensions[&"progression"].archived_xp += 1
			"speed": bad.extensions[&"lifecycle"].speed = 8
			"extra": bad.extensions[&"lifecycle"].extra[0].hp = 99
		_expect(not game._snapshot.apply_validated(game, bad).ok and game._snapshot.capture(game) == saved, "bad lifecycle mutated candidate: " + mutation)
	game.queue_free()
	await process_frame

func _behaviors() -> void:
	var game = _game()
	game.lifecycle.advance(game.clock.hours, game.player.position)
	for threat in game.combat.extra_threats:
		game.stream.ensure_region(threat.region)
		await physics_frame
		await physics_frame
		var shape := CircleShape2D.new()
		shape.radius = Combat.SPECIES[threat.kind].radius
		var query := PhysicsShapeQueryParameters2D.new()
		query.shape = shape
		query.collision_mask = 1
		query.transform = Transform2D(0, threat.home)
		_expect(game.player.get_world_2d().direct_space_state.intersect_shape(query, 1).is_empty(), "new spawn obstructed: " + str(threat.id))
	game.stream.ensure_region(&"forest")
	await physics_frame
	await physics_frame
	var archer: Dictionary = game.combat.extra_threats[0]
	game.player.position = archer.home + Vector2(0, -25)
	archer.cooldown = 0.0
	var distance: float = game.player.position.distance_to(archer.actor.position)
	game.combat.tick(1.0 / 60.0)
	_expect(game.player.position.distance_to(archer.actor.position) > distance and archer.windup == 0.0, "archer does not prioritize retreat at short range")
	game.player.position = archer.home + Vector2(0, -120)
	archer.cooldown = 0.0
	for frame in 40:
		game.combat.tick(1.0 / 60.0)
		await physics_frame
	_expect(not game.combat.enemy_shots.is_empty() and game.player.hp == 8, "archer did not launch a delayed physical arrow")
	game._update_context()
	await _roundtrip(game, "enemy-arrow-airborne")
	var hp: int = game.player.hp
	for frame in 36:
		game.combat.tick(1.0 / 60.0)
		await physics_frame
	_expect(game.player.hp == hp - 1, "enemy arrow did not travel and hit once")
	# A ray-blocking wall must stop the enemy projectile, not merely its AI.
	game.combat.enemy_shots.clear()
	var wall := StaticBody2D.new()
	wall.collision_layer = 1
	wall.position = game.player.position + Vector2(0, 30)
	var collision := CollisionShape2D.new()
	var rectangle := RectangleShape2D.new()
	rectangle.size = Vector2(40, 4)
	collision.shape = rectangle
	wall.add_child(collision)
	game.add_child(wall)
	await physics_frame
	await physics_frame
	game.combat.enemy_shots.append({"owner": archer.id, "generation": 0, "position": game.player.position + Vector2(0, 55),
		"direction": Vector2.UP, "range_left": 120.0, "damage": 1})
	hp = game.player.hp
	for frame in 35: game.combat._step_enemy_shots(1.0 / 60.0)
	_expect(game.player.hp == hp and game.combat.enemy_shots.is_empty(), "enemy arrow passed through wall")
	wall.queue_free()
	game.queue_free()
	await process_frame
	for family in Weapons.IDS:
		game = _game()
		game.armory.attach_legacy(&"sword")
		game.player.position = Vector2(354, 274)
		game.residents[&"salma"].unbind()
		game.residents[&"salma"].position = Vector2(354, 274)
		game.armory.buy(&"oak_spear", &"oak")
		game.armory.buy(&"oak_dagger", &"oak")
		game.combat.equip(family)
		game.lifecycle.advance(game.clock.hours, game.SPAWN)
		game.stream.ensure_region(&"hollow")
		await physics_frame
		var armor: Dictionary = game.combat.extra_threats[1]
		armor.actor.facing = Vector2.UP
		armor.cooldown = 0.2
		var damage: int = game.combat.weapon_profile(family).damage
		var before: int = armor.hp
		game.combat.damage_threat(armor, armor.actor, damage, family, armor.position + Vector2(0, -30))
		_expect(before - armor.hp == maxi(1, ceili(damage * 0.5)), "front guard damage/weapon viability: " + str(family))
		before = armor.hp
		armor.windup = 0.3
		game.combat.damage_threat(armor, armor.actor, damage, family, armor.position + Vector2(0, -30))
		_expect(before - armor.hp == damage, "armor not exposed during windup: " + str(family))
		armor.windup = 0.0
		armor.cooldown = 0.2
		before = armor.hp
		game.combat.damage_threat(armor, armor.actor, damage, family, armor.position + Vector2(0, 30))
		_expect(before - armor.hp == damage, "rear armor did not permit flanking: " + str(family))
		game.queue_free()
		await process_frame

func _roundtrip(game, label: String) -> void:
	var saved: Dictionary = game._snapshot.capture(game)
	var valid: Dictionary = game._snapshot.validate(saved)
	_expect(valid.ok, label + " validation: " + valid.error)
	if not valid.ok: return
	var store := Store.new(game._snapshot.validate, _directory + "/" + label)
	_expect(store.write(saved).ok, label + " disk write")
	for attempt in 2:
		var read: Dictionary = store.read()
		_expect(read.ok, label + " disk read")
		if not read.ok: return
		var next = _game()
		var result: Dictionary = next._snapshot.apply_validated(next, read.state)
		var restored: Dictionary = next._snapshot.capture(next)
		_expect(result.ok and restored == saved and next.world_audit().valid, label + " exact repeated restore " + _diff(saved, restored))
		_expect(next.progression.state == saved.extensions[&"progression"] and next.trade.player == saved.trade.player,
			label + " load repeated XP/loot/points")
		next.queue_free()
		await process_frame

func _legacy(path: String, label: String) -> void:
	var bytes := FileAccess.get_file_as_bytes(path)
	var decoded := Codec.decode(bytes)
	_expect(decoded.ok, label + " decode")
	if not decoded.ok: return
	var game = _game()
	var result: Dictionary = game._snapshot.apply_validated(game, decoded.state)
	_expect(result.ok, label + " apply: " + result.error)
	if result.ok:
		var current: Dictionary = game._snapshot.capture(game)
		var relocated: Dictionary = game._snapshot._relocate_cave_goblin(decoded.state)
		for key in decoded.state:
			if key != "extensions": _expect(current[key] == relocated[key], label + " changed unrelated old core: " + key)
		for module in [&"guild", &"armory"]:
			if decoded.state.extensions.has(module): _expect(current.extensions[module] == game._snapshot._upgrade_cave_rewards(decoded.state).extensions[module], label + " changed " + str(module))
		if decoded.state.extensions.has(&"progression"):
			_expect(current.extensions[&"progression"] == Progression.upgrade_save(decoded.state.extensions[&"progression"], game.combat.all_threats()), label + " reset progress")
		_expect(game.clock.rate == 1 and game.lifecycle.state.created == Life._bag(), label + " invented retroactive lives/resources or changed default speed")
		await _roundtrip(game, label.replace(".", "-"))
	_expect(FileAccess.get_file_as_bytes(path) == bytes, label + " source changed")
	print("CARLOS_LIFECYCLE_LEGACY ", label, " preserved=", result.ok)
	game.queue_free()
	await process_frame

func _expect(condition: bool, message: String) -> void:
	_checks += 1
	if not condition: _errors.append(message)

func _diff(a: Variant, b: Variant, path := "") -> String:
	if a is Dictionary and b is Dictionary:
		for key in a:
			if not b.has(key): return path + "/missing:" + str(key)
			if a[key] != b[key]: return _diff(a[key], b[key], path + "/" + str(key))
	elif a is Array and b is Array:
		if a.size() != b.size(): return path + "/size"
		for index in a.size():
			if a[index] != b[index]: return _diff(a[index], b[index], path + "/" + str(index))
	return "" if a == b else "%s [%s => %s]" % [path, str(a), str(b)]
