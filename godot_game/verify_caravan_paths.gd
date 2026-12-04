extends SceneTree

# A separate acceptance probe: real terrain clearance, model time partitioning,
# and a stationary player while traders cross into unloaded villages.
const Economy = preload("res://economy.gd")
const Trade = preload("res://market.gd")
const Resident = preload("res://resident.gd")
const Stream = preload("res://region_stream.gd")
const PEOPLE := [&"salma", &"adel", &"hazem", &"rashid", &"layla", &"faris", &"suhail", &"maryam"]
const STEP := 1.0 / 60.0

var _errors: Array[String] = []
var _checks := 0
var _terrain_samples := 0
var _facts: Array[Dictionary] = []

func _initialize() -> void:
	call_deferred("_run")

func _fixture() -> Dictionary:
	var models := {}
	for id in PEOPLE:
		var model := Resident.new()
		model.configure(load("res://residents/%s.tres" % id))
		models[id] = model
	var economy := Economy.new()
	economy.configure(Trade.new(), models, 7.7, true)
	return {"models": models, "economy": economy}

func _dispose(fixture: Dictionary) -> void:
	for model in fixture.models.values():
		model.free()

func _run() -> void:
	var fixture := _fixture()
	await _terrain_clearance(fixture.economy)
	_dispose(fixture)
	_partitioned_travel()
	await _stationary_player_and_views()
	if _errors.is_empty():
		print("CARLOS_CARAVAN_PATHS PASS checks=%d terrain_samples=%d" % [_checks, _terrain_samples])
	else:
		for error in _errors:
			printerr(error)
	quit(0 if _errors.is_empty() else 1)

func _terrain_clearance(economy) -> void:
	var terrain := Node2D.new()
	root.add_child(terrain)
	for path in Stream.REGION_PATHS:
		var region: Resource = load(path)
		var chunk: Node2D = load(region.terrain_scene).instantiate()
		chunk.position = region.bounds.position
		terrain.add_child(chunk)
	var query := PhysicsShapeQueryParameters2D.new()
	var disc := CircleShape2D.new()
	disc.radius = 7.05
	query.shape = disc
	query.collision_mask = 1
	await physics_frame
	await physics_frame
	for origin in Economy.MARKETS:
		for destination in Economy.MARKETS:
			if destination == origin:
				continue
			var path: PackedVector2Array = economy.caravan_route(origin, destination)
			_expect(path.size() >= 5 and path[0] == Economy.MARKETS[origin]
				and path[-1] == Economy.MARKETS[destination], "caravan route endpoints")
			var route_clear := true
			for index in range(path.size() - 1):
				var steps := maxi(1, ceili(path[index].distance_to(path[index + 1]) / 2.0))
				for step in range(steps + 1):
					var point := path[index].lerp(path[index + 1], float(step) / steps)
					query.transform = Transform2D(0.0, point)
					_terrain_samples += 1
					if not terrain.get_world_2d().direct_space_state.intersect_shape(query, 1).is_empty():
						_expect(false, "blocked caravan route %s to %s at %s" % [origin, destination, point])
						route_clear = false
						break
				if not route_clear:
					break
	terrain.queue_free()
	await process_frame

func _partitioned_travel() -> void:
	var coarse := _fixture()
	var fine := _fixture()
	for fixture in [coarse, fine]:
		for model in fixture.models.values():
			model.position = model.definition.route[-1]
		fixture.economy.advance(8.0)
	for id in coarse.economy.caravans:
		_expect(coarse.economy.caravans[id].traveling, "trader did not start physical exploration")
	coarse.economy.advance_travel(40.0)
	for step in range(400):
		var previous := {}
		for id in fine.economy.caravans:
			previous[id] = fine.economy.caravans[id].position
		fine.economy.advance_travel(0.1)
		for id in fine.economy.caravans:
			_expect(fine.economy.caravans[id].position.distance_to(previous[id]) <= 4.5001,
				"caravan exceeded physical walking speed")
	for id in coarse.economy.caravans:
		var first = coarse.economy.caravans[id]
		var second = fine.economy.caravans[id]
		_expect(first.position.distance_to(second.position) < 0.05
			and first.traveling == second.traveling and first.waypoint == second.waypoint,
			"caravan route changed with frame partition for %s" % id)
		_expect(first.position != Economy.MARKETS[first.destination], "partial trip teleported to destination")
	_expect(coarse.economy.audit().valid and fine.economy.audit().valid, "travel changed cash or materials")
	_dispose(coarse)
	_dispose(fine)

