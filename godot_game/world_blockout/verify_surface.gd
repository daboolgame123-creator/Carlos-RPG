extends SceneTree

const Surface = preload("res://world_blockout/surface.tscn")
const Plan = preload("res://world_blockout/surface_plan.gd")
const Store = preload("res://save_store.gd")
const CLEAR_TOWERS := ["tower_01", "tower_02", "tower_03"]
const DELTA := 1.0 / 60.0

var world: Node2D
var plan: RefCounted
var errors: Array[String] = []
var checks := 0
var route_units := 0.0
var stage_metrics := {}
var initial_us: int

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	if OS.get_environment("CARLOS_BLOCKOUT_TEST") != "1":
		push_error("Run with a disposable user data directory and CARLOS_BLOCKOUT_TEST=1")
		quit(2)
		return
	var old_store := Store.new()
	var primary := "user://saves/" + Store.PRIMARY
	var original_digest := FileAccess.get_sha256(primary) if old_store.has_primary() else ""
	initial_us = Time.get_ticks_usec()
	world = Surface.instantiate()
	root.add_child(world)
	world.set_physics_process(false)
	plan = world.stream.plan
	stage_metrics.startup_ms = (Time.get_ticks_usec() - initial_us) / 1000.0
	_check(plan.bounds.size == Vector2(75000, 75000), "world extent")
	_check(plan.sites.size() == 149 and plan.regions.size() == 5, "plan sites and regions")
	_check(plan.bridges.size() == 4, "four distinct bridge decks")
	_check(world.player.position == plan.site_position("oak"), "fresh Oak spawn")
	_check(world.stream.loaded.size() == 1, "one startup chunk")
	var coordinates := {}
	var blocked_sites: Array[String] = []
	for id in plan.sites:
		var at: Vector2 = plan.site_position(id)
		_check(not coordinates.has(at) and not plan.region_at(at).is_empty(), "mapped site " + id)
		coordinates[at] = true
		if not plan.is_clear(at, CLEAR_TOWERS):
			blocked_sites.append(id)
		_check(plan.is_clear(plan.sites[id].access_position, CLEAR_TOWERS), "approachable site " + id)
	for id in plan.routes:
		_audit_path(id, plan.routes[id], CLEAR_TOWERS)
	for id in plan.secret_routes:
		_audit_path(id, plan.secret_routes[id], [])
	for index in plan.slopes.size():
		_audit_path("slope %d" % index, plan.slopes[index], [])
	for river in plan.bridges:
		var deck: PackedVector2Array = plan.bridges[river]
		var middle := (deck[0] + deck[1]) * 0.5
		var heading := (deck[1] - deck[0]).normalized()
		await _place(middle - heading * 180.0)
		await _drive_to(middle + heading * 180.0)
		_check(world.player.position.distance_to(middle + heading * 180.0) < 3.0, "physical bridge " + river)
	var creek: PackedVector2Array = plan.points(plan.source.waterways.rivers[0].points)
	var across := creek[4].direction_to(creek[5]).orthogonal()
	var water := creek[4].lerp(creek[5], 0.40)
	await _place(water + across * 182)
	await _drive_to(water - across * 182)
	_check((world.player.position - water).dot(across) > 100, "physical river prevents swimming")
	var shore: Vector2 = plan.point(plan.source.surface_world.coast[0]).lerp(
		plan.point(plan.source.surface_world.coast[1]), 0.5)
	await _place(shore + Vector2.RIGHT * 100)
	await _drive_to(shore - Vector2.RIGHT * 100)
	_check(world.player.position.x > shore.x, "physical coast prevents swimming")
	var lake: Vector2 = plan.point(plan.source.waterways.lakes[2].center)
	var lakeside := lake + Vector2.RIGHT * 1880.0
	await _place(lakeside)
	await _drive_to(lake + Vector2.RIGHT * 1610.0)
	_check(world.player.position.distance_to(lake) > 1750.0, "physical lake prevents swimming")
	_check(not plan.is_clear(Vector2(-4, 20), []), "world rejects out-of-bounds position")

	for i in plan.slopes.size():
		var ramp: PackedVector2Array = plan.slopes[i]
		await _place(ramp[0])
		await _drive_to(ramp[1])
		_check(world.player.position.distance_to(ramp[1]) < 3.0, "physical slope %d permits ascent" % i)
		await _drive_to(ramp[0])
		_check(world.player.position.distance_to(ramp[0]) < 3.0, "physical slope %d permits descent" % i)
	var slope: PackedVector2Array = plan.slopes[0]
	var center := slope[1] - Vector2(0, 230)
	var cliffside := center + Vector2.LEFT * 710.0
	await _place(cliffside)
	await _drive_to(center + Vector2.LEFT * 450.0)
	_check(world.player.position.x < center.x - 630.0, "physical cliff prevents direct ascent")

	var gate: Vector2 = plan.gate
	_check(not plan.opens_gate(["tower_02", "tower_03", "tower_04"]), "three optional towers fail")
	_check(not plan.opens_gate(["tower_01", "tower_02", "tower_02"]), "duplicate optional tower fails")
	_check(not plan.opens_gate(["tower_01", "tower_02", "tower_08"]), "northern tower cannot substitute")
	await _place(gate + Vector2.DOWN * 145.0)
	await _drive_to(gate + Vector2.UP * 145.0)
	_check(world.player.position.y > gate.y, "physical closed gate blocks")
	for id in plan.secret_routes:
		var path: PackedVector2Array = plan.secret_routes[id]
		var crossing: Vector2
		for i in range(1, path.size()):
			for j in range(1, plan.wall.size()):
				var hit: Variant = Geometry2D.segment_intersects_segment(
					path[i - 1], path[i], plan.wall[j - 1], plan.wall[j])
				if hit != null:
					crossing = hit
		var heading: Vector2 = plan._nearest_heading(crossing, path)
		await _place(crossing - heading * 140.0)
		await _drive_to(crossing + heading * 140.0)
		_check(world.player.position.distance_to(crossing + heading * 140.0) < 3.0,
			"physical independent pass " + id)

	for id in CLEAR_TOWERS:
		await _place(plan.site_position(id))
		_check(world.interact(), "visit and activate " + id)
		_check(not world.interact(), "duplicate interaction rejected " + id)
	await _place(gate + Vector2.DOWN * 145.0)
	await _drive_to(gate + Vector2.UP * 145.0)
	_check(world.player.position.y < gate.y - 140, "physical gate opens")
	var checkpoint: Vector2 = world.player.position
	_check(world.save_checkpoint().ok, "separate checkpoint writes")
	_check(not world.store.write({"rules": &"CARLOS_GODOT_06", "kind": "surface-blockout-01",
		"position": [-999, 100], "towers": CLEAR_TOWERS}).ok, "out-of-world save rejected")
	var original_after := FileAccess.get_sha256(primary) if old_store.has_primary() else ""
	_check(original_digest == original_after, "original primary unchanged")
	world.queue_free()
	await process_frame
	world = Surface.instantiate()
	root.add_child(world)
	world.set_physics_process(false)
	plan = world.stream.plan
	_check(world.player.position.is_equal_approx(checkpoint) and world.towers == CLEAR_TOWERS, "checkpoint restores gate progress and exact position")
	var road_distance := 0.0
	var route_regions := {}
	for id in plan.routes:
		var path: PackedVector2Array = plan.routes[id]
		await _place(path[0])
		for i in range(1, path.size()):
			road_distance += await _drive_road_segment(path[i], route_regions)
			_check(world.player.position.distance_to(path[i]) < 2.0, "physical road segment %s/%d" % [id, i])
	_check(route_regions.size() == 5, "physical road travel visits five regions")
	stage_metrics.physical_road_units = roundi(road_distance)
	stage_metrics.physical_regions = route_regions.keys()

	var walked_start := Vector2(18410, 38750)
	var walked_end := walked_start + Vector2.RIGHT * 140.0
	await _place(walked_start)
	await _drive_to(walked_end)
	_check(world.player.position.distance_to(walked_end) < 3.0, "normal movement crosses chunk seam")
	var state_before: Vector2 = world.player.position
	var test_begin := Time.get_ticks_usec()
	var mount_samples: Array[float] = []
	var memory_before := OS.get_static_memory_usage()
	var memory_peak := memory_before
	var width := ceili(plan.bounds.size.x / Plan.CHUNK)
	var height := ceili(plan.bounds.size.y / Plan.CHUNK)
	var visited := {}
	for row in height:
		for scan in width:
			var col := scan if row % 2 == 0 else width - 1 - scan
			var tile := Vector2i(col, row)
			var at: Vector2 = plan.tile_bounds(tile).get_center()
			await process_frame
			var started := Time.get_ticks_usec()
			var before: int = world.stream.mounted_count
			world.stream.update_position(at)
			if before != world.stream.mounted_count:
				mount_samples.append((Time.get_ticks_usec() - started) / 1000.0)
			_check(world.stream.contains_loaded_point(at), "streamed tile %s" % tile)
			_check(world.stream.mounted_count - before <= 1 and world.stream.loaded.size() <= 9,
				"stream budget %s" % tile)
			visited[tile] = true
			memory_peak = maxi(memory_peak, OS.get_static_memory_usage())
	_check(world.player.position == state_before, "stream scan does not change player state")
	await process_frame
	stage_metrics.tiles = visited.size()
	stage_metrics.blocked_sites = blocked_sites
	stage_metrics.scan_ms = (Time.get_ticks_usec() - test_begin) / 1000.0
	stage_metrics.engine_memory_start_bytes = memory_before
	stage_metrics.engine_memory_peak_bytes = memory_peak
	stage_metrics.engine_memory_end_bytes = OS.get_static_memory_usage()
	stage_metrics.resident_peak = world.stream.max_loaded
	stage_metrics.activations = world.stream.mounted_count
	stage_metrics.evictions = world.stream.evicted_count
	stage_metrics.mount_worst_ms = world.stream.activation_max_ms
	stage_metrics.update_worst_ms = world.stream.update_max_ms
	mount_samples.sort()
	stage_metrics.update_with_mount_p95_ms = mount_samples[floori((mount_samples.size() - 1) * 0.95)] if not mount_samples.is_empty() else -1
	stage_metrics.path_units = roundi(route_units)
	stage_metrics.checks = checks
	stage_metrics.errors = errors
	print("CARLOS_P9_SURFACE ", "PASS" if errors.is_empty() else "FAIL", " ", JSON.stringify(stage_metrics))
	quit(0 if errors.is_empty() else 1)

