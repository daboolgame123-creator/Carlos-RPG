extends SceneTree
## P9-ELEVATION-00: isolated proof, not the product movement or save contract.
## Bits are illustrative and MUST be audited before integration.
const TERRAIN_LOW := 1 << 8
const TERRAIN_HIGH := 1 << 9
const ACTOR_LOW := 1 << 10
const ACTOR_HIGH := 1 << 11
const GATE_X := 100.0
const GATE_Y_MIN := 60.0
const GATE_Y_MAX := 100.0
const LOW := 0
const HIGH := 1
var checks := 0
var failures := 0
var lab: Node2D

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: ", label)
	else:
		print("PASS: ", label)

func actor_layer(level: int) -> int:
	return ACTOR_LOW if level == LOW else ACTOR_HIGH

func terrain_layer(level: int) -> int:
	return TERRAIN_LOW if level == LOW else TERRAIN_HIGH

func set_level(actor: CharacterBody2D, level: int) -> void:
	actor.collision_layer = actor_layer(level)
	actor.collision_mask = terrain_layer(level) | actor_layer(level)
	actor.set_meta("level", level)
	# Display order is independent of the physics filtering.
	actor.z_index = level

func level_after_move(before: Vector2, after: Vector2, level: int) -> int:
	# Crossing the gate, not merely occupying its rectangle, changes level.
	# Use actual swept movement endpoints; a blocked move cannot change floor.
	if before.x == after.x:
		return level
	var ascending := level == LOW and before.x < GATE_X and after.x >= GATE_X
	var descending := level == HIGH and before.x >= GATE_X and after.x < GATE_X
	if not ascending and not descending:
		return level
	var t := (GATE_X - before.x) / (after.x - before.x)
	var y := lerpf(before.y, after.y, t)
	if y < GATE_Y_MIN or y > GATE_Y_MAX:
		return level
	return HIGH if ascending else LOW

func box_shape(body: CollisionObject2D, size: Vector2) -> void:
	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = size
	shape.shape = rect
	body.add_child(shape)

func wall(at: Vector2, level: int) -> StaticBody2D:
	var body := StaticBody2D.new()
	body.position = at
	body.collision_layer = terrain_layer(level)
	body.collision_mask = 0
	box_shape(body, Vector2(10, 30))
	lab.add_child(body)
	return body

func make_actor(at: Vector2, level: int) -> CharacterBody2D:
	var body := CharacterBody2D.new()
	body.position = at
	set_level(body, level)
	box_shape(body, Vector2(6, 6))
	lab.add_child(body)
	return body

func shot(from: Vector2, to: Vector2, level: int) -> Object:
	var mask := terrain_layer(level) | actor_layer(level)
	var q := PhysicsRayQueryParameters2D.create(from, to, mask)
	var result := lab.get_world_2d().direct_space_state.intersect_ray(q)
	return result.get("collider")

func _run() -> void:
	lab = Node2D.new()
	root.add_child(lab)
	# Overlapping projected coordinates: floors use different masks.
	var bottom_wall := wall(Vector2(200, 20), LOW)
	var top_wall := wall(Vector2(200, 120), HIGH)
	var bottom_actor := make_actor(Vector2(170, 20), LOW)
	var top_actor := make_actor(Vector2(170, 120), HIGH)
	var bottom_pass := make_actor(Vector2(170, 120), LOW)
	var top_pass := make_actor(Vector2(170, 20), HIGH)
	var low_target := make_actor(Vector2(300, 20), LOW)
	var high_target := make_actor(Vector2(300, 20), HIGH)
	await physics_frame
	await physics_frame
	check(bottom_actor.move_and_collide(Vector2(60, 0)) != null, "lower actor blocked by lower terrain")
	check(bottom_actor.position.x < 200, "lower actor stays before wall")
	check(top_actor.move_and_collide(Vector2(60, 0)) != null, "upper actor blocked by upper terrain")
	check(bottom_pass.move_and_collide(Vector2(60, 0)) == null, "lower actor passes under upper wall")
	check(top_pass.move_and_collide(Vector2(60, 0)) == null, "upper actor passes above lower wall")
	check(is_equal_approx(bottom_pass.position.x, 230.0), "lower passage travels full distance")
	check(is_equal_approx(top_pass.position.x, 230.0), "upper passage travels full distance")
	# A projectile ray cannot confuse two targets at exactly the same XY.
	check(shot(Vector2(270, 20), Vector2(330, 20), LOW) == low_target, "lower ray selects lower target")
	check(shot(Vector2(270, 20), Vector2(330, 20), HIGH) == high_target, "upper ray selects upper target")
	check(shot(Vector2(180, 131), Vector2(215, 131), HIGH) == top_wall, "upper ray respects upper wall")
	check(shot(Vector2(180, 131), Vector2(215, 131), LOW) == null, "lower ray ignores upper obstruction")
	check(shot(Vector2(180, 31), Vector2(215, 31), LOW) == bottom_wall, "lower ray respects lower wall")
	check(shot(Vector2(180, 31), Vector2(215, 31), HIGH) == null, "upper ray ignores lower wall")
	# Check gate crossing using real CharacterBody2D movement and level state.
	var walker := make_actor(Vector2(80, 80), LOW)
	await physics_frame
	await physics_frame
	var before := walker.position
	walker.move_and_collide(Vector2(40, 0))
	set_level(walker, level_after_move(before, walker.position, LOW))
	check(walker.get_meta("level") == HIGH, "ascending gate updates level")
	check(walker.collision_mask == TERRAIN_HIGH | ACTOR_HIGH, "ascending updates collision filter")
	before = walker.position
	walker.move_and_collide(Vector2(-40, 0))
	set_level(walker, level_after_move(before, walker.position, HIGH))
	check(walker.get_meta("level") == LOW, "descending gate restores level")
	check(walker.collision_mask == TERRAIN_LOW | ACTOR_LOW, "descending restores collision filter")
	check(level_after_move(Vector2(80, 40), Vector2(120, 40), LOW) == LOW, "side crossing is not a ramp")
	check(level_after_move(Vector2(80, 40), Vector2(120, 120), LOW) == HIGH, "diagonal crossing samples actual gate intersection")
	check(level_after_move(Vector2(90, 80), Vector2(99, 80), LOW) == LOW, "stopped before gate leaves level unchanged")
	check(level_after_move(Vector2(100, 80), Vector2(100, 80), HIGH) == HIGH, "standing on gate does not oscillate")
	check(level_after_move(Vector2(80, 80), Vector2(100, 80), LOW) == HIGH, "exact arrival transitions once")
	check(level_after_move(Vector2(100, 80), Vector2(99, 80), HIGH) == LOW, "reversing at gate returns to low")
	# Data proof only: same projected position is not enough to identify a floor.
	var snapshot := {"x": 120.0, "y": 80.0, "level": HIGH}
	var restored = JSON.parse_string(JSON.stringify(snapshot))
	check(restored is Dictionary and int(restored.get("level", -1)) == HIGH, "JSON round trip preserves logical floor")
	print("P9-ELEVATION-00: %d/%d checks passed" % [checks - failures, checks])
	quit(1 if failures else 0)
