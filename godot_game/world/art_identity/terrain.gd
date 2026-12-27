extends RefCounted
## The runtime uses unprojected ground units. Only presentation uses the 40° plate.
const ID := &"art_identity"
const REGION_PATH := "res://world/art_identity/region.tres"
const ROOT := "res://world/art_identity/"
const ORIGIN := Vector2(600, 1580)
const UNITS := 20.0
const EXTENT := Vector2(418, 234)
const BOUNDS := Rect2(ORIGIN - EXTENT, EXTENT * 2)
const START := ORIGIN + Vector2(-2.75, 5.22) * UNITS
const WOLF_STARTS := [Vector2(2.78, -5.36), Vector2(5.22, -4.16), Vector2(5.45, -7.32)]
const SIN_PITCH := 0.6427876096865394
const COS_PITCH := 0.766044443118978
const PLATE_SIZE := Vector2(880, 550)
const CAMERA_HEIGHT := 0.95
const PLATE_CENTER := ORIGIN - Vector2(0, CAMERA_HEIGHT * COS_PITCH * UNITS)
const PLANT_STEP := 0.30
const REACH_DELTA := 0.46
const PROBE_STEP := 4.0
const PROFILES := ["day", "dusk", "night"]

var layout: Dictionary
var samples: PackedFloat32Array
var authored_shapes: Array[Dictionary] = []


func _init() -> void:
	layout = JSON.parse_string(FileAccess.get_file_as_string(ROOT + "layout.json"))
	samples = FileAccess.get_file_as_bytes(ROOT + "elevations.bin").to_float32_array()


static func world_from_source(point: Vector2) -> Vector2:
	return ORIGIN + Vector2(point.x, -point.y) * UNITS


static func source_from_world(point: Vector2) -> Vector2:
	var local := (point - ORIGIN) / UNITS
	return Vector2(local.x, -local.y)


func height_at(point: Vector2) -> float:
	var p := source_from_world(point)
	var extent := Vector2(float(layout.extent[0]), float(layout.extent[1]))
	var cell_position := (p.clamp(-extent + Vector2.ONE * 0.001, extent - Vector2.ONE * 0.001) + extent) / float(layout.spacing)
	var cell := Vector2i(cell_position.floor())
	var mix := cell_position - Vector2(cell)
	var columns := int(layout.shape[0])
	var i := cell.y * columns + cell.x
	var z := samples[i] * (1.0 - maxf(mix.x, mix.y)) + samples[i + columns + 1] * minf(mix.x, mix.y)
	z += samples[i + (1 if mix.x >= mix.y else columns)] * absf(mix.x - mix.y)
	var stairs: Array = layout.stairs
	var step := floori((p.y - float(stairs[2])) / float(stairs[3]))
	if absf(p.x - float(stairs[0])) < float(stairs[1]) * 0.5 and step >= 0 and step < int(stairs[5]):
		z = maxf(z, float(stairs[4]) * (step + 1))
	return z


func project(point: Vector2, height_offset := 0.0) -> Vector2:
	var local := point - ORIGIN
	return ORIGIN + Vector2(local.x, local.y * SIN_PITCH - (height_at(point) + height_offset) * COS_PITCH * UNITS)


func unproject(visual: Vector2, height_offset := 0.0) -> Vector2:
	# Orthographic X survives projection. Walk the vertical ray from the
	# near side and stop at its first intersection with the terrain.
	var x := clampf(visual.x, BOUNDS.position.x, BOUNDS.end.x)
	var last := Vector2(x, BOUNDS.end.y)
	var previous := project(last, height_offset).y - visual.y
	var step := float(layout.spacing) * UNITS * 0.5
	while last.y > BOUNDS.position.y:
		var next := Vector2(x, maxf(last.y - step, BOUNDS.position.y))
		var value := project(next, height_offset).y - visual.y
		if previous >= 0.0 and value <= 0.0:
			for iteration in range(10):
				var midpoint := last.lerp(next, 0.5)
				if project(midpoint, height_offset).y > visual.y:
					last = midpoint
				else:
					next = midpoint
			return next
		last = next
		previous = value
	var world_y := ORIGIN.y + (visual.y - ORIGIN.y + height_offset * COS_PITCH * UNITS) / SIN_PITCH
	return Vector2(x, clampf(world_y, BOUNDS.position.y, BOUNDS.end.y))


func clear_placement(point: Vector2, radius: float) -> bool:
	if not BOUNDS.grow(-radius).has_point(point):
		return false
	for entry in authored_shapes:
		var local: Vector2 = entry.transform.affine_inverse() * point
		if entry.shape is CircleShape2D:
			var span: float = radius + entry.shape.radius
			if local.length_squared() <= span * span:
				return false
		else:
			var half: Vector2 = entry.shape.size * 0.5
			if local.distance_squared_to(local.clamp(-half, half)) <= radius * radius:
				return false
	return true


func placement_blocked(point: Vector2, radius: float) -> bool:
	return BOUNDS.has_point(point) and not clear_placement(point, radius)


func clear_reach(from: Vector2, to: Vector2) -> bool:
	if not BOUNDS.has_point(from) or not BOUNDS.has_point(to):
		return false
	var start := height_at(from)
	var finish := height_at(to)
	if absf(start - finish) > REACH_DELTA:
		return false
	var steps := maxi(8, ceili(from.distance_to(to) / PROBE_STEP))
	for i in range(1, steps):
		var fraction := float(i) / steps
		if height_at(from.lerp(to, fraction)) - lerpf(start, finish, fraction) > 0.40:
			return false
	return true


func clear_walk(from: Vector2, to: Vector2) -> bool:
	if not BOUNDS.has_point(to):
		return false
	var steps := maxi(1, ceili(from.distance_to(to) / PROBE_STEP))
	var previous := height_at(from)
	for i in range(1, steps + 1):
		var next := height_at(from.lerp(to, float(i) / steps))
		if absf(previous - next) > PLANT_STEP:
			return false
		previous = next
	return true


func drive(actor: CharacterBody2D, delta: float) -> void:
	if not BOUNDS.has_point(actor.global_position):
		actor.move_and_slide()
		return
	var motion := actor.velocity * delta
	if motion.is_zero_approx():
		return
	var start := actor.global_position
	if clear_walk(start, start + motion):
		actor.move_and_slide()
		if clear_walk(start, actor.global_position):
			return
		actor.global_position = start
	# A rejected slope still permits movement along the side of it.
	for component in [Vector2(motion.x, 0), Vector2(0, motion.y)]:
		if not component.is_zero_approx() and clear_walk(actor.global_position, actor.global_position + component):
			actor.move_and_collide(component)
	if not clear_walk(start, actor.global_position):
		actor.global_position = start


func profile(hours: float) -> int:
	var hour := fposmod(hours, 24.0)
	if hour >= 20.0 or hour < 6.0:
		return 2
	return 1 if hour >= 17.0 else 0


func arrow_limit(from: Vector2, to: Vector2, launch_z: float, offset: Vector2) -> float:
	var steps := maxi(1, ceili(from.distance_to(to) / PROBE_STEP))
	for i in range(1, steps + 1):
		var fraction := float(i) / steps
		var foot := from.lerp(to, fraction) - offset
		if not BOUNDS.has_point(foot) or height_at(foot) > launch_z:
			return float(i - 1) / steps
	return 1.0
