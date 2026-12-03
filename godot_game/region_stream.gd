extends Node2D

signal activated(id: StringName)
signal deactivated(id: StringName)

const REGION_PATHS := ["res://regions/oak.tres", "res://regions/forest.tres", "res://regions/willow.tres"]
const PRELOAD_DISTANCE := 590.0

var definitions: Array[Resource] = []
var loaded: Dictionary = {}
var max_loaded := 0
var activation_max_ms := 0.0
var _requested: Dictionary = {}
var _gates: Dictionary = {}
var _wanted: Array[StringName] = []

func _init() -> void:
	for path in REGION_PATHS:
		definitions.append(load(path))

func _ready() -> void:
	# The starting village is the only synchronous region load.
	var first: Resource = definitions[0]
	_mount(first, load(first.terrain_scene))
	max_loaded = loaded.size()

func update_position(point: Vector2) -> void:
	_wanted.clear()
	for region in definitions:
		if point.x >= region.bounds.position.x - PRELOAD_DISTANCE and point.x < region.bounds.end.x + PRELOAD_DISTANCE:
			_wanted.append(region.id)
	for id in loaded.keys():
		if id not in _wanted:
			deactivated.emit(id)
			var node: Node = loaded[id]
			remove_child(node)
			node.queue_free()
			loaded.erase(id)
	for region in definitions:
		if region.id in _wanted and not loaded.has(region.id) and not _requested.has(region.id):
			var error := ResourceLoader.load_threaded_request(region.terrain_scene)
			if error == OK:
				_requested[region.id] = region
	for id in _requested.keys():
		var region: Resource = _requested[id]
		var status := ResourceLoader.load_threaded_get_status(region.terrain_scene)
		if status == ResourceLoader.THREAD_LOAD_LOADED:
			var scene: PackedScene = ResourceLoader.load_threaded_get(region.terrain_scene)
			if id in _wanted:
				_mount(region, scene)
			_requested.erase(id)
		elif status == ResourceLoader.THREAD_LOAD_FAILED:
			push_error("Region load failed: " + region.terrain_scene)
			_requested.erase(id)
	_update_gates()
	max_loaded = maxi(max_loaded, loaded.size())

func _mount(region: Resource, scene: PackedScene) -> void:
	var started := Time.get_ticks_usec()
	var node: Node2D = scene.instantiate()
	node.position = region.bounds.position
	add_child(node)
	loaded[region.id] = node
	activated.emit(region.id)
	activation_max_ms = maxf(activation_max_ms, (Time.get_ticks_usec() - started) / 1000.0)

func region_at(point: Vector2) -> Resource:
	for region in definitions:
		if region.bounds.has_point(point):
			return region
	return definitions[0]

func atlas_regions() -> Array:
	var result: Array = []
	for region in definitions:
		result.append({"id": region.id, "name": region.title, "bounds": region.bounds})
	return result

func atlas_places() -> Array:
	var result: Array = []
	for region in definitions:
		result.append_array(region.places)
	return result

func _update_gates() -> void:
	for index in range(definitions.size() - 1):
		var left: Resource = definitions[index]
		var right: Resource = definitions[index + 1]
		var closed: bool = loaded.has(left.id) != loaded.has(right.id)
		if closed and not _gates.has(index):
			var body := StaticBody2D.new()
			body.collision_layer = 1
			body.collision_mask = 0
			var collider := CollisionShape2D.new()
			var shape := RectangleShape2D.new()
			shape.size = Vector2(4, 576)
			collider.shape = shape
			body.position = Vector2(left.bounds.end.x, 288)
			body.add_child(collider)
			add_child(body)
			_gates[index] = body
		elif not closed and _gates.has(index):
			var body: Node = _gates[index]
			remove_child(body)
			body.queue_free()
			_gates.erase(index)
func ensure_region(id: StringName) -> void:
	if loaded.has(id):
		return
	for old_id in loaded.keys():
		deactivated.emit(old_id)
		var old_node: Node = loaded[old_id]
		remove_child(old_node)
		old_node.queue_free()
		loaded.erase(old_id)
	for region in definitions:
		if region.id == id:
			if _requested.has(id):
				_mount(region, ResourceLoader.load_threaded_get(region.terrain_scene))
				_requested.erase(id)
			else:
				_mount(region, load(region.terrain_scene))
			return
