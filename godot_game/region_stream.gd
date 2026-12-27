extends Node2D

signal activated(id: StringName)
signal deactivated(id: StringName)

const REGION_PATHS := ["res://regions/oak.tres", "res://regions/forest.tres", "res://regions/willow.tres", "res://regions/hollow.tres", "res://regions/wind.tres", "res://regions/central_west.tres"]
const PREFETCH := Vector2(520, 230)
const CaveInterior = preload("res://cave_interior.gd")
const WorldDefinition = preload("res://world/world_definition.gd")

var definitions: Array[Resource] = [] # Exterior road network and atlas only.
var _all_definitions: Array[Resource] = []
var loaded: Dictionary = {}
var max_loaded := 0
var activation_max_ms := 0.0
var _requested: Dictionary = {}
var _prepared_node: Node2D
var _prepared_id: StringName=&""
var _gates: Dictionary = {}
var _wanted: Array[StringName] = []
var _borders: Array[Dictionary] = []

var _world: WorldDefinition

func _init(initialize_authored := true, world: WorldDefinition = null) -> void:
	if not initialize_authored: return
	_world = world
	if _world != null:
		definitions.assign(_world.regions)
	else:
		for path in REGION_PATHS:
			definitions.append(load(path))
	_all_definitions.assign(definitions)
	if _world == null:
		_all_definitions.append(load("res://regions/cave_interior.tres"))
	for index in range(definitions.size()):
		for other in range(index + 1, definitions.size()):
			var edge := _shared_border(definitions[index].bounds, definitions[other].bounds)
			if edge.has_area():
				_borders.append({"a": definitions[index].id, "b": definitions[other].id, "rect": edge})

func _ready() -> void:
	var first: Resource = definitions[0] if _world == null else _world.region(_world.entry_region)
	var scene := load(first.terrain_scene) as PackedScene
	if scene != null:
		_mount(first, scene)
	max_loaded = loaded.size()

func update_position(point: Vector2) -> void:
	_wanted.clear()
	if _world == null and CaveInterior.contains(point):
		_wanted.append(CaveInterior.REGION_ID)
	else:
		for region in definitions:
			var view := Rect2(region.bounds.position - PREFETCH, region.bounds.size + PREFETCH * 2.0)
			if view.has_point(point):
				_wanted.append(region.id)
	for id in loaded.keys():
		if id not in _wanted:
			_unmount(id)
	for region in _all_definitions:
		if region.id in _wanted and not loaded.has(region.id) and not _requested.has(region.id):
			if ResourceLoader.load_threaded_request(region.terrain_scene) == OK:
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
	_attach_region(region,node,started)

func _attach_region(region: Resource,node: Node2D,started: int) -> void:
	# The cave bounds may expand without moving the saved local origin.
	node.position = CaveInterior.ORIGIN if _world == null and region.id == CaveInterior.REGION_ID else region.bounds.position
	add_child(node)
	loaded[region.id] = node
	activated.emit(region.id)
	activation_max_ms = maxf(activation_max_ms, (Time.get_ticks_usec() - started) / 1000.0)

func _unmount(id: StringName) -> void:
	deactivated.emit(id)
	var node: Node = loaded[id]
	remove_child(node)
	node.queue_free()
	loaded.erase(id)

func region_at(point: Vector2) -> Resource:
	for region in _all_definitions:
		if region.bounds.has_point(point):
			return region
	return definitions[0] if _world == null else null

# Unlike region_at(), this check never falls back to oak outside the
# authored world. Committed swept motion may enter only mounted terrain;
# ordinary collision still enforces walls and temporary streaming gates.
func contains_loaded_point(point: Vector2) -> bool:
	for region in _all_definitions:
		if loaded.has(region.id) and region.bounds.has_point(point):
			return true
	return false

func atlas_regions() -> Array:
	var result: Array = []
	for region in definitions:
		var entry := {"id": region.id, "name": region.title, "bounds": region.bounds, "roads": region.roads}
		if not region.atlas_short_title.is_empty():
			entry["short_name"] = region.atlas_short_title
		if not region.waterways.is_empty():
			entry["waterways"] = region.waterways
		result.append(entry)
	return result

func atlas_places(include_regions := false) -> Array:
	var result: Array = []
	for region in definitions:
		result.append_array(region.places)
		if include_regions:
			result.append({"id": region.id, "name": region.title, "position": region.bounds.get_center(),
				"description": "منطقة مكتشفة"})
	return result

func _update_gates() -> void:
	for index in range(_borders.size()):
		var border: Dictionary = _borders[index]
		var closed: bool = loaded.has(border.a) != loaded.has(border.b)
		if closed and not _gates.has(index):
			var body := StaticBody2D.new()
			body.collision_layer = 1
			body.collision_mask = 0
			var collider := CollisionShape2D.new()
			var shape := RectangleShape2D.new()
			var edge: Rect2 = border.rect
			shape.size = edge.size
			collider.shape = shape
			body.position = edge.get_center()
			body.add_child(collider)
			add_child(body)
			_gates[index] = body
		elif not closed and _gates.has(index):
			var body: Node = _gates[index]
			remove_child(body)
			body.queue_free()
			_gates.erase(index)

