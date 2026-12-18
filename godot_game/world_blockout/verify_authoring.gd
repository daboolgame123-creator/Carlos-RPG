extends SceneTree

const Catalog = preload("res://world_blockout/authoring/catalog.gd")
const Plan = preload("res://world_blockout/surface_plan.gd")
const Surface = preload("res://world_blockout/surface.tscn")
const Oak = preload("res://world_blockout/authoring/oak_patch.tscn")
const Rock = preload("res://world_blockout/authoring/library/rock.tscn")
const Birch = preload("res://world_blockout/authoring/library/tree.tscn")
const Cottage = preload("res://world_blockout/authoring/library/house.tscn")
const TILE := Vector2i(17, 18)
const NEIGHBOR := Vector2i(18, 18)

var checks := 0
var failures: Array[String] = []
var game: Node2D
var plan: RefCounted
var report := {}

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	if OS.get_environment("CARLOS_AUTHORING_FIXTURE") != "1" or not FileAccess.file_exists("res://authoring-fixture.txt"):
		push_error("Use a disposable project copy marked authoring-fixture.txt.")
		quit(2)
		return
	var base_start := Time.get_ticks_usec()
	plan = Plan.new()
	report.base_plan_ms = (Time.get_ticks_usec() - base_start) / 1000.0
	_check(plan.edit_issue.is_empty(), "shipped terrain is the approved plan")
	for asset in ["tree", "rock", "grass", "house", "bridge"]:
		_check(ResourceLoader.exists(Catalog.LIBRARY + asset + ".tscn", "PackedScene"), "library template " + asset)
	var path := Catalog.path_for(TILE)
	var neighbor_path := Catalog.path_for(NEIGHBOR)
	var bounds: Rect2 = plan.tile_bounds(TILE)
	var adjacent: Rect2 = plan.tile_bounds(NEIGHBOR)
	if FileAccess.file_exists(path) or FileAccess.file_exists(neighbor_path):
		push_error("The test tiles must be unused in the fixture.")
		quit(2)
		return
	_check(Catalog.create_tile(path, bounds) == OK, "native chunk scene created")
	_check(Catalog.create_tile(path, bounds) == ERR_ALREADY_EXISTS, "existing author scene protected against overwrite")
	_check(Catalog.create_tile(neighbor_path, adjacent) == OK, "adjacent native scene created")
	var authored := _load(path)
	_put(authored, Rock, "Moved", Vector2(300, 700))
	_put(authored, Birch, "Removed", Vector2(700, 700))
	_check(authored.is_valid() and _write_scene(path, authored), "initial editor-equivalent save")
	authored.free()

	var neighbor := _load(neighbor_path)
	_put(neighbor, Rock, "BoundaryRock", Vector2(22, 700))
	_check(neighbor.is_valid() and _write_scene(neighbor_path, neighbor), "valid footprint beside a chunk boundary")
	neighbor.get_node("Props/BoundaryRock").position.x = 4.0
	_check(not neighbor.is_valid(), "footprint crossing an authoring boundary is rejected")
	neighbor.free()

	var at := bounds.position + Vector2(650, 600)
	await _start(at)
	var old_rock := bounds.position + Vector2(300, 700)
	var old_tree := bounds.position + Vector2(700, 700)
	_check(_blocked(old_rock) and _blocked(old_tree), "saved asset collision enters the live world")
	_check(game.stream.authored_tiles.has(&"17:18"), "authored tile mounted by normal streamer")
	await _settle(adjacent.position + Vector2(5, 760))
	_check(_blocked(adjacent.position + Vector2(22, 700)), "collider mounts across neighboring tile")
	_check(not _blocked(adjacent.position + Vector2(-20, 755)), "seam stays open outside the footprint")
	await _settle(Vector2(54000, 51000))
	_check(not game.stream.authored_tiles.has(&"17:18"), "author scene unloads with its terrain tile")
	await _settle(at)
	_check(_blocked(old_rock), "authored collision returns after reloading the tile")
	await _dispose()

	authored = _load(path)
	var moved := authored.get_node("Props/Moved") as Node2D
	moved.position = Vector2(900, 690)
	authored.get_node("Props/Removed").free()
	_put(authored, Cottage, "Added", Vector2(1150, 750))
	_check(authored.is_valid() and _write_scene(path, authored), "move, delete and add saved in native scene")
	authored.free()
	var saved := FileAccess.get_sha256(path)
	await _start(at)
	var patch: Node2D = game.stream.authored_tiles[&"17:18"]
	var spawned := patch.get_node("Props/Moved") as Node2D
	var cottage := patch.get_node("Props/Added") as Node2D
	_check(spawned.global_position.is_equal_approx(bounds.position + Vector2(900, 690)),
		"moved node transform becomes the live transform")
	_check(not _blocked(old_rock) and not _blocked(old_tree) and patch.get_node_or_null("Props/Removed") == null,
		"old placement and removed prop leave no ghost collision")
	_check(_blocked(spawned.global_position) and _blocked(cottage.global_position + Vector2(0, -19)),
		"moved and added solids use authored footprints")
	_check(spawned.get_node("ContactShadow").visible and cottage.get_node("CastShadow").visible
		and spawned.get_node("ContactShadow").z_index < 0 and cottage.get_node("CastShadow").z_index < 0
		and game.y_sort_enabled and patch.y_sort_enabled and patch.get_node("Props").y_sort_enabled,
		"shadow layers and shared Y sort are active")

	var memory_start := OS.get_static_memory_usage()
	var memory_peak := memory_start
	var cycle_time := Time.get_ticks_usec()
	for i in 30:
		var point := at if i % 2 == 0 else Vector2(54000, 51000)
		await _settle(point)
		memory_peak = maxi(memory_peak, OS.get_static_memory_usage())
	report.author_cycle_ms = (Time.get_ticks_usec() - cycle_time) / 1000.0
	report.max_loaded = game.stream.max_loaded
	report.author_memory_start = memory_start
	report.author_memory_peak = memory_peak
	report.max_tile_ms = game.stream.activation_max_ms
	_check(report.max_loaded <= 9 and game.stream.authored_tiles.size() <= 3, "authored content retains streaming bounds")
	_check(saved == FileAccess.get_sha256(path), "rebuilding and cycling terrain leaves authored file bytes intact")
	await _dispose()
	var obstructed := bounds.position + Vector2(1150, 731)
	await _start(obstructed)
	game.step(Vector2.ZERO, false, 1.0 / 60.0)
	_check(game.player.position.distance_to(obstructed) > 10.0 and not _blocked(game.player.position),
		"preview starts on nearby free ground when an authored house occupies the marker")
	await _dispose()

	var edits := _load(Catalog.TERRAIN)
	var coast := edits.get_node("Roads/coast") as Line2D
	var previous_coast := coast.points
	var authored_bend := Vector2(10960, 33110)
	coast.add_point(authored_bend, 1)
	var river := edits.get_node("Rivers/main") as Line2D
	river.set_point_position(1, river.get_point_position(1) + Vector2(0, 60))
	edits.get_node("Rivers/south").width = 145.0
	var lake := edits.get_node("Lakes/lake_03") as Polygon2D
	lake.position.y += 190.0
	var ramp := edits.get_node("Slopes/slope_01") as Marker2D
	ramp.rotation_degrees = 42.0
	var invalid_road := PackedScene.new()
	var previous_bend := coast.get_point_position(0)
	coast.set_point_position(0, Vector2(200, 200))
	_check(invalid_road.pack(edits) == OK, "invalid route fixture can be saved")
	var rejected := Plan.new(invalid_road, false)
	_check(not rejected.edit_issue.is_empty() and rejected.routes.coast == previous_coast,
		"invalid road falls back to the approved plan")
	coast.set_point_position(0, previous_bend)
	_check(_write_scene(Catalog.TERRAIN, edits), "edited road, river, lake and slope saved in native scene")
	edits.free()
	var terrain_sha := FileAccess.get_sha256(Catalog.TERRAIN)
	var author_start := Time.get_ticks_usec()
	var saved_terrain := ResourceLoader.load(Catalog.TERRAIN, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
	var edited := Plan.new(saved_terrain, false)
	report.edited_plan_ms = (Time.get_ticks_usec() - author_start) / 1000.0
	_check(edited.edit_issue.is_empty(), "valid terrain edits accepted: " + edited.edit_issue)
	_check(edited.routes.coast.size() == 3 and edited.routes.coast[1].is_equal_approx(authored_bend), "road edits enter shared geometry")
	_check(edited.bridges["east/main"] != plan.bridges["east/main"], "bridge follows changed river crossing")
	_check(not edited.is_clear(Vector2(54868, 69540), []) and plan.is_clear(Vector2(54868, 69540), []),
		"translated lake changes water clearance")
	_check(absf(edited.slopes[0][0].x - plan.slopes[0][0].x) > 300.0, "slope rotation changes the climb")
	_check(edited.bounds == plan.bounds and edited.sites.size() == 149 and edited.regions.size() == 5,
		"edits retain world and landmark inventory")
	await _start(Vector2(54868, 70000))
	_check(game.stream.plan.edit_issue.is_empty() and game.stream.plan.routes.coast == edited.routes.coast,
		"live world automatically reads saved terrain")
	_check(_blocked(Vector2(54868, 69540)), "edited lake supplies the live physics collider")
	for x in [55294.0, 55296.0, 55298.0]:
		_check(_blocked(Vector2(x, 68677)), "edited lake collider remains continuous at tile seam %.0f" % x)
	var bridge: PackedVector2Array = edited.bridges["east/main"]
	await _settle(bridge[0].lerp(bridge[1], 0.5))
	_check(not _blocked(bridge[0].lerp(bridge[1], 0.5)), "shifted bridge opens the water collider")
	_check(FileAccess.get_sha256(Catalog.TERRAIN) == terrain_sha, "streaming treats terrain edits as read-only")
	await _dispose()
	await _preview_entry()

	report.checks = checks
	report.errors = failures
	print("CARLOS_P9_AUTHORING ", "PASS" if failures.is_empty() else "FAIL", " ", JSON.stringify(report))
	quit(0 if failures.is_empty() else 1)

func _load(path: String) -> Node2D:
	var scene := ResourceLoader.load(path, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
	return scene.instantiate() as Node2D

func _put(scene: Node2D, packed: PackedScene, name: String, at: Vector2) -> void:
	var instance := packed.instantiate() as Node2D
	instance.name = name
	instance.position = at
	scene.get_node("Props").add_child(instance)
	instance.owner = scene

func _write_scene(path: String, scene: Node2D) -> bool:
	var packed := PackedScene.new()
	return packed.pack(scene) == OK and ResourceSaver.save(packed, path) == OK

func _start(at: Vector2) -> void:
	game = Surface.instantiate()
	game.preview_spawn = at
	root.add_child(game)
	game.set_physics_process(false)
	await _settle(at)

func _dispose() -> void:
	game.queue_free()
	await process_frame

func _settle(at: Vector2) -> void:
	game._set_position(at)
	for i in 11:
		await physics_frame
		game.stream.update_position(at)
	await physics_frame

func _blocked(at: Vector2) -> bool:
	var disc := CircleShape2D.new()
	disc.radius = 7.05
	var query := PhysicsShapeQueryParameters2D.new()
	query.collision_mask = 1
	query.shape = disc
	query.transform = Transform2D(0, at)
	return not game.get_world_2d().direct_space_state.intersect_shape(query, 1).is_empty()

func _preview_entry() -> void:
	var preview := Oak.instantiate()
	root.add_child(preview)
	current_scene = preview
	await process_frame
	await process_frame
	_check(current_scene != preview and is_instance_valid(current_scene) and current_scene.scene_file_path == "res://world_blockout/surface.tscn",
		"running Oak scene opens the actual surface")
	if current_scene != preview and is_instance_valid(current_scene):
		var surface: Node2D = current_scene
		_check(surface.preview_spawn.is_equal_approx(plan.site_position("oak")) and not surface.save_checkpoint().ok,
			"Oak preview starts at Oak with isolated save state")

func _check(passed: bool, label: String) -> void:
	checks += 1
	if not passed:
		failures.append(label)
		print("CHECK FAILED: ", label)
