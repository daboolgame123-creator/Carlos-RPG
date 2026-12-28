extends SceneTree

const Actor = preload("res://actor.gd")
const Attack = preload("res://attack_contract.gd")
const Combat = preload("res://combat.gd")
const Guardian = preload("res://guardian_tactics.gd")
const ARENA := Rect2(16000, 16000, 420, 360)
const CENTER := Vector2(16210, 16180)
const STEP := 1.0 / 60.0

var _world := Node2D.new()
var _actors := Node2D.new()
var _walls := Node2D.new()
var _player := Actor.new()
var _combat := Combat.new()
var _failures := PackedStringArray()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.add_child(_world)
	_world.add_child(_walls)
	_world.add_child(_actors)
	_player.role = Actor.ROLE_PLAYER
	_player.max_hp = 99
	_player.hp = 99
	_actors.add_child(_player)
	_combat.player = _player
	_combat.actors = _actors
	_combat.armory.attach_legacy(&"sword")
	_world.add_child(_combat)
	await _dash_whiff()
	await _go_around_wall()
	await _group_and_guard()
	await _area_and_boss()
	_combat.clear_tower_enemies()
	_check(_combat.tower_enemies.is_empty() and _combat._combat_threats() == _combat.all_threats(), "clear restores the world roster")
	if _failures.is_empty():
		print("CARLOS_TOWER_AI PASS: locked tell and dash whiff, compound obstacle route, group turns, directional brace, area obstruction, boss escalation, transient roster")
	else:
		printerr("CARLOS_TOWER_AI FAIL: ", _failures)
	_world.free()
	quit(0 if _failures.is_empty() else 1)


func _dash_whiff() -> void:
	await _reset(CENTER)
	var fast := _combat.spawn_tower_enemy(&"fast", CENTER + Vector2(-49, 0))
	_check(not fast.is_empty() and not _combat.all_threats().has(fast), "fast spawn must stay outside the saved roster")
	await _step(35)
	var previous: Vector2 = fast.position
	_check(fast.windup > 0.0 and fast.actor.attack_phase == Attack.WINDUP, "fast tell must come from its native clock")
	var aim: Vector2 = fast.aim
	var hp := _player.hp
	_player.position += Vector2(0, -65)
	var execution := false
	for i in 50:
		await _step(1)
		execution = execution or fast.actor.attack_phase == Attack.EXECUTION
		if fast.actor.attack_phase == Attack.RECOVERY:
			break
	_check(execution and _player.hp == hp and fast.aim == aim, "fast dash must execute with locked aim and miss a sidestep")
	_check(Vector2(fast.position).x > previous.x + 12.0, "fast execution must actually move")

	await _reset(CENTER)
	fast = _combat.spawn_tower_enemy(&"fast", CENTER + Vector2(-24, 0))
	hp = _player.hp
	for i in 100:
		await _step(1)
		if fast.actor.attack_phase == Attack.RECOVERY:
			break
	_check(_player.hp == hp - 1 and fast.actor.global_position.distance_to(_player.global_position) >= fast.actor.body_radius + 6.9, "fast contact hits once and stops outside the player body")


func _go_around_wall() -> void:
	var wall := Rect2(CENTER + Vector2(-25, -72), Vector2(30, 144))
	var leg := Rect2(CENTER + Vector2(-75, 42), Vector2(50, 30))
	await _reset(CENTER + Vector2(93, 0), [wall, leg])
	var fast := _combat.spawn_tower_enemy(&"fast", CENTER + Vector2(-94, 0))
	var hp := _player.hp
	for i in 400:
		await _step(1)
		if _player.hp < hp:
			break
	_check(Vector2(fast.position).x > CENTER.x + 15.0 and _player.hp < hp, "enemy must route around a compound wall and reconnect")


func _group_and_guard() -> void:
	await _reset(CENTER)
	_player.face_aim(Vector2.UP)
	var warrior := _combat.spawn_tower_enemy(&"warrior", CENTER + Vector2(0, -35))
	var heavy := _combat.spawn_tower_enemy(&"heavy", CENTER + Vector2(44, 0))
	var fast := _combat.spawn_tower_enemy(&"fast", CENTER + Vector2(-45, 0))
	var attackers := {}
	var overlap := false
	var guard := false
	for i in 430:
		await _step(1)
		var concurrent := 0
		for threat in [warrior, heavy, fast]:
			if threat.windup > 0.0 or threat.lunge > 0.0:
				concurrent += 1
				attackers[threat.id] = true
		overlap = overlap or concurrent > 1
		if warrior.actor.guarding:
			var front: Vector2 = warrior.actor.facing
			guard = guard or (Combat.TowerEncounter.mitigates(warrior, front, false) \
				and not Combat.TowerEncounter.mitigates(warrior, -front, false) \
				and not Combat.TowerEncounter.mitigates(warrior, front, true))
	_check(attackers.size() == 3 and not overlap, "mixed group must share a single commitment without starvation")
	_check(guard, "warrior must raise a directional brace during the exchange")


func _area_and_boss() -> void:
	await _reset(CENTER)
	var heavy := _combat.spawn_tower_enemy(&"heavy", CENTER + Vector2(-42, 0))
	for i in 60:
		await _step(1)
		if heavy.windup > 0.0:
			break
	_check(heavy.actor.attack_area and heavy.actor.attack_phase == Attack.WINDUP, "heavy area tell must be a distinct presentation")
	var hp := _player.hp
	_add_wall(Rect2(CENTER + Vector2(-19, -30), Vector2(6, 60)))
	await _step(80)
	_check(_player.hp == hp, "wall must stop the actual area contact")
	await _reset(CENTER)
	var boss := _combat.spawn_tower_enemy(&"boss", CENTER + Vector2(-77, 0))
	_check(_combat.damage_threat(boss, boss.actor, 19, &"sword", _player.position) and boss.hp == 11, "boss must use real damage and remain mortal")
	var charge := false
	for i in 130:
		await _step(1)
		charge = charge or (boss.actor.guardian_mode == Guardian.CHARGE and boss.actor.attack_phase == Attack.EXECUTION)
		if charge:
			break
	_check(charge, "low-health boss must execute a committed rush")
	_check(_combat.damage_threat(boss, boss.actor, 99, &"sword", _player.position) and boss.hp == 0 and boss.actor.collision_layer == 0 and not boss.loot, "boss defeat must clear collision and never generate world loot")


func _reset(point: Vector2, walls: Array[Rect2] = []) -> void:
	_combat.clear_boundary_attacks()
	_combat.clear_tower_enemies()
	for body in _walls.get_children():
		body.queue_free()
	for wall in walls:
		_add_wall(wall)
	_player.position = point
	_player.hp = _player.max_hp
	_combat.configure_tower_arena(ARENA, walls)
	await physics_frame
	await physics_frame


func _add_wall(rect: Rect2) -> void:
	var wall := StaticBody2D.new()
	var collider := CollisionShape2D.new()
	var shape := RectangleShape2D.new()
	shape.size = rect.size
	collider.shape = shape
	wall.position = rect.get_center()
	wall.add_child(collider)
	_walls.add_child(wall)


func _step(frames: int) -> void:
	for i in frames:
		await physics_frame
		_combat.tick(STEP)


func _check(condition: bool, description: String) -> void:
	if not condition:
		_failures.append(description)
