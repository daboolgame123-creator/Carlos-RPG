extends SceneTree

const Lab := preload("lab.tscn")
const Stream := preload("res://world_blockout/surface_stream.gd")
const Catalog := preload("res://world_blockout/authoring/catalog.gd")
const Plan := preload("res://world_blockout/surface_plan.gd")
const Patch := preload("ground_patch.gd")
const WEST := Vector2i(17, 18)
const EAST := Vector2i(18, 18)

var failures: Array[String] = []
var count := 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var lab := Lab.instantiate()
	lab.pilot_enabled = false
	root.add_child(lab)
	await physics_frame
	_check(lab.FIELD.size == Vector2(1024, 1024), "lab extent")
	_check(lab.get_node("Ground/Hybrid").get_child_count() == 4, "four independently drawn patches")
	_check(is_equal_approx(lab.camera.zoom.x, 0.68), "play zoom")
	_check(lab.player.role == &"player" and lab.player.scale == Vector2.ONE
		and lab.get_node("Subjects/CharacterC").scale == Vector2(0.5, 0.5), "live player and C scale")
	_check(lab.get_node("Subjects").y_sort_enabled and lab.get_node("Subjects/Flowers1").is_in_group("surface_decoration"),
		"editable subjects and Y-sort")
	lab.set_lighting(true)
	_check(lab.get_node("Light").color.r < 0.55 and lab.get_node("Subjects/ReedHouse/Windows").visible, "native night tint and house lamps")
	await physics_frame
	_check(_blocks(lab, Vector2(745, 376)), "river blocks player")
	_check(not _blocks(lab, Vector2(690, 538)), "bridge opening remains walkable")
	_check(_blocks(lab, Vector2(390, 430)), "house footprint remains solid")
	lab.player.position = Vector2(618, 538)
	lab.player.reset_physics_interpolation()
	for i in 170:
		await physics_frame
		lab.move_player(Vector2.RIGHT, 1.0 / 60.0)
	_check(lab.player.position.x > 754.0, "player walks across the bridge with existing actor")
	lab.free()
	if OS.get_environment("CARLOS_AUTHORING_FIXTURE") == "1" and FileAccess.file_exists("res://authoring-fixture.txt"):
		await _verify_stream()
	else:
		_check(false, "disposable authoring fixture required")

	if failures.is_empty():
		print("CARLOS_P9_HYBRID PASS %d" % count)
	else:
		for failure in failures:
			push_error(failure)
	quit(0 if failures.is_empty() else 1)

func _verify_stream() -> void:
	var plan := Plan.new()
	var seam: Vector2 = plan.tile_bounds(EAST).position + Vector2(0, 512)
	var field_origin := seam - Vector2(512, 0)
	for tile in [WEST, EAST]:
		var path := Catalog.path_for(tile)
		if FileAccess.file_exists(path):
			_check(false, "fixture would overwrite " + path)
			return
		var bounds := plan.tile_bounds(tile)
		if Catalog.create_tile(path, bounds) != OK:
			_check(false, "fixture authoring scene creation")
			return
		var authored := (load(path) as PackedScene).instantiate()
		var piece := Patch.new()
		piece.name = "HybridGround"
		piece.position = (field_origin if tile == WEST else seam) - bounds.position
		piece.patch_size = Vector2(512, 1024)
		piece.field_origin = field_origin
		piece.z_index = -2
		piece.add_to_group(&"surface_decoration", true)
		authored.get_node("Props").add_child(piece)
		piece.owner = authored
		var packed := PackedScene.new()
		_check(authored.is_valid() and packed.pack(authored) == OK
			and ResourceSaver.save(packed, path) == OK, "save authoring patch through scene catalog")
		authored.free()
	var stream := Stream.new()
	root.add_child(stream)
	await _settle(stream, seam)
	_test_patches(stream, seam, field_origin)
	await _settle(stream, Vector2(54000, 51000))
	_check(not stream.authored_tiles.has(&"17:18") and not stream.authored_tiles.has(&"18:18"), "both patches unloaded")
	await _settle(stream, seam)
	_test_patches(stream, seam, field_origin)
	stream.free()
	for tile in [WEST, EAST]:
		_check(DirAccess.remove_absolute(ProjectSettings.globalize_path(Catalog.path_for(tile))) == OK, "remove disposable patch")

func _test_patches(stream: Node2D, seam: Vector2, origin: Vector2) -> void:
	var western: Node2D = stream.authored_tiles.get(&"17:18")
	var eastern: Node2D = stream.authored_tiles.get(&"18:18")
	_check(western != null and eastern != null, "streamer mounted both hybrid decorations")
	if western == null or eastern == null:
		return
	var left := western.get_node("Props/HybridGround")
	var right := eastern.get_node("Props/HybridGround")
	_check(left.global_position == origin and right.global_position == seam
		and left.global_position.x + left.patch_size.x == right.global_position.x, "patches meet without overlap")
	_check(left.field_origin == origin and right.field_origin == origin
		and left.material.shader != null and right.material.shader != null
		and western.footprints().is_empty() and eastern.footprints().is_empty(), "shared world phase and callback-free physics")

func _settle(stream: Node2D, at: Vector2) -> void:
	for frame in 12:
		stream.update_position(at)
		await process_frame

func _blocks(lab: Node2D, at: Vector2) -> bool:
	var query := PhysicsPointQueryParameters2D.new()
	query.position = at
	query.collision_mask = 1
	return not lab.get_world_2d().direct_space_state.intersect_point(query).is_empty()

func _check(ok: bool, message: String) -> void:
	count += 1
	if not ok:
		failures.append(message)
