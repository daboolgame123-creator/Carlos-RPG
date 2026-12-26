extends SceneTree

const Scene = preload("res://labs/elevation/elevation_lab.tscn")
const Course = preload("res://labs/elevation/course.gd")
const Checkpoint = preload("res://labs/elevation/checkpoint.gd")
const DT := 1.0 / 60.0

var lab: Node2D
var course: Course
var checks := 0
var failures: Array[String] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	lab = Scene.instantiate()
	root.add_child(lab)
	lab.set_physics_process(false)
	course = lab.course
	lab.store = Checkpoint.store("user://saves/tests/p9-elevation-auto-%d" % OS.get_process_id())
	await physics_frame
	await _movement()
	await _navigation()
	await _combat()
	await _checkpoints()
	lab.free()
	print("CARLOS_P9_ELEVATION %s %d/%d" % ["PASS" if failures.is_empty() else "FAIL", checks - failures.size(), checks])
	quit(0 if failures.is_empty() else 1)


func _expect(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
	print("%s: %s" % ["PASS" if ok else "FAIL", label])


func _place(actor: CharacterBody2D, point: Vector2) -> void:
	_expect(course.place(actor, point, course.floor_at(point)), "legal fixture placement at %s" % str(point))


func _park() -> void:
	lab.combat.test_enemy_attacks = true
	lab.combat.test_enemy_motion = true
	_place(lab.combat.threats[0].actor, Vector2(94, 290))
	_place(lab.combat.threats[1].actor, Vector2(535, 99))


func _steps(heading: Vector2, count: int, run := false, roll := false, attack := false, aim := Vector2.ZERO) -> void:
	for i in range(count):
		await physics_frame
		lab.step_player(heading, run, roll and i == 0, attack and i == 0, aim, DT)


func _movement() -> void:
	_park()
	for axis in [218.0, 411.0]:
		for movement in ["walk", "run", "roll"]:
			for sign_y in [-1.0, 1.0]:
				var from_floor := Course.LOW if sign_y < 0 else Course.HIGH
				var to_floor := 1 - from_floor
				_place(lab.player, Vector2(axis, course.seam - 11.0 * sign_y))
				lab.dodge.reset()
				lab.combat.resources.state.stamina = 100.0
				await _steps(Vector2(0, sign_y), 13, movement == "run", movement == "roll")
				var label := "%s %s via %s" % [movement, "up" if sign_y < 0 else "down", "slope" if axis < 300 else "stairs"]
				_expect(course.level(lab.player) == to_floor, label)
				_expect(lab.player.collision_mask == course.body_mask(to_floor) and lab.player.z_index == to_floor * 2, label + " updates filter and depth")
	_place(lab.player, Vector2(315, 200))
	lab.dodge.reset()
	await _steps(Vector2.UP, 13, false, true)
	_expect(course.level(lab.player) == Course.LOW and lab.player.position.y > course.seam + 7, "roll cannot climb the cliff")
	_place(lab.player, Vector2(271, 188))
	lab.dodge.reset()
	lab.player.velocity = Vector2(-0.5, -1.0).normalized() * 340.0
	course.move_actor(lab.player, 0.06)
	_expect(course.level(lab.player) == Course.LOW, "diagonal sweep clips a gate jamb instead of switching masks")
	_place(lab.player, Vector2(218, 187))
	var blocker := course.solid(Rect2(203, 159, 30, 6), Course.TERRAIN[Course.HIGH])
	await physics_frame
	lab.dodge.reset()
	await _steps(Vector2.UP, 11, false, true)
	var point: Vector2 = lab.player.position
	_expect(point.y >= course.seam and point.y < course.seam + 0.2, "destination sweep rejects fast entry into an upper wall just past the opening")
	_expect(course.level(lab.player) == Course.LOW and lab.player.collision_layer == Course.PLAYER_BODY[Course.LOW] and lab.player.z_index == 0, "rejected crossing keeps source mask, layer and depth")
	_expect(course.clear(lab.player, point, point, course.body_mask(Course.LOW)), "rejected crossing leaves a free source footprint")
	blocker.free()
	await _steps(Vector2.UP, 12)
	_expect(course.level(lab.player) == Course.HIGH, "same crossing recovers after the destination clears")
	var occupied: CharacterBody2D = lab.combat.threats[1].actor
	_place(occupied, Vector2(411, 162))
	_place(lab.player, Vector2(411, 190))
	lab.dodge.reset()
	await _steps(Vector2.UP, 12, false, true)
	_expect(course.level(lab.player) == Course.LOW, "destination occupied by a wolf rejects the player roll")
	_place(occupied, Vector2(535, 99))
	await physics_frame
	_place(lab.player, Vector2(411, 162))
	blocker = course.solid(Rect2(398, 180, 26, 8), Course.TERRAIN[Course.LOW])
	await physics_frame
	lab.dodge.reset()
	await _steps(Vector2.DOWN, 12, false, true)
	_expect(course.level(lab.player) == Course.HIGH, "descent rejects a blocked lower landing")
	blocker.free()
	var stacked := course.solid(Rect2(277, 266, 24, 27), Course.TERRAIN[Course.HIGH])
	_place(lab.player, Vector2(260, 280))
	await _steps(Vector2.RIGHT, 24)
	_expect(lab.player.position.x > 301, "lower movement ignores an overlapping upper wall")
	stacked.collision_layer = Course.TERRAIN[Course.LOW]
	_place(lab.player, Vector2(260, 280))
	await _steps(Vector2.RIGHT, 24)
	_expect(lab.player.position.x < 272, "the same wall blocks movement when on the actor floor")
	stacked.free()
	_place(lab.player, Vector2(218, 175))
	await _steps(Vector2.UP, 1)
	_expect(course.level(lab.player) == Course.HIGH, "slow crossing changes once")
	await _steps(Vector2.ZERO, 12)
	_expect(course.level(lab.player) == Course.HIGH, "standing near the boundary preserves level")
	await _steps(Vector2.DOWN, 1)
	_expect(course.level(lab.player) == Course.LOW, "immediate reversal returns to low")


func _navigation() -> void:
	lab.combat.test_enemy_attacks = false
	lab.combat.test_enemy_motion = false
	for index in range(2):
		var wolf: Dictionary = lab.combat.threats[index]
		var other: Dictionary = lab.combat.threats[1 - index]
		_place(other.actor, Vector2(90, 290) if index == 1 else Vector2(550, 96))
		var x := 218.0 if index == 0 else 411.0
		var from_floor := Course.LOW if index == 0 else Course.HIGH
		var target_y := 136.0 if index == 0 else 226.0
		_place(wolf.actor, Vector2(x + 22, 235.0 if index == 0 else 126.0))
		_place(lab.player, Vector2(x - 8, target_y))
		wolf.engaged = false
		var crossed := false
		var gate_x := -1.0
		for i in range(104):
			await physics_frame
			lab.combat.tick(DT)
			if not crossed and course.level(wolf.actor) != from_floor:
				gate_x = wolf.actor.position.x
				crossed = true
		_expect(crossed and absf(gate_x - x) <= 30.0, "live wolf pursues via %s" % ("slope" if index == 0 else "stairs"))
		_expect(wolf.actor.global_position.distance_to(lab.player.global_position) < 30.0, "wolf closes to normal melee range after crossing")
		_place(lab.player, Vector2(590, 300))
		for i in range(165):
			await physics_frame
			lab.combat.tick(DT)
		_expect(course.level(wolf.actor) == from_floor and wolf.actor.global_position.distance_to(wolf.home) < 4.0,
			"wolf returns through its gate to immutable home (floor %d, point %s)" % [course.level(wolf.actor), wolf.actor.global_position])
	_park()
	var candidate: CharacterBody2D = lab.combat.threats[0].actor
	var home := Vector2(314, 221)
	var target := Vector2(349, 139)
	_place(candidate, home)
	var slope_block := course.solid(Rect2(190, 157, 62, 10), Course.TERRAIN[Course.HIGH])
	await physics_frame
	var next := course.waypoint(candidate, target, Course.HIGH, home, 150.0)
	_expect(next.is_finite() and absf(next.x - 411) < 2.0, "route selection uses the stairs when the slope landing is blocked")
	var stair_block := course.solid(Rect2(379, 157, 64, 10), Course.TERRAIN[Course.HIGH])
	await physics_frame
	_expect(not course.waypoint(candidate, target, Course.HIGH, home, 150.0).is_finite(), "no route through two blocked landings")
	slope_block.free()
	stair_block.free()
	_park()


func _combat() -> void:
	var wolf: Dictionary = lab.combat.threats[0]
	var target: CharacterBody2D = wolf.actor
	_place(target, Vector2(218, 163))
	_place(lab.player, Vector2(218, 187))
	var hp: int = target.hp
	var health: int = lab.player.hp
	await _steps(Vector2.ZERO, 37, false, false, true, Vector2.UP)
	_expect(target.hp == hp, "actual sword attack cannot hit a wolf on the other floor through an open gate")
	wolf.aim = Vector2.DOWN
	_expect(not lab.combat._impact(wolf, target, lab.combat.SPECIES[&"wolf"]) and lab.player.hp == health,
		"wolf melee contact cannot hurt the other floor")
	_place(target, Vector2(247, 193))
	_place(lab.player, Vector2(217, 193))
	await _steps(Vector2.ZERO, 49, false, false, true, Vector2.RIGHT)
	_expect(target.hp < hp, "actual sword attack hits on the same floor")
	_expect(lab.combat.equip(&"legacy_bow"), "equip the existing bow")
	_place(target, Vector2(218, 141))
	_place(lab.player, Vector2(218, 200))
	hp = target.hp
	await _steps(Vector2.ZERO, 55, false, false, true, Vector2.UP)
	_expect(target.hp == hp and lab.combat._shots.is_empty(), "arrow stops at the height boundary of an open slope")
	_place(target, Vector2(285, 221))
	_place(lab.player, Vector2(218, 221))
	var wall := course.solid(Rect2(251, 200, 7, 38), Course.TERRAIN[Course.LOW])
	await physics_frame
	await _steps(Vector2.ZERO, 55, false, false, true, Vector2.RIGHT)
	_expect(target.hp == hp, "same-floor terrain intercepts a bow shot")
	wall.collision_layer = Course.TERRAIN[Course.HIGH]
	await _steps(Vector2.ZERO, 55, false, false, true, Vector2.RIGHT)
	_expect(target.hp < hp, "other-floor terrain does not intercept a valid same-floor bow hit")
	wall.free()
	_place(lab.player, Vector2(411, 135))
	lab.combat._launch_arrow(Vector2.LEFT, lab.combat.weapon_profile(&"bow"))
	var arrow: Node2D = lab.combat._shots.back()
	var mask: int = arrow.query_mask
	_place(lab.player, Vector2(411, 213))
	_expect(arrow.query_mask == mask and (mask & Course.HURTBOX[Course.HIGH]) != 0 and (mask & Course.HURTBOX[Course.LOW]) == 0,
		"flight mask stays anchored to the launch floor")
	await _steps(Vector2.ZERO, 52)


func _checkpoints() -> void:
	_place(lab.player, Vector2(411, 125))
	_expect(lab.save_checkpoint(), "existing atomic save store writes an upper checkpoint")
	_place(lab.player, Vector2(411, 213))
	_expect(lab.load_checkpoint() and course.level(lab.player) == Course.HIGH and lab.player.position == Vector2(411, 125),
		"disk restore returns the original position, floor and filter")
	var chamber := course.solid(Rect2(402, 118, 18, 14), Course.TERRAIN[Course.HIGH])
	_place(lab.player, Vector2(411, 213))
	await physics_frame
	_expect(not lab.load_checkpoint() and course.level(lab.player) == Course.LOW and lab.player.position == Vector2(411, 213),
		"restore to newly blocked floor leaves actor and filter intact")
	chamber.free()
	var old := Checkpoint.data(Vector2(430, 260), Course.LOW)
	old.erase("elevation")
	_expect(lab.store.write(old).ok, "checkpoint without an elevation field remains readable")
	_expect(lab.load_checkpoint() and lab.player.position == Vector2(430, 260) and course.level(lab.player) == Course.LOW,
		"old checkpoint defaults to ground")
	_expect(lab.store.read(true).ok and lab.store.read(true).state.elevation == Course.HIGH, "backup retains the preceding valid upper checkpoint")
	var invalid := Checkpoint.data(Vector2(440, 120), 2)
	_expect(not lab.store.write(invalid).ok and lab.store.read().state == old, "invalid floor cannot overwrite the last good disk save")
	var wrong_floor := Checkpoint.data(Vector2(440, 120), Course.LOW)
	_expect(lab.store.write(wrong_floor).ok and not lab.load_checkpoint() and course.level(lab.player) == Course.LOW,
		"checkpoint coordinates must match the restored floor")