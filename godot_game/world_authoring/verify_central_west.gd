extends SceneTree

const Game := preload("res://game.tscn")
const Preview := preload("res://world_authoring/central_west_test.tscn")
const AuthoredPatch := preload("res://world_authoring/authored_patch.gd")
const Routes := preload("res://horse_routes.gd")
const Store := preload("res://save_store.gd")
const Quality := preload("res://presentation/p8d_slice_quality.gd")
const Oak := Vector2(45, 306)
const West := Vector2(-64, 306)
const Region := &"central_west"

var checks := 0
var issues: Array[String] = []
var metrics := {}
var output := ""
var render := false
var reference_layout := false

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok: issues.append(label)
	return ok

func world(state := {}) -> Node:
	var g := Game.instantiate()
	g.boot_mode = &"fresh" if state.is_empty() else &"resume"
	g.character_id = "p9-central-west-contract"
	g.incoming_snapshot = state
	g.persistence_enabled = false
	root.add_child(g)
	g.set_process(false)
	g.set_physics_process(false)
	g.clock.set_process(false)
	return g

func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg == "--render": render = true
		elif arg == "--reference-layout": reference_layout = true
		elif arg.begins_with("--output="): output = arg.trim_prefix("--output=")
	if output.is_empty() or not output.is_absolute_path() or OS.get_environment("CARLOS_P9_WEST_TEST") != "1":
		quit(2)
		return
	if DirAccess.make_dir_recursive_absolute(output) != OK:
		quit(2)
		return
	var definition: Resource = load("res://regions/central_west.tres")
	var authored := definition.authored_scene.instantiate() as AuthoredPatch
	if not check(authored.is_valid(), "invalid Props: %s" % "; ".join(authored._get_configuration_warnings())):
		authored.free()
		finish()
		return
	if reference_layout:
		verify_reference_layout(authored)

	var g := world()
	var defs: Array = g.stream.definitions
	check(defs.size() == 6 and defs[0].id == &"oak" and defs[-1].id == Region, "kept the five regions and registered west")
	check(defs[-1].bounds == Rect2(-960, 0, 960, 576) and g.stream.region_at(Vector2(0, 306)).id == &"oak",
		"negative bounds and seam ownership")
	check(g.stream.region_at(West).id == Region and g.stream.region_at(Oak).id == &"oak", "signed region lookup in both directions")
	check(g._camera_bounds.position.x == -960 and g._camera_bounds.end.x == 3072, "camera covers west and existing east")
	check(g.stream.ensure_region(Region) and g.stream.contains_loaded_point(West), "negative region loads")
	check(seam_pixels_match(), "all 576 texture-edge rows join Oak on both sides")
	if not g._authored_patches.has(Region):
		check(false, "western authored props mounted")
		authored.free()
		finish()
		return
	var scene: Node2D = g._authored_patches[Region]
	check(scene.position == Vector2(-960, 0), "owner props use the region transform")
	check(not scene.get_node("EditorReference").visible, "editor reference hidden live")
	await physics_frame
	await physics_frame
	verify_authored_props(authored, scene)
	authored.free()
	for point: Vector2 in [Vector2(-520, 430), Vector2(-775, 144), Vector2(-958, 300)]:
		var pose: Transform2D = g.player.global_transform
		pose.origin = point - Vector2(0, 30)
		var hit: bool = g.player.test_move(pose, Vector2(0, 30))
		check(hit and not Routes.segment_clear(point, point, 0.0), "physics and offline collisions agree at %s" % point)
	check(Routes.inside(West) and not Routes.inside(Vector2(-961, 306)), "outside western boundary is rejected")
	var main_road: PackedVector2Array = definition.roads[0]
	for i in range(1, main_road.size()):
		check(Routes.segment_clear(main_road[i - 1], main_road[i], 10.0), "main road lacks horse clearance on leg %d" % i)
	for pair in [[Oak, West], [West, Oak], [Vector2(-900, 322), Oak]]:
		var route := Routes.new().path(pair[0], pair[1])
		check(route.size() >= 2 and route[0] == pair[0] and route[-1] == pair[1], "connected route %s" % [pair])
		for i in range(1, route.size()):
			check(Routes.segment_clear(route[i - 1], route[i], 10.0), "horse clearance on leg %d" % i)
	check(Routes.segment_clear(Vector2(-520, 372), Vector2(-490, 364), 10.0), "dry approach to the mill")
	check(Routes.segment_clear(Vector2(-738, 211), Vector2(-728, 172), 7.0), "side trail reaches the glade")
	check(not Routes.segment_clear(Vector2(-775, 144), Vector2(-740, 144)), "no traversal through the spring")

	var walk := await cross(g, Oak, West, false, false)
	var run := await cross(g, West, Oak, true, false)
	check(walk > 0 and run > 0 and run < walk, "native walk and run cross in opposite directions")
	check(g.mount.grant_test_horse(), "isolated horse fixture")
	var ride := await cross(g, Oak, West, false, true)
	var return_ride := await cross(g, West, Oak, false, true)
	check(ride > 0 and return_ride == ride and ride < run and g.mount.state.position == g.player.position,
		"native horse traverses both ways")
	check(g.mount.toggle(), "dismount before dodge")
	g.player.position = Vector2(22, 306)
	g.player.facing = Vector2.LEFT
	Input.action_press(&"move_left")
	g._dodge_pending = true
	for frame in 15: g._physics_process(1.0 / 60.0)
	Input.action_release(&"move_left")
	check(g.player.position.x < -16 and g.current_region == Region, "native dodge crosses the seam westward")
	metrics["movement_frames"] = {"walk":walk, "run":run, "horse":ride, "horse_return":return_ride}

	var previous_id := scene.get_instance_id()
	await settle(g, Vector2(790, 306), false)
	check(not g.stream.loaded.has(Region) and not g._authored_patches.has(Region), "western terrain and props unload")
	await settle(g, West, true)
	check(g.stream.loaded.has(Region) and g._authored_patches.has(Region)
		and g._authored_patches[Region].get_instance_id() != previous_id, "west streams in again with one fresh props root")

	g.player.position = Vector2(-388, 299)
	g._update_context()
	var saved_pos: Vector2 = g.player.position
	var store := Store.new(g._snapshot.validate, "user://saves/tests/p9-central-west")
	var write := store.write(g._snapshot.capture(g))
	check(write.ok, "normal disk save at negative X: %s" % write.get("error", ""))
	var read := store.read()
	if check(read.ok, "new western save reads from disk"):
		var resumed := world(read.state)
		check(resumed.load_result.ok and resumed.player.position == saved_pos and resumed.current_region == Region,
			"resume restores exact signed position and region")
		check(resumed.discovered.has(Region) and resumed.exploration.cells.has("-3:1"), "negative exploration cell survives")
		check(resumed.stream.loaded.has(Region) and resumed.world_audit().valid, "resume mounts west and preserves world accounting")
		var map = resumed.atlas._map
		resumed.atlas.update_player(resumed.player.position, resumed.discovered)
		map.fit_world()
		var reserved: Array[Rect2] = []
		check(map._known.has(Region) and map._choose_region_label(defs.size() - 1, reserved).box.has_area(),
			"discovered west name fits the atlas")
		resumed.free()

	var preview := Preview.instantiate()
	root.add_child(preview)
	var p := preview.get_child(preview.get_child_count() - 1)
	check(p.player.position == Vector2(-166, 306) and p.current_region == Region, "F6 starts at west road")
	check(p.save_directory.ends_with("/central-west") and not p._uses_profiles(), "preview uses test slot only")
	check(p.controller_settings_path == "user://central-west-controller.cfg" and p.slice_quality_path == "user://central-west-graphics.cfg",
		"preview settings use independent files")
	var original_quality := Quality.read()
	Quality.write(Quality.LOW, p.slice_quality_path)
	check(Quality.read(p.slice_quality_path) == Quality.LOW and Quality.read() == original_quality, "preview settings do not modify production")
	p.persistence_enabled = true
	check(p.save_now().ok, "F6 session writes its isolated save")
	var preview_save: Dictionary = p._save_store.read()
	check(preview_save.ok and preview_save.state.player.position == Vector2(-166, 306), "F6 preview save restores the western marker")
	check(not FileAccess.file_exists("user://saves/world.carlos"), "F6 save creates no default save in the isolated user directory")
	preview.free()
	if render:
		await capture(g)
	g.free()
	finish()

