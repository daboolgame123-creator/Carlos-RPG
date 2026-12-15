extends SceneTree

const GAME := preload("res://game.tscn")
const STORE := preload("res://save_store.gd")
const PROJECTILE := preload("res://projectile.gd")
const OWNER_PATH := "res://world/owner/forest_bridge_east.tscn"
const REGION := &"forest"
const CAMERA_POINT := Vector2(2547, 378)
const OLD_POSITION := Vector2(2656, 411)
const MOVED_POSITION := Vector2(2652, 408)

var checks := 0
var errors: Array[String] = []
var out := ""
var args := PackedStringArray()

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	args = OS.get_cmdline_user_args()
	if args.is_empty() or not args[0].is_absolute_path() or DirAccess.make_dir_recursive_absolute(args[0]) != OK:
		quit(2)
		return
	out = args[0]
	if "--edit-scene" in args:
		var scene := load(OWNER_PATH) as PackedScene
		var edit := scene.instantiate(PackedScene.GEN_EDIT_STATE_MAIN)
		edit.get_node("Props/Birch").position = Vector2(1116, 408)
		var edited := PackedScene.new()
		var edit_ok := edited.pack(edit) == OK and ResourceSaver.save(edited, OWNER_PATH) == OK
		edit.free()
		_expect(edit_ok, "Godot saved a position edit to the owner scene")
	elif "--render" in args:
		await _render()
	elif "--write-legacy" in args:
		var game = _game()
		_expect(game.stream.ensure_region(REGION), "legacy forest mounted")
		var fixture: Dictionary = _old_state(game)
		var store = STORE.new(game._snapshot.validate, "user://saves/tests/p8-world-01")
		_expect(store.write(fixture).ok, "legacy fixture written through SaveStore")
		var input := ProjectSettings.globalize_path("user://saves/tests/p8-world-01/world.carlos")
		_expect(DirAccess.copy_absolute(input, out.path_join("legacy-world.carlos")) == OK, "legacy fixture exported")
		game.queue_free()
	else:
		await _verify()
	await process_frame
	var output := FileAccess.open(out.path_join("result.json"), FileAccess.WRITE)
	if output != null:
		output.store_line(JSON.stringify({"checks": checks, "errors": errors}))
	print("CARLOS_P8_WORLD_AUTHORING ", JSON.stringify({"checks": checks, "errors": errors}))
	call_deferred("quit", 0 if output != null and checks > 0 and errors.is_empty() else 1)

func _game(state := {}) -> Node:
	var g = GAME.instantiate()
	g.character_id = "p8-world-authoring-proof"
	g.boot_mode = &"fresh" if state.is_empty() else &"resume"
	g.incoming_snapshot = state
	g.persistence_enabled = false
	root.add_child(g)
	g.set_physics_process(false)
	g.set_process(false)
	g.clock.set_process(false)
	return g

func _old_state(game: Node) -> Dictionary:
	game.player.position = OLD_POSITION
	game._update_context(false)
	game.adventure_bag._award(&"spring_pearl")
	game.journey.grant(&"spring_pearl")
	game.journey.drop_at(OLD_POSITION)
	return game._snapshot.capture(game)

