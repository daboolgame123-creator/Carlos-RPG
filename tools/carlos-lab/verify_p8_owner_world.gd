extends SceneTree

const GAME := preload("res://game.tscn")
const PATCH := preload("res://world_authoring/authored_patch.gd")
const ROUTES := preload("res://horse_routes.gd")
const STORE := preload("res://save_store.gd")
const CODEC := preload("res://save_codec.gd")
const RECOVERY := preload("res://terrain_resume.gd")
const REGION := &"forest"
const LEGACY_POINTS := [Vector2(2575, 394), Vector2(2648, 465)]
const RIDE_START := Vector2(2545, 465)
const RIDE_END := Vector2(2705, 465)

var checks := 0
var errors: Array[String] = []
var scenes := {}
var resumed_saves: Array[Dictionary] = []
var navigation := {}

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 2 or not args[1].is_absolute_path() or DirAccess.make_dir_recursive_absolute(args[1]) != OK:
		quit(2)
		return
	if args[0] == "--write-legacy":
		_write_legacy(args[1])
	elif args[0].is_absolute_path():
		var game := _game()
		for region in game.stream.definitions:
			if region.authored_scene != null:
				await _verify_scene(game, region)
		_expect(not scenes.is_empty(), "at least one authored scene mounted")
		await _verify_travel(game)
		game.queue_free()
		await process_frame
		await _resume_legacy(args[0])
	else:
		quit(2)
		return
	await process_frame
	var report := {"checks": checks, "errors": errors, "scenes": scenes, "legacy": resumed_saves, "navigation": navigation}
	var file := FileAccess.open(args[1].path_join("result.json"), FileAccess.WRITE)
	if file != null:
		file.store_line(JSON.stringify(report))
	print("CARLOS_P8_OWNER_WORLD ", JSON.stringify(report))
	quit(0 if file != null and checks > 0 and errors.is_empty() else 1)

func _game(snapshot := {}) -> Node:
	var game := GAME.instantiate()
	game.character_id = "p8-owner-world"
	game.boot_mode = &"fresh" if snapshot.is_empty() else &"resume"
	game.incoming_snapshot = snapshot
	game.persistence_enabled = false
	root.add_child(game)
	game.set_physics_process(false)
	game.set_process(false)
	game.clock.set_process(false)
	return game

func _verify_scene(game: Node, region: Resource) -> void:
	var path: String = region.authored_scene.resource_path
	var digest := FileAccess.get_sha256(path)
	var scene: Node = region.authored_scene.instantiate()
	if not _expect(scene is PATCH, path + " uses the authored patch contract"):
		scene.free()
		return
	var editor := scene as PATCH
	var props := editor.get_node_or_null("Props") as Node2D
	var reference := editor.get_node_or_null("EditorReference") as Node2D
	var warnings := editor._get_configuration_warnings()
	var footprints := editor.footprints()
	if not _expect(warnings.is_empty() and props != null and reference != null
			and footprints.size() == props.get_child_count(), path + " validates every footprint: " + str(warnings)):
		editor.free()
		return
	_expect(region.bounds.encloses(Rect2(region.bounds.position + editor.editable_bounds.position,
		editor.editable_bounds.size)), path + " stays inside its region")
	var origin := Transform2D(0.0, region.bounds.position)
	for footprint in footprints:
		_expect(footprint.size() == 4 and absf((footprint[1] - footprint[0]).cross(footprint[3] - footprint[0])) > 0.0,
			path + " has nonzero collider area")
		var center := origin * ((footprint[0] + footprint[2]) * 0.5)
		_expect(ROUTES._authored_obstacles.has(origin * footprint)
			and not ROUTES.segment_clear(center, center, 0.0), path + " collider matches offline navigation")
	if not _expect(game.stream.ensure_region(region.id) and game._authored_patches.has(region.id),
			path + " mounts via region streaming"):
		editor.free()
		return
	await physics_frame
	await physics_frame
	var live: Node2D = game._authored_patches[region.id]
	var actual := live.get_node("Props")
	_expect(live.get_parent() == game._actors and live.y_sort_enabled and props.y_sort_enabled
		and live.global_position.is_equal_approx(region.bounds.position), path + " uses the region origin and actor depth")
	_expect(not live.get_node("EditorReference").visible, path + " hides editor references")
	_expect(actual.get_child_count() == props.get_child_count(), path + " live and editor inventories match")
	var placements := []
	for source in props.get_children():
		var prop := actual.get_node_or_null(NodePath(str(source.name))) as Node2D
		if not _expect(prop != null, path + " mounts " + str(source.name)):
			continue
		var label := path + "/" + str(source.name)
		_expect(prop.global_transform.is_equal_approx(origin * source.transform),
			label + " matches the editor transform")
		var art := prop.get_node_or_null("Art") as Sprite2D
		_expect(art != null and art.texture != null and art.is_visible_in_tree(), label + " has visible art")
		var expected_shape := source.get_node("Solid/Footprint") as CollisionShape2D
		var shape := prop.get_node("Solid/Footprint") as CollisionShape2D
		_expect(shape.global_transform.is_equal_approx(origin * source.transform * expected_shape.get_parent().transform
			* expected_shape.transform) and shape.shape.get_rect() == expected_shape.shape.get_rect(),
			label + " live collider matches the editor")
		var query := PhysicsPointQueryParameters2D.new()
		query.position = shape.global_position
		query.collision_mask = 1
		var hits := live.get_world_2d().direct_space_state.intersect_point(query)
		_expect(hits.any(func(hit: Dictionary) -> bool: return hit.collider == shape.get_parent()),
			label + " owns a real terrain physics body")
		placements.append({"name": str(source.name), "world_foot": [prop.global_position.x, prop.global_position.y]})
	_expect(not digest.is_empty() and FileAccess.get_sha256(path) == digest, path + " bytes preserved")
	scenes[path] = {"sha256": digest, "placements": placements}
	editor.free()

