extends SceneTree

const Resident = preload("res://resident.gd")
const WorkActivity = preload("res://work_activity.gd")
const Economy = preload("res://economy.gd")
const Trade = preload("res://market.gd")
const Stream = preload("res://region_stream.gd")

var _errors: Array[String] = []

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var actors := Node2D.new()
	root.add_child(actors)
	var resident := Resident.new()
	resident.configure(load("res://residents/hazem.tres"))
	root.add_child(resident)
	resident.set_activity(&"mine")
	resident.bind(actors)
	await process_frame
	var view = resident.actor.get_node("WorkActivity")
	_expect(view.activity == &"mine" and view.visible, "pending task not restored on bind")
	resident.bind(actors)
	_expect(actors.get_child_count() == 1, "duplicate resident view")
	var owned_children: int = view.get_child_count()
	for activity in WorkActivity.ACTIVITIES:
		resident.set_activity(activity)
		_expect(view.activity == activity and view.visible, "missing work visual: %s" % activity)
		for frame in range(24):
			view._on_frame()
		_expect(view.frame_index >= 0 and view.frame_index < 8, "animation frame escaped bound")
		_expect(view.get_child_count() == owned_children, "animation allocated extra nodes")
		await process_frame
	resident.set_activity(&"idle")
	_expect(not view.visible and view._timer.is_stopped(), "idle task still animates")
	resident.set_activity(&"smith")
	var before: Vector2 = resident.position
	var delivery := PackedVector2Array([before, before + Vector2(45, 0), before + Vector2(45, 45)])
	resident.follow_delivery(delivery)
	resident.unbind()
	_expect(resident.activity == &"smith" and resident.position == before, "unload changed task or position")
	_expect(resident.delivering and not resident.at_delivery_end, "unload lost delivery route")
	for step in range(12):
		var previous: Vector2 = resident.position
		resident.advance(22.0, 0.25)
		_expect(resident.position.distance_to(previous) <= 45.0 * 0.25 + 0.001, "delivery exceeded walking speed")
	_expect(resident.at_delivery_end and resident.position == delivery[-1], "unloaded worker failed to walk delivery route")
	resident.advance(22.0, 1.0)
	_expect(resident.delivering and resident.at_delivery_end, "delivery did not hold endpoint for settlement")
	resident.release_delivery()
	_expect(not resident.delivering and not resident.at_delivery_end, "delivery release failed")
	resident.bind(actors)
	view = resident.actor.get_node("WorkActivity")
	_expect(view.activity == &"smith" and view.visible, "work view was not rebuilt after unload")
	resident.set_activity(&"unknown")
	_expect(not view.visible and view.activity == &"idle", "unknown activity did not fail to idle")
	resident.unbind()
	resident.queue_free()
	actors.queue_free()
	await process_frame
	await _physical_delivery_paths()
	if _errors.is_empty():
		print("CARLOS_ACTIVITY_VERIFY PASS: seven work/need views, idle timer, bounded frames, unload/rebind, physical delivery/hold")
	else:
		for error in _errors:
			printerr(error)
	quit(0 if _errors.is_empty() else 1)

func _physical_delivery_paths() -> void:
	var terrain := Node2D.new()
	root.add_child(terrain)
	for path in Stream.REGION_PATHS:
		var region: Resource = load(path)
		var chunk: Node2D = load(region.terrain_scene).instantiate()
		chunk.position = region.bounds.position
		terrain.add_child(chunk)
	var models := {}
	for id in [&"salma", &"adel", &"hazem", &"rashid", &"layla", &"faris", &"suhail", &"maryam"]:
		var model := Resident.new()
		model.configure(load("res://residents/%s.tres" % id))
		models[id] = model
	var economy := Economy.new()
	economy.configure(Trade.new(), models)
	var query := PhysicsShapeQueryParameters2D.new()
	var disc := CircleShape2D.new()
	disc.radius = 7.05
	query.shape = disc
	query.collision_mask = 1
	await physics_frame
	await physics_frame
	var sample_count := 0
	for profession in Economy.RECIPES:
		var id: StringName = Economy.RECIPES[profession].worker
		var model = models[id]
		# Walk the original routine first, so releasing the override exercises
		# its real worksite waypoint rather than a synthetic teleported index.
		for step in range(400):
			model.advance(12.0, 0.1)
			if model.at_work:
				break
		_expect(model.at_work, "original work route failed for %s" % id)
		var outbound: PackedVector2Array = economy._delivery_route(id, true)
		var clear := true
		for index in range(outbound.size() - 1):
			var distance: float = outbound[index].distance_to(outbound[index + 1])
			var steps := maxi(1, ceili(distance / 2.0))
			for step in range(steps + 1):
				var point: Vector2 = outbound[index].lerp(outbound[index + 1], float(step) / steps)
				query.transform = Transform2D(0.0, point)
				sample_count += 1
				if not terrain.get_world_2d().direct_space_state.intersect_shape(query, 1).is_empty():
					_expect(false, "blocked economic delivery path for %s at %s" % [id, point])
					clear = false
					break
			if not clear:
				break
		if not clear:
			continue
		var comparison := Resident.new()
		comparison.configure(model.definition)
		comparison.position = model.position
		root.add_child(model)
		model.bind(terrain)
		for outbound_direction in [true, false]:
			var route: PackedVector2Array = economy._delivery_route(id, outbound_direction)
			model.follow_delivery(route)
			comparison.follow_delivery(route)
			for frame in range(4000):
				await physics_frame
				model.advance(12.0, 1.0 / 60.0)
				comparison.advance(12.0, 1.0 / 60.0)
				if model.position.distance_to(comparison.position) > 0.1:
					_expect(false, "loaded/unloaded delivery diverged for %s at %s vs %s" % [id, model.position, comparison.position])
					break
				if model.at_delivery_end and comparison.at_delivery_end:
					break
			_expect(model.at_delivery_end, "loaded worker stalled on delivery for %s" % id)
			_expect(comparison.at_delivery_end, "unloaded worker stalled on delivery for %s" % id)
		model.release_delivery()
		model.advance(12.0, 1.0 / 60.0)
		_expect(model.at_work, "release lost original worksite waypoint for %s" % id)
		model.unbind()
		root.remove_child(model)
		comparison.free()
	for model in models.values():
		model.free()
	terrain.queue_free()
	await process_frame
	print("Economic delivery geometry: %d clearance samples across five worker return routes" % sample_count)

func _expect(condition: bool, message: String) -> void:
	if not condition:
		_errors.append(message)