func _verify() -> void:
	var game = _game()
	var stream = game.stream
	var routes = load("res://horse_routes.gd")
	var cover = load("res://presentation/depth_cover.gd")
	var library = load(OWNER_PATH)
	var editor = library.instantiate()
	var expected_origin: Vector2 = stream.definitions[1].bounds.position
	var edited := "--after-edit" in args
	var tree_foot := MOVED_POSITION if edited else OLD_POSITION
	_expect(editor.is_valid(), "scene placements are inside the editable area")
	_expect(expected_origin + editor.get_node("Props/Birch").position == tree_foot, "Godot scene position")
	if edited:
		_expect(is_equal_approx(cover.FADE_IN, 0.20), "shared cover timing updated")
	_expect(not stream.loaded.has(REGION) and not game._authored_patches.has(REGION), "patch starts unloaded")
	_expect(not routes.segment_clear(tree_foot, tree_foot), "art can be absent while authored terrain blocks offline travel")
	_expect(routes.segment_clear(Vector2(2520, 306), Vector2(2690, 309), 10.0), "primary route stays clear")
	stream.update_position(CAMERA_POINT)
	for attempt in 200:
		if game._authored_patches.has(REGION) and stream._requested.is_empty():
			break
		OS.delay_msec(2)
		await physics_frame
		stream.update_position(CAMERA_POINT)
	_expect(game._authored_patches.has(REGION), "stream loaded authoring scene")
	_expect(stream._requested.is_empty(), "prefetched resources finished before synthetic unload")
	if not game._authored_patches.has(REGION):
		editor.free()
		game.queue_free()
		return
	var patch = game._authored_patches[REGION]
	var first_id: int = patch.get_instance_id()
	_expect(patch.get_parent() == game._actors and patch.y_sort_enabled, "patch joins live actor depth")
	_expect(not patch.get_node("EditorReference").visible, "editor guide stays in the editor")
	var props := patch.get_node("Props") as Node2D
	_expect(props.y_sort_enabled and props.get_child_count() == 3, "three placed templates in shared Y-sort")
	var original_scene: PackedScene = load(stream.definitions[1].terrain_scene)
	var baseline := original_scene.instantiate()
	for collider in baseline.get_node("TerrainColliders").get_children():
		var local_rect: Rect2
		if collider is CollisionShape2D:
			local_rect = collider.shape.get_rect()
			local_rect.position += collider.position
		else:
			local_rect = Rect2(collider.polygon[0], Vector2.ZERO)
			for point in collider.polygon:
				local_rect = local_rect.expand(point)
		_expect(not local_rect.intersects(editor.editable_bounds), "no original collider in reserved patch: " + str(collider.name))
	baseline.free()
	for source in [game._p8_bridge_art, game._nature_art[REGION]]:
		for art in source.get_children():
			_expect(not editor.editable_bounds.has_point(art.position), "no procedural prop inside reserved patch: " + str(art.name))
	await physics_frame
	for prop in props.get_children():
		var template := editor.get_node("Props/" + str(prop.name)) as Node2D
		var foot: Vector2 = prop.global_position
		var before := foot + Vector2(0, -20)
		var after := foot + Vector2(0, 20)
		var transform: Transform2D = game.player.global_transform
		transform.origin = before
		_expect(foot == expected_origin + template.position, str(prop.name) + " matches editor position")
		_expect(game.player.test_move(transform, after - before), str(prop.name) + " blocks swept player")
		_expect(is_zero_approx(game.mount._motion_fraction(foot, after)) or game.mount._motion_fraction(before, after) < 1.0,
			str(prop.name) + " blocks mount sweep")
		_expect(not routes.segment_clear(before, after), str(prop.name) + " blocks route query")
		_expect(game.combat._blocked(before, after), str(prop.name) + " blocks combat line of sight")
		var arrow := PROJECTILE.new()
		game.add_child(arrow)
		arrow.global_position = before
		arrow.direction = Vector2.DOWN
		_expect(arrow.advance(0.2) == prop.get_node("Solid") and arrow.finished, str(prop.name) + " stops a projectile")
		arrow.free()
	var tree = props.get_node("Birch")
	game._set_slice_quality(0)
	_expect(tree.sprite.material == null, "light tier keeps an unanimated tree")
	game._set_slice_quality(2)
	_expect(tree.sprite.material == tree.idle_ink and tree.idle_ink.shader != null, "full tier uses shared wind")
	var subject := {"id": "proof", "foot": tree_foot - Vector2(0, 4), "center": tree_foot - Vector2(0, 23), "radius": 14.0}
	tree.advance_subjects([subject], 0.20)
	_expect(tree.slots.has("proof") and tree.alpha_at(Vector2(0, -23)) < 0.8, "tree fades locally behind foot")
	subject.foot = tree_foot + Vector2(0, 4)
	tree.advance_subjects([subject], 0.24)
	_expect(tree.slots.is_empty(), "foreground actor clears canopy slot")
	_expect(tree.global_position == tree_foot and tree.get_node("Solid").global_position == tree_foot, "wind leaves trunk and collider fixed")
	stream.update_position(Vector2(306, 306))
	_expect(not game._authored_patches.has(REGION) and not patch.is_inside_tree(), "patch detaches with forest")
	_expect(stream.ensure_region(&"oak"), "destination load finished before returning to the forest")
	await physics_frame
	var query := PhysicsRayQueryParameters2D.create(tree_foot - Vector2(0, 20), tree_foot + Vector2(0, 20), 1)
	_expect(game.get_world_2d().direct_space_state.intersect_ray(query).is_empty(), "unloaded physics body removed")
	_expect(stream.ensure_region(REGION) and game._authored_patches[REGION].get_instance_id() != first_id, "reload creates a single new patch")
	await physics_frame
	_expect(not game.get_world_2d().direct_space_state.intersect_ray(query).is_empty(), "reloaded physics blocks the same point")
	var old_state := _old_state(game)
	var recovery = load("res://terrain_resume.gd")
	var clear_state := old_state.duplicate(true)
	clear_state.player.position = CAMERA_POINT
	clear_state.extensions[&"journey"].drop.point = CAMERA_POINT
	var clear_result: Dictionary = recovery.recover(clear_state, stream.definitions)
	_expect(clear_result.ok and clear_result.moves == 0 and clear_result.state == clear_state, "unaffected save state is identical")
	for value in args:
		if value.begins_with("--legacy="):
			var bytes := FileAccess.get_file_as_bytes(value.trim_prefix("--legacy="))
			var decoded: Dictionary = load("res://save_codec.gd").decode(bytes)
			_expect(decoded.ok, "historical disk fixture decoded")
			if decoded.ok:
				old_state = decoded.state
	_expect(game._snapshot.validate(old_state).ok, "pre-edit save accepted with stable IDs")
	var store = STORE.new(game._snapshot.validate, "user://saves/tests/p8-world-01/load-%d" % OS.get_process_id())
	var written: Dictionary = store.write(old_state)
	_expect(written.ok, "snapshot persisted through SaveStore: " + written.get("error", ""))
	var disk: Dictionary = store.read()
	_expect(disk.ok, "snapshot read back from disk")
	editor.free()
	game.queue_free()
	await process_frame
	if not disk.ok:
		return
	var resumed = _game(disk.state)
	_expect(resumed.load_result.ok and resumed.current_region == REGION, "normal resume opens the same region")
	_expect(resumed.player.position.distance_to(OLD_POSITION) <= 25.0 and
		routes.segment_clear(resumed.player.position, resumed.player.position), "covered player pose moved to nearest safe ground")
	_expect(resumed.journey.state.sources == old_state.extensions[&"journey"].sources and
		resumed.journey.state.drop.amount == 4, "unique reward source and drop amount preserved")
	_expect(routes.segment_clear(resumed.journey.state.drop.point, resumed.journey.state.drop.point),
		"covered essence drop moved to accessible ground")
	_expect(not resumed.journey.grant(&"spring_pearl"), "resume does not reissue unique reward")
	resumed.queue_free()