# Crossing requests are made on the main thread; the resource loader owns
# background IO. No scene-tree or rendering mutation on worker threads.
func request_crossing(id: StringName) -> bool:
	if loaded.has(id) or _requested.has(id): return true
	for region in _all_definitions:
		if region.id == id:
			if ResourceLoader.load_threaded_request(region.terrain_scene) != OK: return false
			_requested[id]=region
			return true
	return false

func crossing_status(id: StringName) -> int:
	if loaded.has(id): return ResourceLoader.THREAD_LOAD_LOADED
	if not _requested.has(id): return ResourceLoader.THREAD_LOAD_INVALID_RESOURCE
	return ResourceLoader.load_threaded_get_status(_requested[id].terrain_scene)

# Prepare a detached scene on the main thread after threaded IO finishes.
# Mount it on a subsequent presented frame. The old authoritative region
# stays attached until commit; a failed/cancelled request cannot teleport.
func prepare_crossing(id: StringName) -> bool:
	discard_crossing()
	if loaded.has(id): return true
	if crossing_status(id)!=ResourceLoader.THREAD_LOAD_LOADED: return false
	var scene: PackedScene=ResourceLoader.load_threaded_get(_requested[id].terrain_scene) as PackedScene
	_requested.erase(id)
	if scene==null: return false
	var node: Node=scene.instantiate()
	if not node is Node2D:
		if is_instance_valid(node): node.free()
		return false
	_prepared_node=node as Node2D
	_prepared_id=id
	return true

func discard_crossing() -> void:
	if is_instance_valid(_prepared_node): _prepared_node.free()
	_prepared_node=null
	_prepared_id=&""

func _exit_tree() -> void:
	discard_crossing()

func ensure_region(id: StringName, ready_only:=false) -> bool:
	if loaded.has(id): return true
	if ready_only and _prepared_id==id and is_instance_valid(_prepared_node):
		for region in _all_definitions:
			if region.id!=id: continue
			var node:=_prepared_node
			_prepared_node=null
			_prepared_id=&""
			for old_id in loaded.keys(): _unmount(old_id)
			_attach_region(region,node,Time.get_ticks_usec())
			return true
	for region in _all_definitions:
		if region.id != id: continue
		var scene: PackedScene
		if _requested.has(id):
			if ready_only and crossing_status(id)!=ResourceLoader.THREAD_LOAD_LOADED: return false
			scene=ResourceLoader.load_threaded_get(region.terrain_scene) as PackedScene
			_requested.erase(id)
		elif not ready_only:
			scene=load(region.terrain_scene) as PackedScene
		if scene==null: return false
		# Keep the old scene intact if loading failed.
		for old_id in loaded.keys(): _unmount(old_id)
		_mount(region,scene)
		return true
	return false

# Resume is a paused main-thread operation. Unlike ensure_region(), this
# restores the primary scene AND the saved live exterior actor regions,
# without evicting the primary on each mount. No format or world ticks.
# The ordinary streamer resumes its existing prefetch/eviction policy next.
func restore_saved_regions(primary: StringName, pose_regions: Array[StringName]) -> bool:
	if not ensure_region(primary): return false
	if primary!=CaveInterior.REGION_ID:
		for region in definitions:
			if region.id not in pose_regions or loaded.has(region.id): continue
			var scene: PackedScene
			if _requested.has(region.id):
				scene=ResourceLoader.load_threaded_get(region.terrain_scene) as PackedScene
				_requested.erase(region.id)
			else:
				scene=load(region.terrain_scene) as PackedScene
			if scene==null: return false
			_mount(region,scene)
	_update_gates()
	max_loaded=maxi(max_loaded,loaded.size())
	return true

func _shared_border(a: Rect2, b: Rect2) -> Rect2:
	var top := maxf(a.position.y, b.position.y)
	var bottom := minf(a.end.y, b.end.y)
	var left := maxf(a.position.x, b.position.x)
	var right := minf(a.end.x, b.end.x)
	if bottom > top:
		if is_equal_approx(a.end.x, b.position.x):
			return Rect2(a.end.x - 2, top, 4, bottom - top)
		if is_equal_approx(b.end.x, a.position.x):
			return Rect2(b.end.x - 2, top, 4, bottom - top)
	if right > left:
		if is_equal_approx(a.end.y, b.position.y):
			return Rect2(left, a.end.y - 2, right - left, 4)
		if is_equal_approx(b.end.y, a.position.y):
			return Rect2(left, b.end.y - 2, right - left, 4)
	return Rect2()