func _stationary_player_and_views() -> void:
	var game = load("res://game.tscn").instantiate()
	root.add_child(game)
	await physics_frame
	await physics_frame
	var player_start: Vector2 = game.player.position
	_expect(game.economy.caravans.size() == 2, "independent trader roster")
	_expect(game.world_audit().valid and game.world_audit().initial[&"copper"] == 624, "world capital with trader wallets")
	game.economy.fact.connect(func(entry: Dictionary) -> void:
		if entry.kind in [&"caravan_buy", &"caravan_sale", &"caravan_arrival"]:
			var model = game.economy.caravans[entry.details.worker]
			_expect(not model.traveling and model.position.distance_to(Economy.MARKETS[entry.village]) <= 0.1,
				"caravan fact transferred goods before physical market arrival")
			if entry.kind != &"caravan_arrival":
				_expect(game.residents[Economy.MERCHANTS[entry.village]].at_work,
					"caravan traded at an unstaffed market")
			if entry.kind == &"caravan_buy" and entry.details.has("expected_profit"):
				_expect(entry.details.expected_profit > 0 and entry.details.quote_hour <= entry.hour,
					"cargo purchase lacked a profitable remembered quote")
			_facts.append(entry.duplicate(true)))
	var watched: Dictionary = {}
	var left_view: Dictionary = {}
	for id in game.economy.caravans:
		watched[id] = game.economy.caravans[id].position
		left_view[id] = false
	for frame in range(12000):
		await physics_frame
		for id in game.economy.caravans:
			var model = game.economy.caravans[id]
			_expect(model.position.distance_to(watched[id]) <= 45.0 * STEP + 0.001,
				"frame-level trader teleport for %s" % id)
			watched[id] = model.position
			if not game.stream.loaded.has(game.stream.region_at(model.position).id):
				left_view[id] = true
				_expect(not game._caravan_views.has(id), "distant caravan retained an actor")
		if frame % 300 == 0:
			_expect(game.world_audit().valid, "stationary-world economic conservation")
			_expect(not game.stream.loaded.has(&"willow"), "trader forced remote village terrain to load")
		if _has_fact(&"caravan_buy") and _has_fact(&"caravan_sale"):
			break
	_expect(game.player.position == player_start and game.current_region == &"oak", "autonomy moved stationary player")
	_expect(_has_fact(&"caravan_buy") and _has_fact(&"caravan_sale"), "traders failed autonomous purchase/physical resale")
	_expect(left_view.values().has(true), "traders never crossed an unloaded region")
	_expect(game.stream.loaded.size() == 1 and game.world_audit().valid, "stationary player loaded world or lost balance")
	# Freeze the model while repeatedly rebuilding its disposable cosmetic views.
	game.set_physics_process(false)
	game.set_process(false)
	game.clock.set_process(false)
	var before: Dictionary = game._world_explained()
	var positions := {}
	for id in game.economy.caravans:
		positions[id] = game.economy.caravans[id].position
	var settled_nodes := 0
	for cycle in range(8):
		for region in [&"willow", &"forest", &"oak"]:
			game.stream.ensure_region(region)
			game._sync_caravan_views(0.0)
			await process_frame
			for id in game.economy.caravans:
				var visible_here: bool = game.stream.loaded.has(game.stream.region_at(positions[id]).id)
				_expect(game._caravan_views.has(id) == visible_here, "caravan bind/unbind ignored active region")
				_expect(game.economy.caravans[id].position == positions[id], "view loading moved caravan model")
				if visible_here:
					var actor = game._caravan_views[id]
					_expect(actor.collision_layer == 0 and actor.collision_mask == 0,
						"cosmetic trader acquired collision authority")
		if cycle == 0:
			settled_nodes = game._actors.get_child_count()
		else:
			_expect(game._actors.get_child_count() == settled_nodes, "streaming leaked caravan or resident actors")
	_expect(game._world_explained() == before and game.world_audit().valid, "view lifecycle changed economic state")
	await _combat_world_audit(game)
	game.queue_free()
	await process_frame
	print("Stationary player: %d observed caravan arrival/buy/sale facts; view churn and combat audit passed" % _facts.size())

func _has_fact(kind: StringName) -> bool:
	for entry in _facts:
		if entry.kind == kind:
			return true
	return false

func _combat_world_audit(game) -> void:
	game.stream.ensure_region(&"forest")
	await physics_frame
	await physics_frame
	var wolf: Dictionary = game.combat.threats[0]
	game.player.position = wolf.position - Vector2(25, 0)
	game.player.reset_physics_interpolation()
	var owned: int = game.trade.player[&"hide"]
	for frame in range(180):
		game.combat.attack((wolf.actor.position - game.player.position).normalized())
		game.combat.tick(STEP)
		if wolf.actor.hp == 0:
			break
		await physics_frame
	_expect(wolf.actor.hp == 0, "world audit probe failed actual sword kill")
	_expect(game.combat.collect_loot() and game.trade.player[&"hide"] == owned + 1,
		"world audit probe failed finite loot collection")
	_expect(not game.combat.collect_loot() and game.world_audit().valid,
		"combat drop duplicated or broke full economy audit")

func _expect(condition: bool, message: String) -> void:
	_checks += 1
	if not condition and message not in _errors:
		_errors.append(message)
