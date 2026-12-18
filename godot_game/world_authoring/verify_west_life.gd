extends SceneTree

const Game := preload("res://game.tscn")
const Routes := preload("res://horse_routes.gd")
const Region := &"central_west"

var errors: Array[String] = []
var checks := 0
var metrics := {}

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		errors.append(message)

func run() -> void:
	var game := Game.instantiate()
	game.boot_mode = &"fresh"
	game.character_id = "p9-west-life-contract"
	game.persistence_enabled = false
	root.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	game.clock.set_process(false)
	game.player.position = Vector2(-510, 355)
	game.stream.update_position(game.player.position)
	check(game.stream.ensure_region(Region), "load West")
	await physics_frame
	await physics_frame
	var life: Node = game._west_life
	if life == null or life.buildings.size() < 2 or life.residents.size() != 3:
		check(false, "expected mill, home and three reachable resident routes")
		if life != null:
			metrics["buildings"] = life.buildings.size()
			metrics["residents"] = life.residents.size()
		finish(game)
		return
	var mill: Node2D
	for building in life.buildings:
		check(not Routes.segment_clear(building.get_node("Solid/Footprint").global_position, building.get_node("Solid/Footprint").global_position, 0.0), "landmark footprint blocks offline navigation")
		if building.is_in_group("central_west_mill"):
			mill = building
	var wheel := mill.get_node("Wheel") as Sprite2D
	var sound := mill.get_node("Drive") as AudioStreamPlayer2D
	check(not sound.playing, "preloading West does not start an inaudible loop")
	life.present(game.player.position, Color.WHITE, 0.1)
	check(sound.playing and sound.max_distance == 150.0 and sound.stream.loop_mode == AudioStreamWAV.LOOP_FORWARD, "local audio plays on a loop")
	for tier in 3:
		game._set_slice_quality(tier)
		var before := wheel.rotation
		life.present(game.player.position, Color.WHITE, 0.25)
		check(absf(wheel.rotation - before) > 0.20, "wheel rotates on tier %d" % tier)
		for water in life.waters:
			check(water.profile == tier and water._published > 0.0, "shared water advances on tier %d" % tier)
	check(not mill.get_node("Window").visible, "window does not glow during daytime")
	life.present(game.player.position, Color(0.49, 0.56, 0.78), 0.25)
	check(mill.get_node("Window").visible, "night lights the mill window")
	life.present(Vector2(-70, 300), Color.WHITE, 0.1)
	check(not sound.playing, "walking beyond the audible range stops playback")
	var actors_at_start: int = game._actors.get_child_count()
	var operator: Node = life.residents[0]
	var morning: Node = life.residents[1]
	var afternoon: Node = life.residents[2]
	for resident in life.residents:
		var route: PackedVector2Array = resident.definition.route
		for leg in range(1, route.size()):
			check(Routes.segment_clear(route[leg - 1], route[leg]), "walkable resident route %s" % resident.definition.id)
		metrics[str(resident.definition.id) + "_route_px"] = path_length(route)
		metrics[str(resident.definition.id) + "_route"] = Array(route).map(func(point: Vector2) -> Array: return [point.x, point.y])

	for frame in 950:
		life.advance(9.5, 1, 1.0 / 60.0)
	check(operator.at_work and morning.at_work and afternoon.actor == null, "miller and first visitor walk to work during their shared morning")
	for frame in 650:
		life.advance(13.0, 1, 1.0 / 60.0)
	check(operator.at_work and morning.actor == null and morning.at_home, "first farmer returns to field after visit")
	life.advance(9.5, 2, 1.0 / 60.0)
	check(morning.actor == null, "morning visit is skipped on the following day")
	for frame in 650:
		life.advance(15.3, 3, 1.0 / 60.0)
	check(afternoon.at_work and morning.actor == null, "afternoon visitor reaches mill on its scheduled day")
	for frame in 950:
		life.advance(21.0, 3, 1.0 / 60.0)
	check(operator.at_home and operator.actor == null and afternoon.at_home and afternoon.actor == null, "operator returns home and both routes finish before night")
	check(game._actors.get_child_count() == actors_at_start, "no extra actor nodes after shifts")
	life.advance(9.5, 1, 1.0 / 60.0)
	var operator_actor: Node = operator.actor
	game.stream.update_position(Vector2(790, 306))
	check(game._west_life == null and not game.stream.loaded.has(Region), "West releases its live services on unload")
	await process_frame
	check(not is_instance_valid(operator_actor) and not is_instance_valid(sound), "walking actors and looping audio are freed on unload")
	check(game.stream.ensure_region(Region) and game._west_life != null and game._west_life.residents.size() == 3, "reloading recreates one set of schedules")
	check(not game.residents.has(&"west_miller") and game.world_audit().valid, "ambient schedules preserve the saved settlement and its economy")
	await process_frame
	finish(game)

func path_length(path: PackedVector2Array) -> float:
	var length := 0.0
	for leg in range(1, path.size()):
		length += path[leg].distance_to(path[leg - 1])
	return length

func finish(game: Node) -> void:
	var deadline := Time.get_ticks_msec() + 5000
	while Time.get_ticks_msec() < deadline:
		game.stream.update_position(Vector2(790, 306))
		if game.stream._requested.is_empty():
			break
		await process_frame
	check(game.stream._requested.is_empty(), "background region loads finish before test shutdown")
	game.free()
	await process_frame
	print("CARLOS_P9_WEST_LIFE ", JSON.stringify({"checks": checks, "errors": errors, "metrics": metrics}))
	quit(1 if not errors.is_empty() else 0)
