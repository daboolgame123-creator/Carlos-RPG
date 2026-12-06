extends SceneTree

const Actor = preload("res://actor.gd")
const Combat = preload("res://combat.gd")
const Monster = preload("res://monster_actor.gd")
const Cave = preload("res://cave_interior.gd")
const STEP := 1.0 / 60.0

var _errors: Array[String] = []
var _world := Node2D.new()
var _actors := Node2D.new()
var _player := Actor.new()
var _combat := Combat.new()
var _inventory := {&"gel": 0, &"hide": 0, &"iron_ore": 0}
var _pickups := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.add_child(_world)
	_world.add_child(_actors)
	_player.role = Actor.ROLE_PLAYER
	_player.position = Vector2(800, 306)
	_player.max_hp = 20
	_player.hp = 20
	_actors.add_child(_player)
	_combat.player = _player
	_combat.armory.attach_legacy(&"sword")
	_combat.actors = _actors
	_combat.inventory = _inventory
	_combat.inventory_changed.connect(func() -> void: _pickups += 1)
	_world.add_child(_combat)

	await _check_spawns()
	await _check_patterns()
	await _check_weapons_and_loot()
	if _errors.is_empty():
		print("CARLOS_COMBAT PASS: 8 clear spawns, four behaviors, tells, village leash, aimed melee, axe timing, chest arrows, walls, one-winner loot and unload persistence")
	else:
		printerr("CARLOS_COMBAT FAIL: ", _errors)
	quit(0 if _errors.is_empty() else 1)


func _check_spawns() -> void:
	var terrain: Array[Node2D] = []
	for region: StringName in Combat.TERRITORIES:
		var path := "cave_interior" if region == &"rock_cave" else str(region)
		var scene := load("res://world/regions/%s.tscn" % path) as PackedScene
		var region_node := scene.instantiate() as Node2D
		# Match RegionStream: the enlarged cave bounds no longer identify
		# the canonical scene origin. Do not relocate the spawn fixture.
		region_node.position = Cave.ORIGIN if region == Cave.REGION_ID else Combat.TERRITORIES[region].position
		_world.add_child(region_node)
		terrain.append(region_node)
	await physics_frame
	await physics_frame
	for threat in _combat.threats:
		var body := CircleShape2D.new()
		body.radius = Combat.SPECIES[threat.kind].radius
		var query := PhysicsShapeQueryParameters2D.new()
		query.shape = body
		query.collision_mask = 1
		query.transform = Transform2D(0.0, threat.home)
		var hit := _player.get_world_2d().direct_space_state.intersect_shape(query, 1)
		_expect(hit.is_empty(), "terrain blocks spawn %s" % threat.id)
	for region_node in terrain:
		region_node.queue_free()
	await physics_frame
	_combat.set_region_active(&"oak", true)
	_combat.set_region_active(&"willow", true)
	_expect(_actors.get_child_count() == 1, "monster mounted in a village")
	_combat.set_region_active(&"forest", true)
	_combat.set_region_active(&"hollow", true)
	_combat.set_region_active(&"rock_cave", true)
	_expect(_actors.get_child_count() == 9, "unexpected threat count")


func _check_patterns() -> void:
	var wolf := _threat(&"wolf_road")
	var slime := _threat(&"slime_spring")
	var goblin := _threat(&"goblin_pass")
	var bear := _threat(&"bear_ruins")
	_place(wolf, Vector2(2500, 240))
	_player.position = Vector2(2524, 240)
	var hp := _player.hp
	await _advance(2)
	_expect(wolf.windup > 0.0 and _player.hp == hp, "wolf bite lacks a warning")
	await _advance(17)
	var wolf_body: Monster = wolf.actor
	_expect(wolf.lunge > 0.0 and _player.hp == hp, "wolf did not delay bite into a lunge")
	await _advance(8)
	_expect(wolf_body.position.x > 2505.0 and _player.hp == hp - 1, "wolf lunge did not move and hit")

	_place(slime, Vector2(2840, 390))
	_player.position = Vector2(2910, 390)
	await _advance(12)
	var slime_body: Monster = slime.actor
	var hopped := slime_body.position.x
	await _advance(8)
	_expect(hopped >= 2852.0 and is_equal_approx(slime_body.position.x, hopped), "slime lacked hop-and-pause motion")
	_player.position = slime_body.position + Vector2(25, 0)
	hp = _player.hp
	await _advance(2)
	_expect(slime.windup > 0.0 and _player.hp == hp, "slime radial attack lacks warning")
	_player.position = slime_body.position + Vector2(-23, 0)
	await _advance(37)
	_expect(_player.hp == hp - 1, "slime radial attack did not hit across its facing")

	# 08D7C intentionally removes the old automatic retreat to spear
	# distance. Check three separate spatial contexts with the same
	# uncommitted legacy cooldown fixture; do not relax attack/leash checks.
	_place(goblin, Vector2(1750, 200))
	goblin.cooldown = 1.0
	_player.position = Vector2(1767, 200)
	var goblin_body: Monster = goblin.actor
	hp = _player.hp
	await _advance(1)
	_expect(goblin_body.position.x < 1749.5 and goblin_body.position.distance_to(_player.position) > 17.5, "goblin did not create clearance at contact")
	_place(goblin, Vector2(1750, 200))
	goblin.cooldown = 1.0
	_player.position = Vector2(1774, 200)
	await _advance(10)
	_expect(absf(goblin_body.position.y - 200.0) > 4.0 and goblin_body.position.distance_to(_player.position) < 28.0, "goblin did not orbit under close pressure or retreated automatically")
	_place(goblin, Vector2(1750, 200))
	goblin.cooldown = 1.0
	_player.position = Vector2(1793, 200)
	await _advance(10)
	_expect(goblin_body.position.x > 1754.0 and goblin_body.position.distance_to(_player.position) < 39.0, "goblin did not close the gap instead of retreating")
	_expect(_player.hp == hp and goblin.windup == 0.0, "goblin ignored its attack cooldown during pressure movement")

	_place(bear, Vector2(1910, 430))
	var bear_body: Monster = bear.actor
	_player.position = Vector2(1942, 430)
	hp = _player.hp
	await _advance(25)
	_expect(bear.windup > 0.0 and _player.hp == hp, "bear lacked long windup")
	await _advance(22)
	_expect(_player.hp == hp - 2 and bear.cooldown > 0.71, "bear heavy hit and recovery")
	_player.position = bear_body.position + Vector2(75, 0)
	var resting := bear_body.position
	await _advance(8)
	_expect(bear_body.position.is_equal_approx(resting), "bear moved during the heavy recovery")

	_place(goblin, Vector2(2436, 43))
	_player.position = Vector2(2436, -3)
	hp = _player.hp
	await _advance(50)
	_expect(goblin_body.position.y >= 0.0 and _player.hp == hp and goblin.windup == 0.0,
		"forest threat pursued into the village")


