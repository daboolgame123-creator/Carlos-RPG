extends "res://region_stream.gd"

const Chunk = preload("res://world_blockout/surface_chunk.gd")
const Definition = preload("res://regions/region_definition.gd")
const Plan = preload("res://world_blockout/surface_plan.gd")
const RADIUS := 1

var plan := Plan.new()
var mounted_count := 0
var evicted_count := 0
var pending_count := 0
var update_max_ms := 0.0
var _gate_open := false

func _init() -> void:
	super(false)

func _ready() -> void:
	pass

func set_gate(open: bool) -> void:
	if open == _gate_open:
		return
	_gate_open = open
	for chunk in loaded.values():
		chunk.set_gate(open)

func update_position(point: Vector2) -> void:
	var started := Time.get_ticks_usec()
	var center := Plan.tile_at(point)
	var wanted: Array[Vector2i] = []
	for y in range(-RADIUS, RADIUS + 1):
		for x in range(-RADIUS, RADIUS + 1):
			var tile := center + Vector2i(x, y)
			if plan.tile_bounds(tile).has_area():
				wanted.append(tile)
	wanted.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return Vector2(a - center).length_squared() < Vector2(b - center).length_squared())
	var ids := {}
	for tile in wanted:
		ids[_id(tile)] = true
	for id in loaded.keys():
		if not ids.has(id):
			_unmount(id)
			evicted_count += 1
	pending_count = 0
	for tile in wanted:
		if not loaded.has(_id(tile)):
			pending_count += 1
	if pending_count > 0:
		for tile in wanted:
			if not loaded.has(_id(tile)):
				_mount_tile(tile)
				pending_count -= 1
				break
	max_loaded = maxi(max_loaded, loaded.size())
	update_max_ms = maxf(update_max_ms, (Time.get_ticks_usec() - started) / 1000.0)

func contains_loaded_point(point: Vector2) -> bool:
	return plan.bounds.has_point(point) and loaded.has(_id(Plan.tile_at(point)))

func _mount_tile(tile: Vector2i) -> void:
	var started := Time.get_ticks_usec()
	var definition := Definition.new()
	definition.id = _id(tile)
	definition.bounds = plan.tile_bounds(tile)
	var chunk := Chunk.new()
	chunk.configure(plan, tile, _gate_open)
	_attach_region(definition, chunk, started)
	mounted_count += 1

func _id(tile: Vector2i) -> StringName:
	return StringName("%d:%d" % [tile.x, tile.y])