func verify_reference_layout(authored: AuthoredPatch) -> void:
	var fence := authored.get_node_or_null("Props/FieldFence") as Node2D
	check(authored.footprints().size() == 9, "reference layout retains its nine footprints")
	if not check(fence != null and fence.position == Vector2(710, 253), "reference fence retains its approved placement"):
		return
	var original := fence.position
	fence.position.x = -3
	check(not authored.is_valid() and str(authored._get_configuration_warnings()).contains("FieldFence"),
		"reference fence outside the boundary warns by name")
	fence.position = original
	check(authored.is_valid(), "reference fence is accepted again after restoring its placement")

func verify_authored_props(authored: AuthoredPatch, live: Node2D) -> void:
	var props := authored.get_node("Props").get_children()
	var live_props := live.get_node("Props")
	var footprints := authored.footprints()
	metrics["authored_props"] = props.size()
	if not check(footprints.size() == props.size() and live_props.get_child_count() == props.size(),
			"each current template has one boundary-checked footprint and one live instance"):
		return
	for i in props.size():
		var source := props[i] as Node2D
		var instance := live_props.get_node_or_null(NodePath(str(source.name))) as Node2D
		if not check(instance != null, "mounts current prop %s" % source.name):
			continue
		var shape := instance.get_node_or_null("Solid/Footprint") as CollisionShape2D
		var local_shape := source.get_node("Solid/Footprint") as CollisionShape2D
		var expected_transform := live.global_transform * source.transform * (local_shape.get_parent() as Node2D).transform * local_shape.transform
		if not check(shape != null and shape.global_transform.is_equal_approx(expected_transform)
				and shape.shape.get_rect() == local_shape.shape.get_rect(), "live footprint matches %s" % source.name):
			continue
		var polygon: PackedVector2Array = live.global_transform * footprints[i]
		var center: Vector2 = (polygon[0] + polygon[2]) * 0.5
		var query := PhysicsPointQueryParameters2D.new()
		query.position = center
		query.collision_mask = 1
		var hits := live.get_world_2d().direct_space_state.intersect_point(query)
		check(hits.any(func(hit: Dictionary) -> bool: return hit.collider == shape.get_parent())
			and Routes._authored_obstacles.has(polygon) and not Routes.segment_clear(center, center, 0.0),
			"physics and offline navigation agree for %s" % source.name)
		check(not overlaps_another_obstacle(polygon), "prop footprint overlaps terrain or another prop: %s" % source.name)

