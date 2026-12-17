extends SceneTree

const Scene = preload("res://labs/elevation/elevation_lab.tscn")
const Course = preload("res://labs/elevation/course.gd")
const Sweep = preload("res://sword_sweep.gd")
const Combo = preload("res://sword_combo.gd")
const DT := 1.0 / 60.0

var lab: Node2D
var course: Course
var checks := 0
var errors: Array[String] = []
var observations: Array[Dictionary] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	lab = Scene.instantiate()
	root.add_child(lab)
	lab.set_physics_process(false)
	course = lab.course
	for gate in course.entrances.get_children():
		var span := course.gate_span(gate)
		var x := (span.x + span.y) / 2.0
		for direction in [Vector2.UP, Vector2.DOWN]:
			await _scenario(str(gate.name), x, direction, true, 0.0)
			await _scenario(str(gate.name), x, direction, false, 8.0)
	await _scenario("NaturalSlope", 218, Vector2.UP, true, 15.0)
	await _scenario("StoneStairs", 411, Vector2.DOWN, true, 15.0)
	await _scenario("Cliff", 315, Vector2.UP, false, 0.0)
	await _scenario("Cliff", 315, Vector2.DOWN, false, 0.0)
	await _scenario("NaturalSlope", 218, Vector2.UP, true, 0.0, true)
	await _scenario("StoneStairs", 411, Vector2.DOWN, true, 0.0, true)
	print("CARLOS_P9_ELEVATION_DISPLACEMENT ", JSON.stringify({
		"checks": checks, "errors": errors, "cases": observations,
	}))
	lab.free()
	quit(0 if errors.is_empty() else 1)


func _scenario(gate: String, x: float, heading: Vector2, crosses: bool, wall_offset: float, full_tick := false) -> void:
	lab._reset()
	lab.combat.test_enemy_motion = true
	lab.combat.test_enemy_attacks = true
	await physics_frame
	var source := Course.LOW if heading == Vector2.UP else Course.HIGH
	var destination := 1 - source
	var seam_point := Vector2(x, course.seam)
	var start := seam_point - heading * 14.0
	var name := "%s %s wall %d" % [gate, "up" if source == Course.LOW else "down", wall_offset]
	if full_tick:
		name += " full tick"
	var target_index := 1 if gate == "StoneStairs" else 0
	var threat: Dictionary = lab.combat.threats[target_index]
	var target: CharacterBody2D = threat.actor
	var other: CharacterBody2D = lab.combat.threats[1 - target_index].actor
	_expect(course.place(other, Vector2(545, 105), Course.HIGH), name + " park other wolf")
	await physics_frame
	_expect(course.place(target, start, source), name + " place target")
	await physics_frame
	_expect(course.place(lab.player, start - heading * 24.0, source), name + " place swordsman")
	var wall: StaticBody2D
	if wall_offset > 0.0:
		var center := seam_point + heading * wall_offset
		wall = course.solid(Rect2(center - Vector2(16, 2), Vector2(32, 4)), Course.TERRAIN[destination])
	await physics_frame
	var hp: int = target.hp
	var old := _state(target)
	_expect(_hits_hurtbox(target, source) and not _hits_hurtbox(target, destination), name + " initial hurtbox filter")
	_expect(lab.combat.begin_special(heading), name + " real sword Q")
	_expect(lab.combat.sword_combo.state.move == Combo.FOCUS and lab.combat.sword_combo.state.version == Sweep.VERSION,
		name + " current sweep profile")
	for i in range(45):
		await physics_frame
		if full_tick:
			lab.combat.tick(DT)
		else:
			lab.combat._advance_sword_combo(DT)
		if target.hp < hp:
			break
	var current := _state(target)
	var position: Vector2 = target.global_position
	var expected := destination if crosses else source
	var travel := position.distance_to(start) if position.is_finite() else -1.0
	_expect(target.hp == hp - 4, name + " single real damage contact")
	_expect(position.is_equal_approx(threat.position), name + " threat position follows actor")
	_expect(position.is_finite() and course.floor_at(position) == expected, name + " feet finish on expected floor")
	_expect(course.level(target) == course.floor_at(position), name + " logical floor matches feet")
	_expect(target.collision_mask == course.body_mask(expected) and target.collision_layer == Course.MONSTER_BODY[expected],
		name + " body mask and layer match expected floor")
	_expect(target._hurtbox.collision_layer == Course.HURTBOX[expected] and target.z_index == expected * 2,
		name + " hurtbox and draw depth match expected floor")
	_expect(position.is_finite() and course.clear(target, position, position, course.body_mask(expected)), name + " destination footprint is clear")
	if wall_offset == 0.0 and crosses:
		_expect(is_equal_approx(travel, Sweep.PUSH_DISTANCE), name + " full unchanged shove")
	else:
		_expect(travel > 0.0 and travel < Sweep.PUSH_DISTANCE, name + " wall clips shove distance")
	await physics_frame
	var hit_low := position.is_finite() and _hits_hurtbox(target, Course.LOW)
	var hit_high := position.is_finite() and _hits_hurtbox(target, Course.HIGH)
	_expect(hit_low == (expected == Course.LOW) and hit_high == (expected == Course.HIGH),
		name + " physics queries hit only the expected hurtbox layer")
	if position.is_finite() and course.level(target) == course.floor_at(position):
		lab.combat.tick(DT)
	_expect(target.hp == hp - 4 and target.global_position.is_equal_approx(position),
		name + " following tick does not repeat contact or repair state")
	observations.append({
		"case": name, "expected_level": expected, "before": old, "after": current,
		"travel_px": snappedf(travel, 0.001), "hp_loss": hp - target.hp,
		"low_hurtbox_hit": hit_low, "high_hurtbox_hit": hit_high,
	})
	if is_instance_valid(wall):
		wall.free()


func _state(actor: CharacterBody2D) -> Dictionary:
	var point := actor.global_position
	return {"point": [point.x, point.y] if point.is_finite() else null,
		"projected_floor": course.floor_at(point) if point.is_finite() else null, "logical_level": course.level(actor),
		"body_mask": actor.collision_mask, "body_layer": actor.collision_layer,
		"hurtbox_layer": actor._hurtbox.collision_layer, "z": actor.z_index}


func _hits_hurtbox(actor: CharacterBody2D, floor_id: int) -> bool:
	var query := PhysicsPointQueryParameters2D.new()
	query.position = actor._hurtbox.get_child(0).global_position
	query.collision_mask = Course.HURTBOX[floor_id]
	query.collide_with_bodies = false
	query.collide_with_areas = true
	for hit in actor.get_world_2d().direct_space_state.intersect_point(query):
		if hit.collider == actor._hurtbox:
			return true
	return false


func _expect(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		errors.append(label)
		print("FAIL: ", label)