func _verify_travel(game: Node) -> void:
	if not _expect(game.stream.ensure_region(REGION), "forest loaded for crossing"):
		return
	game.player.collision_mask = 1
	var start := Vector2(2677, 385)
	var end := Vector2(2677, 455)
	var path := ROUTES.new().path(start, end)
	_expect(path.size() >= 2 and path[0] == start and path[-1] == end, "navigation connects both sides of the patch")
	var length := 0.0
	for i in range(1, path.size()):
		_expect(ROUTES.segment_clear(path[i - 1], path[i]), "navigation leg %d is clear" % i)
		length += path[i - 1].distance_to(path[i])
	navigation = {"leg_count": maxi(0, path.size() - 1), "distance": length, "direct_distance": start.distance_to(end)}
	for route: Array in [[Vector2(2251, 306), Vector2(2370, 306)], [RIDE_START, RIDE_END]]:
		var pose: Transform2D = game.player.global_transform
		pose.origin = route[0]
		_expect(not game.player.test_move(pose, route[1] - route[0]), "swept walking body clears %s" % str(route))
		_expect(ROUTES.segment_clear(route[0], route[1], 10.0), "mounted clearance along %s" % str(route))
	game.player.position = RIDE_START
	game.mount.state.position = RIDE_START + Vector2(-18, 0)
	game._update_context(false)
	_expect(game.mount.grant_test_horse(), "existing horse granted in the isolated fixture")
	await physics_frame
	await physics_frame
	if not _expect(game.mount.toggle() and game.mount.state.mounted, "native mount interaction succeeds"):
		return
	Input.action_press(&"move_right")
	for frame in 42:
		game._physics_process(1.0 / 60.0)
	Input.action_release(&"move_right")
	_expect(game.player.position.distance_to(RIDE_END) <= 10.0 and game.mount.state.position == game.player.position
		and game.mount.state.mounted, "native movement rides through the south corridor")

func _write_legacy(out: String) -> void:
	var game := _game()
	_expect(game.stream.ensure_region(REGION), "reference region is loaded")
	game.adventure_bag._award(&"spring_pearl")
	game.journey.grant(&"spring_pearl")
	game.journey.drop_at(LEGACY_POINTS[0])
	for i in LEGACY_POINTS.size():
		var point: Vector2 = LEGACY_POINTS[i]
		_expect(ROUTES.segment_clear(point, point), "old layout allowed the saved position")
		game.player.position = point
		game._update_context(false)
		game.journey.state.drop.point = point
		var directory := "user://saves/tests/p8-world-01c/legacy-%d" % i
		var store = STORE.new(game._snapshot.validate, directory)
		_expect(store.write(game._snapshot.capture(game)).ok, "reference SaveStore wrote old save %d" % i)
		_expect(DirAccess.copy_absolute(ProjectSettings.globalize_path(directory.path_join("world.carlos")),
			out.path_join("legacy-%d.carlos" % i)) == OK, "old save %d copied to evidence" % i)
	game.queue_free()

func _resume_legacy(directory: String) -> void:
	for i in LEGACY_POINTS.size():
		var decoded := CODEC.decode(FileAccess.get_file_as_bytes(directory.path_join("legacy-%d.carlos" % i)))
		if not _expect(decoded.ok, "pre-edit save %d decodes from disk" % i):
			continue
		var old: Dictionary = decoded.state
		var resumed := _game(old)
		var fixed := RECOVERY.recover(old, resumed.stream.definitions)
		var point: Vector2 = old.player.position
		var drop: Dictionary = old.extensions[&"journey"].drop
		var player_blocked := ROUTES.recovery_required(point, 7.0)
		var drop_blocked := ROUTES.authored_recovery_required(drop.point, 7.0)
		_expect(resumed.load_result.ok and resumed.current_region == REGION, "normal resume opens old save %d" % i)
		_expect(fixed.ok and fixed.moves == int(player_blocked) + int(drop_blocked),
			"old save %d relocates only obstructed positions" % i)
		if fixed.ok:
			var normalized: Dictionary = fixed.state.duplicate(true)
			normalized.player.position = point
			normalized.extensions[&"journey"].drop.point = drop.point
			_expect(normalized == old, "all other saved fields are preserved in save %d" % i)
		_expect(_safe_resume(point, resumed.player.position, player_blocked), "player resumes on safe ground")
		_expect(_safe_resume(drop.point, resumed.journey.state.drop.point, drop_blocked), "reward remains accessible")
		_expect(resumed.journey.state.sources == old.extensions[&"journey"].sources
			and resumed.journey.state.drop.amount == drop.amount and not resumed.journey.grant(&"spring_pearl"),
			"resume preserves unique reward and cannot issue it again")
		resumed_saves.append({"case": i, "player_relocated": player_blocked, "drop_relocated": drop_blocked})
		resumed.queue_free()
		await process_frame

func _safe_resume(before: Vector2, after: Vector2, obstructed: bool) -> bool:
	if not obstructed:
		return after.is_equal_approx(before)
	return not after.is_equal_approx(before) and after.distance_to(before) <= 180.0 		and ROUTES.segment_clear(after, after, 7.0)

func _expect(condition: bool, detail: String) -> bool:
	checks += 1
	if not condition:
		errors.append(detail)
		printerr("P8-WORLD-01C: ", detail)
	return condition