func overlaps_another_obstacle(polygon: PackedVector2Array) -> bool:
	var bounds := Rect2(polygon[0], Vector2.ZERO)
	for point in polygon:
		bounds = bounds.expand(point)
	var own_seen := false
	for obstacle in Routes._obstacles:
		if not bounds.intersects(obstacle.rect):
			continue
		if not own_seen and obstacle.polygon == polygon:
			own_seen = true
			continue
		# Polygon intersection tests the full footprint, including corners missed by center probes.
		if not Geometry2D.intersect_polygons(polygon, obstacle.polygon).is_empty():
			return true
	return false

func seam_pixels_match() -> bool:
	var west := Image.new()
	var join := Image.new()
	var oak := Image.new()
	if west.load_png_from_buffer(FileAccess.get_file_as_bytes("res://assets/regions/central_west.png")) != OK \
			or join.load_png_from_buffer(FileAccess.get_file_as_bytes("res://assets/regions/oak_west_join.png")) != OK \
			or oak.load_png_from_buffer(FileAccess.get_file_as_bytes("res://assets/art03_terrain/oak.png")) != OK:
		return false
	if west.get_size() != Vector2i(960, 576) or join.get_height() != 576 or oak.get_height() != 576:
		return false
	for y in 576:
		if west.get_pixel(959, y) != join.get_pixel(0, y) or join.get_pixel(join.get_width() - 1, y) != oak.get_pixel(join.get_width(), y):
			return false
	return true