func _check_weapons_and_loot() -> void:
	var wolf := _threat(&"wolf_road")
	var wolf_body: Monster = wolf.actor
	_place(wolf, Vector2(2532, 270))
	wolf.cooldown = 999.0
	_player.position = Vector2(2500, 270)
	_expect(not _combat.equip(&"unknown"), "unknown weapon equipped")
	_combat.attack(Vector2.LEFT)
	_expect(wolf_body.hp == 6, "sword dealt damage before contact")
	_expect(not _combat.equip(&"axe"), "weapon switched during sword swing")
	await _advance(22)
	_expect(wolf_body.hp == 6, "sword hit behind the aimed direction")
	_combat.attack(Vector2.RIGHT)
	_expect(wolf_body.hp == 6, "aimed sword dealt immediate damage")
	await _advance(5)
	_expect(wolf_body.hp == 4, "sword missed aimed nearby wolf at contact")
	await _advance(17)

	var slime := _threat(&"slime_spring")
	var slime_body: Monster = slime.actor
	_place(slime, Vector2(2500, 299))
	slime.cooldown = 999.0
	_expect(_combat.equip(&"axe"), "axe equip unavailable")
	_combat.attack(Vector2.RIGHT)
	_expect(not _combat.equip(&"bow") and wolf_body.hp == 4 and slime_body.hp == 4, "axe lacked a locked windup")
	await _advance(13)
	_expect(wolf_body.hp == 1 and slime_body.hp == 1, "axe sweep failed to hit two separate directions")
	await _advance(27)

	_place(wolf, Vector2(2596, 270))
	wolf.cooldown = 999.0
	_expect(_combat.equip(&"bow"), "bow equip unavailable")
	var wall := _wall_at(Vector2(2550, 264))
	await physics_frame
	await physics_frame
	_combat.attack(Vector2.RIGHT)
	await _advance(35)
	_expect(wolf_body.hp == 1, "arrow crossed static terrain")
	wall.queue_free()
	await physics_frame
	await physics_frame
	_combat.attack(Vector2.RIGHT)
	await _advance(31)
	_expect(wolf_body.hp == 0 and wolf_body.collision_layer == 0 and wolf.loot, "arrow missed the body hurtbox")
	_expect(not _combat.has_loot_nearby() and not _combat.collect_loot(), "distant loot was transferred")

	_combat.set_region_active(&"forest", false)
	await physics_frame
	_combat.set_region_active(&"forest", true)
	wolf_body = wolf.actor
	_expect(wolf_body.hp == 0 and wolf_body.loot_visible and wolf_body.collision_layer == 0,
		"uncollected corpse state was lost after streaming")
	_player.position = wolf_body.position + Vector2(25, 0)
	await physics_frame
	var starting_hide: int = _combat.loot_reserve()[&"hide"]
	_expect(_combat.has_loot_nearby() and _combat.collect_loot() and not _combat.collect_loot(), "loot collection was absent or duplicated")
	_expect(_pickups == 1 and _inventory[&"hide"] == 1 and _combat.loot_reserve()[&"hide"] == starting_hide - 1,
		"loot transfer did not conserve the seeded unit")
	_combat.set_region_active(&"forest", false)
	await physics_frame
	_combat.set_region_active(&"forest", true)
	_expect(wolf.actor.hp == 0 and not wolf.actor.loot_visible and not _combat.collect_loot(), "claimed loot reappeared after streaming")


func _threat(id: StringName) -> Dictionary:
	for threat in _combat.threats:
		if threat.id == id:
			return threat
	return {}


func _place(threat: Dictionary, position: Vector2) -> void:
	var actor: Monster = threat.actor
	actor.position = position
	threat.position = position
	threat.home = position
	threat.cooldown = 0.0
	threat.windup = 0.0
	threat.lunge = 0.0
	threat.engaged = false
	threat.step_clock = 0.0


func _wall_at(point: Vector2) -> StaticBody2D:
	var wall := StaticBody2D.new()
	wall.collision_layer = 1
	wall.collision_mask = 0
	wall.position = point
	var collider := CollisionShape2D.new()
	var shape := RectangleShape2D.new()
	shape.size = Vector2(8, 40)
	collider.shape = shape
	wall.add_child(collider)
	_world.add_child(wall)
	return wall


func _advance(frames: int) -> void:
	for frame in frames:
		await physics_frame
		_player.drive(Vector2.ZERO, 0.0, STEP)
		_combat.tick(STEP)


func _expect(accepted: bool, message: String) -> void:
	if not accepted:
		_errors.append(message)
