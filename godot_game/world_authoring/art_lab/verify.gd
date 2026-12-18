extends SceneTree

const Lab := preload("res://world_authoring/art_lab/art_lab.tscn")
const Tiles := preload("res://assets/world/shared/terrain/diagnostic.tres")
const Plan := preload("res://world_blockout/surface_plan.gd")
const Catalog := preload("res://world_blockout/authoring/catalog.gd")
const Stream := preload("res://world_blockout/surface_stream.gd")
const WEST := Vector2i(17, 18)
const EAST := Vector2i(18, 18)
const CORNERS := [
	TileSet.CELL_NEIGHBOR_TOP_LEFT_CORNER, TileSet.CELL_NEIGHBOR_TOP_RIGHT_CORNER,
	TileSet.CELL_NEIGHBOR_BOTTOM_RIGHT_CORNER, TileSet.CELL_NEIGHBOR_BOTTOM_LEFT_CORNER,
]

var failures: Array[String] = []
var checks := 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() == 2 and args[0] == "--capture":
		root.mode = Window.MODE_WINDOWED
		root.size = Vector2i(1280, 720)
	var lab := Lab.instantiate()
	root.add_child(lab)
	await process_frame
	_check(lab.player.role == &"player" and lab.player.scale == Vector2.ONE, "live player at unit scale")
	_check(lab.get_node("Subjects").y_sort_enabled and lab.camera.zoom == Vector2.ONE, "Y sort and native zoom")
	_check(Tiles.tile_size == Vector2i(32, 32) and Plan.CHUNK == 64 * Tiles.tile_size.x, "grid divides the stream chunk")
	var samples := lab.get_node("TerrainSamples")
	for family in 4:
		var layer := samples.get_child(family) as TileMapLayer
		_check(layer.tile_set == Tiles and not layer.get_used_cells().is_empty()
			and not layer.collision_enabled and not layer.navigation_enabled, "visual layer %d" % family)
		_check(Tiles.get_terrain_set_mode(family) == TileSet.TERRAIN_MODE_MATCH_CORNERS, "native corner mode")
		for mask in range(1, 16):
			var data: TileData = Tiles.get_source(0).get_tile_data(Vector2i(mask, family), 0)
			var actual := 0
			for bit in CORNERS.size():
				if data.get_terrain_peering_bit(CORNERS[bit]) == 0:
					actual |= 1 << bit
			_check(actual == mask and data.terrain == 0 and data.terrain_set == family, "atlas corner mask %d/%d" % [family, mask])
	if args.size() == 2 and args[0] == "--capture":
		await RenderingServer.frame_post_draw
		_check(root.get_texture().get_image().save_png(args[1]) == OK, "render saved")
	lab.free()
	if OS.get_environment("CARLOS_AUTHORING_FIXTURE") != "1" or not FileAccess.file_exists("res://authoring-fixture.txt"):
		_check(false, "stream gate requires a disposable project")
	else:
		await _verify_stream()
	if failures.is_empty():
		print("CARLOS_P9_ART_LAB PASS %d" % checks)
	else:
		for failure in failures:
			push_error(failure)
	quit(0 if failures.is_empty() else 1)

func _verify_stream() -> void:
	var plan := Plan.new()
	var solved := TileMapLayer.new()
	solved.tile_set = Tiles
	var road: Array[Vector2i] = []
	for y in range(20, 24):
		for x in range(60, 68):
			road.append(Vector2i(x, y))
	solved.set_cells_terrain_connect(road, 1, 0, false)
	var expected := {}
	for tile in [WEST, EAST]:
		var path := Catalog.path_for(tile)
		if FileAccess.file_exists(path):
			_check(false, "fixture would overwrite authored scene")
			solved.free()
			return
		var bounds := plan.tile_bounds(tile)
		var err := Catalog.create_tile(path, bounds)
		if err != OK:
			_check(false, "create native chunk: %s" % error_string(err))
			solved.free()
			return
		var patch := (load(path) as PackedScene).instantiate()
		var layer := TileMapLayer.new()
		layer.name = "RoadSample"
		layer.tile_set = Tiles
		layer.add_to_group(&"surface_decoration", true)
		layer.collision_enabled = false
		layer.navigation_enabled = false
		layer.z_index = -2
		var column_start: int = (tile.x - WEST.x) * 64
		var cells := {}
		for cell in solved.get_used_cells():
			if cell.x >= column_start and cell.x < column_start + 64:
				var local := cell - Vector2i(column_start, 0)
				layer.set_cell(local, solved.get_cell_source_id(cell), solved.get_cell_atlas_coords(cell),
					solved.get_cell_alternative_tile(cell))
				cells[local] = _identity(layer, local)
		expected[tile] = cells
		patch.get_node("Props").add_child(layer)
		layer.owner = patch
		var packed := PackedScene.new()
		_check(not cells.is_empty() and patch.is_valid() and packed.pack(patch) == OK
			and ResourceSaver.save(packed, path) == OK, "pack validated visual layer inside authored Props")
		patch.free()
	solved.free()

	var stream := Stream.new()
	root.add_child(stream)
	var seam: Vector2 = plan.tile_bounds(EAST).position + Vector2(0, 672)
	await _settle(stream, seam)
	_compare_loaded(stream, expected)
	if stream.authored_tiles.has(&"17:18") and stream.authored_tiles.has(&"18:18"):
		var left: TileMapLayer = stream.authored_tiles[&"17:18"].get_node("Props/RoadSample")
		var right: TileMapLayer = stream.authored_tiles[&"18:18"].get_node("Props/RoadSample")
		for y in range(20, 24):
			var a := Vector2i(63, y)
			var b := Vector2i(0, y)
			var l := left.get_cell_tile_data(a)
			var r := right.get_cell_tile_data(b)
			_check(l != null and r != null and left.to_global(left.map_to_local(a)) + Vector2(32, 0)
				== right.to_global(right.map_to_local(b)), "adjacent world cell centers")
			_check(l != null and r != null and l.terrain == 0 and r.terrain == 0
				and l.get_terrain_peering_bit(CORNERS[1]) == r.get_terrain_peering_bit(CORNERS[0])
				and l.get_terrain_peering_bit(CORNERS[2]) == r.get_terrain_peering_bit(CORNERS[3]), "road transition matches at seam")
	await _settle(stream, Vector2(54000, 51000))
	_check(not stream.authored_tiles.has(&"17:18") and not stream.authored_tiles.has(&"18:18"), "both visual patches evict")
	await _settle(stream, seam)
	_compare_loaded(stream, expected)
	stream.free()

func _settle(stream: Node2D, point: Vector2) -> void:
	for i in 12:
		stream.update_position(point)
		await process_frame

func _compare_loaded(stream: Node2D, expected: Dictionary) -> void:
	for tile: Vector2i in expected:
		var id := StringName("%d:%d" % [tile.x, tile.y])
		var patch: Node2D = stream.authored_tiles.get(id)
		_check(patch != null, "streamer mounted authored chunk " + id)
		if patch == null:
			continue
		var layer := patch.get_node("Props/RoadSample") as TileMapLayer
		var actual := {}
		for cell in layer.get_used_cells():
			actual[cell] = _identity(layer, cell)
		_check(actual == expected[tile] and patch.footprints().is_empty()
			and not layer.collision_enabled and not layer.navigation_enabled, "serialized cells survive streaming without physics")

func _identity(layer: TileMapLayer, cell: Vector2i) -> Array:
	return [layer.get_cell_source_id(cell), layer.get_cell_atlas_coords(cell), layer.get_cell_alternative_tile(cell)]

func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures.append(message)