func cross(g: Node, start: Vector2, finish_at: Vector2, running: bool, mounted: bool) -> int:
	g.player.position = start
	g.player.velocity = Vector2.ZERO
	g._update_context(false)
	if mounted and not g.mount.state.mounted:
		g.mount.state.position = start - Vector2(16, 0)
		if not check(g.mount.toggle(), "mount near the road"): return -1
	await physics_frame
	await physics_frame
	var direction: StringName = &"move_right" if finish_at.x > start.x else &"move_left"
	var sign_x := signf(finish_at.x - start.x)
	Input.action_press(direction)
	if running: Input.action_press(&"run")
	var frames := 0
	while (finish_at.x - g.player.position.x) * sign_x > 0.0 and frames < 150:
		g._physics_process(1.0 / 60.0)
		frames += 1
	Input.action_release(direction)
	Input.action_release(&"run")
	return frames if frames < 150 and absf(g.player.position.y - 306.0) < 1.0 else -1

func settle(g: Node, pos: Vector2, desired: bool) -> void:
	var deadline := Time.get_ticks_msec() + 5000
	while Time.get_ticks_msec() < deadline:
		g.stream.update_position(pos)
		if g.stream.loaded.has(Region) == desired: return
		await process_frame

func capture(g: Node) -> void:
	g.set_process(true)
	var captures := []
	for tier in [Quality.LOW, Quality.BALANCED, Quality.FULL]:
		g.player.position = Vector2(-72, 306)
		g.player.reset_physics_interpolation()
		g._camera.reset_smoothing()
		g._camera.force_update_scroll()
		g._update_context(false)
		g._set_slice_quality(tier)
		for frame in 12: await RenderingServer.frame_post_draw
		var samples: Array[float] = []
		var last := Time.get_ticks_usec()
		for frame in 72:
			await RenderingServer.frame_post_draw
			var next := Time.get_ticks_usec()
			samples.append((next - last) / 1000.0)
			last = next
		samples.sort()
		captures.append({"tier":tier, "frames":samples.size(), "p50_ms":samples[35], "p95_ms":samples[68],
			"max_ms":samples[-1], "max_loaded":g.stream.max_loaded})
		check(root.get_texture().get_image().save_png(output.path_join("west-%d.png" % tier)) == OK, "capture of seam tier %d" % tier)
	g.player.position = Vector2(-550, 360)
	g.player.reset_physics_interpolation()
	g._camera.reset_smoothing()
	g._camera.force_update_scroll()
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(output.path_join("west-mill.png")) == OK, "capture of mill and meadow")
	g.player.position = Vector2(-740, 178)
	g.player.reset_physics_interpolation()
	g._camera.reset_smoothing()
	g._camera.force_update_scroll()
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(output.path_join("west-glade.png")) == OK, "capture of hidden spring and tree")
	metrics["render"] = captures

func finish() -> void:
	var result := {"checks":checks, "errors":issues, "metrics":metrics}
	var log := FileAccess.open(output.path_join("result.json"), FileAccess.WRITE)
	if log == null:
		quit(2)
		return
	log.store_line(JSON.stringify(result))
	log.close()
	print("CARLOS_P9_WEST ", JSON.stringify(result))
	quit(0 if issues.is_empty() else 1)