func _audit_path(id: String, path: PackedVector2Array, active_towers: Array) -> void:
	var issue := ""
	for i in range(1, path.size()):
		var length := path[i - 1].distance_to(path[i])
		route_units += length
		var samples := ceili(length / 22.0)
		for index in samples + 1:
			var at := path[i - 1].lerp(path[i], float(index) / samples)
			for offset in [Vector2.ZERO, Vector2.LEFT * 8, Vector2.RIGHT * 8, Vector2.UP * 8, Vector2.DOWN * 8]:
				if issue.is_empty() and not plan.is_clear(at + offset, active_towers):
					issue = " blocked at %s" % at
	_check(issue.is_empty(), "centerline " + id + issue)

func _place(at: Vector2) -> void:
	world.player.position = at
	world.player.reset_physics_interpolation()
	for i in 10:
		await physics_frame
		world.stream.update_position(at)
	await physics_frame

func _drive_to(at: Vector2) -> void:
	var previous := Vector2.INF
	var stationary := 0
	for i in range(600):
		await physics_frame
		var current: Vector2 = world.player.position
		if current.distance_to(at) < 1.8:
			return
		world.step(current.direction_to(at), false, DELTA)
		if current.distance_to(previous) < 0.01:
			stationary += 1
			if stationary >= 12:
				return
		else:
			stationary = 0
		previous = current

func _drive_road_segment(at: Vector2, visited_regions: Dictionary) -> float:
	# Tick the same CharacterBody2D and streamer faster than normal to cover
	# the full road network. Bridge, cliff and gate probes also run at walk speed.
	const SPEED := 1200.0
	var traveled := 0.0
	var remaining: float = world.player.position.distance_to(at)
	var ticks := ceili(remaining / (SPEED * DELTA)) + 20
	for i in ticks:
		await physics_frame
		var before: Vector2 = world.player.position
		remaining = before.distance_to(at)
		if remaining < 1.0:
			break
		world.stream.update_position(before)
		visited_regions[plan.region_at(before)] = true
		if world.stream.contains_loaded_point(before.move_toward(at, SPEED * DELTA)):
			world.player.drive(before.direction_to(at), minf(SPEED, remaining / DELTA), DELTA)
		traveled += before.distance_to(world.player.position)
	return traveled

func _check(passed: bool, description: String) -> void:
	checks += 1
	if not passed:
		errors.append(description)
		print("CHECK FAILED: ", description)