func _render() -> void:
	if DisplayServer.get_name() == "headless":
		_expect(false, "real display required")
		return
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1280, 720)
	Engine.max_fps = 0
	var game = _game()
	_expect(game.stream.ensure_region(REGION), "render forest mounted")
	game.player.position = CAMERA_POINT
	game.player.reset_physics_interpolation()
	game._activate_player_camera()
	game._update_context(false)
	game._camera.reset_smoothing()
	game._camera.force_update_scroll()
	game.hud._toast_card.hide()
	var results := []
	for hour in [11.0, 23.0]:
		game.clock.hours = hour
		game._update_environment()
		game._update_context(false)
		for tier in [2, 1, 0]:
			game._set_slice_quality(tier)
			for warmup in 45:
				game._update_p8_review_presentation(1.0 / 60.0)
				await RenderingServer.frame_post_draw
			if tier == 2:
				_expect(root.get_texture().get_image().save_png(out.path_join("hour-%02d.png" % int(hour))) == OK,
					"screen captured at %d" % int(hour))
			var times: Array[float] = []
			var draws: Array[float] = []
			var last := Time.get_ticks_usec()
			for frame in 90:
				game._update_p8_review_presentation(1.0 / 60.0)
				await RenderingServer.frame_post_draw
				var now := Time.get_ticks_usec()
				times.append((now - last) / 1000.0)
				last = now
				draws.append(float(root.get_render_info(Viewport.RENDER_INFO_TYPE_CANVAS, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)))
			times.sort()
			draws.sort()
			results.append({"hour": hour, "tier": tier, "median_ms": times[45], "p95_ms": times[85], "median_draws": draws[45]})
	var output := FileAccess.open(out.path_join("performance.json"), FileAccess.WRITE)
	_expect(output != null, "performance evidence saved")
	if output != null:
		output.store_line(JSON.stringify({"gpu": RenderingServer.get_video_adapter_name(), "driver": RenderingServer.get_current_rendering_driver_name(),
			"viewport": [root.size.x, root.size.y], "samples": results}))
	game.queue_free()

func _expect(condition: bool, context: String) -> void:
	checks += 1
	if not condition:
		errors.append(context)
		printerr("P8-WORLD-01: ", context)
