extends "res://region_stream.gd"

const Chunk = preload("res://world_blockout/surface_chunk.gd")
const Definition = preload("res://regions/region_definition.gd")
const Plan = preload("res://world_blockout/surface_plan.gd")
const Oak = preload("res://world_blockout/authoring/oak_patch.tscn")
const RADIUS := 1
const LOOK_AHEAD_SECONDS := 0.75
const MAX_LOOK_AHEAD := 2700.0
const FOOT_CLEARANCE := 8.0

var plan := Plan.new()
var mounted_count := 0
var evicted_count := 0
var pending_count := 0
var update_max_ms := 0.0
var max_builds_per_update := 0
var _gate_open := false
var _mounted_frames := {}
var _oak_patch: Node2D
var _oak_mounted_frame := -1
var _oak_local_bounds := Rect2()

func _init() -> void:
	super(false)
	var scene_state := Oak.get_state()
	for property in scene_state.get_node_property_count(0):
		if scene_state.get_node_property_name(0, property) == &"editable_bounds":
			_oak_local_bounds = scene_state.get_node_property_value(0, property)
			break

func _ready() -> void:
	pass

func set_gate(open: bool) -> void:
	if open == _gate_open:
		return
	_gate_open = open
	for chunk in loaded.values():
		chunk.set_gate(open)

func update_position(point: Vector2) -> void:
	update_approach(point)

func update_approach(point: Vector2, velocity := Vector2.ZERO, landing := Vector2.INF) -> void:
	var started := Time.get_ticks_usec()
	var center := Plan.tile_at(point)
	var priority: Array[Vector2i] = []
	var wanted: Array[Vector2i] = []
	if landing.is_finite():
		_add_area(priority, Rect2(landing, Vector2.ZERO).grow(FOOT_CLEARANCE))
	_add_area(priority, Rect2(point, Vector2.ZERO).expand(point + velocity / Engine.physics_ticks_per_second).grow(FOOT_CLEARANCE))
	for y in range(-RADIUS, RADIUS + 1):
		for x in range(-RADIUS, RADIUS + 1):
			var tile := center + Vector2i(x, y)
			if plan.tile_bounds(tile).has_area():
				wanted.append(tile)
	wanted.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return Vector2(a - center).length_squared() < Vector2(b - center).length_squared())
	if not velocity.is_zero_approx():
		var ahead := point + (velocity * LOOK_AHEAD_SECONDS).limit_length(MAX_LOOK_AHEAD)
		var ahead_tiles: Array[Vector2i] = []
		_add_area(ahead_tiles, Rect2(point, Vector2.ZERO).expand(ahead).grow(FOOT_CLEARANCE))
		ahead_tiles.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
			return Vector2(a - center).length_squared() < Vector2(b - center).length_squared())
		for tile in ahead_tiles:
			if tile not in priority:
				priority.append(tile)
	for tile in wanted:
		if tile not in priority:
			priority.append(tile)
	var ids := {}
	for tile in priority:
		ids[_id(tile)] = true
	for id in loaded.keys():
		if not ids.has(id):
			_unmount(id)
			_mounted_frames.erase(id)
			evicted_count += 1
	_sync_oak(priority)
	var built := 0
	var budget := 2 if landing.is_finite() or velocity.length() > 180.0 else 1
	pending_count = 0
	for tile in priority:
		if loaded.has(_id(tile)):
			continue
		if built < budget:
			_mount_tile(tile)
			built += 1
		else:
			pending_count += 1
	max_builds_per_update = maxi(max_builds_per_update, built)
	max_loaded = maxi(max_loaded, loaded.size())
	update_max_ms = maxf(update_max_ms, (Time.get_ticks_usec() - started) / 1000.0)

func _add_area(tiles: Array[Vector2i], area: Rect2) -> void:
	var first := Plan.tile_at(area.position)
	var last := Plan.tile_at(area.end)
	for y in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			var tile := Vector2i(x, y)
			if plan.tile_bounds(tile).has_area() and tile not in tiles:
				tiles.append(tile)

func contains_loaded_point(point: Vector2) -> bool:
	return plan.bounds.has_point(point) and loaded.has(_id(Plan.tile_at(point)))

func motion_ready(from: Vector2, to: Vector2) -> bool:
	if not plan.bounds.grow(-FOOT_CLEARANCE).has_point(to):
		return false
	var tiles: Array[Vector2i] = []
	var area := Rect2(from, Vector2.ZERO).expand(to).grow(FOOT_CLEARANCE)
	_add_area(tiles, area)
	var physics_frame := Engine.get_physics_frames()
	for tile in tiles:
		var id := _id(tile)
		if not loaded.has(id) or int(_mounted_frames[id]) >= physics_frame:
			return false
	return not area.intersects(oak_bounds()) or (
		is_instance_valid(_oak_patch) and _oak_mounted_frame < physics_frame)

func oak_bounds() -> Rect2:
	return Rect2(plan.site_position("oak") + _oak_local_bounds.position, _oak_local_bounds.size)

func _sync_oak(wanted: Array[Vector2i]) -> void:
	var needed := false
	for tile in wanted:
		if plan.tile_bounds(tile).intersects(oak_bounds()):
			needed = true
			break
	if needed and not is_instance_valid(_oak_patch):
		_oak_patch = Oak.instantiate()
		_oak_patch.position = plan.site_position("oak")
		_oak_mounted_frame = Engine.get_physics_frames()
		add_child(_oak_patch)
	elif not needed and is_instance_valid(_oak_patch):
		remove_child(_oak_patch)
		_oak_patch.queue_free()
		_oak_patch = null

func _mount_tile(tile: Vector2i) -> void:
	var started := Time.get_ticks_usec()
	var definition := Definition.new()
	definition.id = _id(tile)
	definition.bounds = plan.tile_bounds(tile)
	var chunk := Chunk.new()
	chunk.configure(plan, tile, _gate_open)
	_attach_region(definition, chunk, started)
	_mounted_frames[definition.id] = Engine.get_physics_frames()
	mounted_count += 1

func _id(tile: Vector2i) -> StringName:
	return StringName("%d:%d" % [tile.x, tile.y])
