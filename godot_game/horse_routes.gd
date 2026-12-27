extends RefCounted

# Immutable collision geometry, shared by sessions. Reading SceneState creates
# no terrain/view nodes and leaves offscreen horse travel subject to the same
# authored walls, water, bridge rails and regional portals as loaded travel.
const RADIUS := 7.05
const CELL := 64.0
const AuthoredPatch = preload("res://world_authoring/authored_patch.gd")
static var _built := false
static var _valid := true
static var _bounds: Array[Rect2] = []
static var _obstacles: Array[Dictionary] = []
static var _recovery_water: Array[PackedVector2Array] = []
static var _authored_obstacles: Array[PackedVector2Array] = []
static var _cells := {}
static var _graph := AStar2D.new()
static var _ids := {}
static var build_ms := 0.0

func configure(regions: Array) -> void:
	if _built: return
	var started := Time.get_ticks_usec()
	var segments: Array[Dictionary] = []
	var vertices: Array[Vector2] = []
	for region in regions:
		_bounds.append(region.bounds)
		_read_terrain(region)
		if region.authored_scene != null:
			_read_authored_patch(region.authored_scene, region.bounds.position)
		for road in region.roads:
			for point in road: vertices.append(point)
			for index in range(road.size() - 1):
				var a: Vector2 = road[index]
				var b: Vector2 = road[index + 1]
				var points: Array[Vector2] = [a, b]
				var steps := ceili(a.distance_to(b) / 48.0)
				for step in range(1, steps): points.append(a.lerp(b, float(step) / steps))
				segments.append({"a": a, "b": b, "points": points})
	for index in segments.size():
		var segment: Dictionary = segments[index]
		for other in range(index + 1, segments.size()):
			var cross: Variant = Geometry2D.segment_intersects_segment(segment.a, segment.b, segments[other].a, segments[other].b)
			if cross != null:
				segment.points.append(cross)
				segments[other].points.append(cross)
		# Some branch road centerlines end within a pixel of a curved main
		# road. Join only the actual, clear gap; never join opposite banks.
		for point in vertices:
			var projected := Geometry2D.get_closest_point_to_segment(point, segment.a, segment.b)
			if point.distance_to(projected) <= 6.0 and segment_clear(point, projected):
				segment.points.append(projected)
				_connect(point, projected)
		var direction: Vector2 = segment.b - segment.a
		segment.points.sort_custom(func(a: Vector2, b: Vector2) -> bool: return (a - segment.a).dot(direction) < (b - segment.a).dot(direction))
		for point in range(segment.points.size() - 1): _connect(segment.points[point], segment.points[point + 1])
	_built = true
	build_ms = (Time.get_ticks_usec() - started) / 1000.0

func _read_terrain(region: Resource) -> void:
	var scene: PackedScene = load(region.terrain_scene)
	var data := scene.get_state()
	for node in data.get_node_count():
		var kind := data.get_node_type(node)
		if kind not in [&"CollisionShape2D", &"CollisionPolygon2D"]: continue
		var properties := {}
		for prop in data.get_node_property_count(node):
			properties[data.get_node_property_name(node, prop)] = data.get_node_property_value(node, prop)
		# All current baked collider transforms are translations under this
		# root. Fail closed if an incompatible authored format is introduced.
		if str(data.get_node_path(node)).trim_prefix("./").get_base_dir() != "TerrainColliders" \
			or properties.has(&"rotation") or properties.has(&"scale"):
			_valid = false
			continue
		var origin: Vector2 = region.bounds.position + properties.get(&"position", Vector2.ZERO)
		var polygon := PackedVector2Array()
		if kind == &"CollisionShape2D":
			var shape: Variant = properties.get(&"shape")
			if not shape is RectangleShape2D:
				_valid = false
				continue
			var half: Vector2 = shape.size * 0.5
			polygon = PackedVector2Array([origin - half, origin + Vector2(half.x, -half.y), origin + half, origin + Vector2(-half.x, half.y)])
		else:
			for point in properties.get(&"polygon", PackedVector2Array()): polygon.append(origin + point)
		if polygon.size() < 3:
			_valid = false
			continue
		_add_obstacle(polygon)
		if kind == &"CollisionPolygon2D" and str(data.get_node_name(node)).begins_with("RecoveryWater"):
			_recovery_water.append(polygon)

func _read_authored_patch(scene: PackedScene, origin: Vector2) -> void:
	var patch := scene.instantiate() as AuthoredPatch
	if patch.is_valid():
		for footprint in patch.footprints():
			var polygon := Transform2D(0.0, origin) * footprint
			_authored_obstacles.append(polygon)
			_add_obstacle(polygon)
	patch.free()

static func _add_obstacle(polygon: PackedVector2Array) -> void:
	var rect := Rect2(polygon[0], Vector2.ZERO)
	for point in polygon: rect = rect.expand(point)
	var id := _obstacles.size()
	_obstacles.append({"rect": rect, "polygon": polygon})
	for cell in _cover(rect):
		if not _cells.has(cell): _cells[cell] = []
		_cells[cell].append(id)

static func _cover(rect: Rect2) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for x in range(floori(rect.position.x / CELL), floori(rect.end.x / CELL) + 1):
		for y in range(floori(rect.position.y / CELL), floori(rect.end.y / CELL) + 1): cells.append(Vector2i(x,y))
	return cells

static func inside(point: Vector2, radius: float = RADIUS) -> bool:
	for offset in [Vector2(radius,radius), Vector2(-radius,radius), Vector2(radius,-radius), Vector2(-radius,-radius)]:
		var found := false
		for rect in _bounds:
			if rect.has_point(point + offset): found = true
		if not found: return false
	return true

static func segment_clear(a: Vector2, b: Vector2, radius: float = RADIUS) -> bool:
	if not _valid or not inside(a,radius) or not inside(b,radius): return false
	var rect := Rect2(a, Vector2.ZERO).expand(b).grow(radius)
	var checked := {}
	for cell in _cover(rect):
		for id in _cells.get(cell, []):
			if checked.has(id): continue
			checked[id] = true
			var obstacle: Dictionary = _obstacles[id]
			if not obstacle.rect.intersects(rect, true): continue
			var polygon: PackedVector2Array = obstacle.polygon
			if Geometry2D.is_point_in_polygon(a, polygon) or Geometry2D.is_point_in_polygon(b, polygon): return false
			for edge in polygon.size():
				var c := polygon[edge]
				var d := polygon[(edge + 1) % polygon.size()]
				if Geometry2D.segment_intersects_segment(a,b,c,d) != null: return false
				if minf(a.distance_squared_to(Geometry2D.get_closest_point_to_segment(a,c,d)),
					minf(b.distance_squared_to(Geometry2D.get_closest_point_to_segment(b,c,d)),
					minf(c.distance_squared_to(Geometry2D.get_closest_point_to_segment(c,a,b)),
					d.distance_squared_to(Geometry2D.get_closest_point_to_segment(d,a,b))))) <= radius * radius: return false
	return true

# Resume compatibility checks the tagged basins and editable footprints.
static func recovery_required(point: Vector2, radius: float) -> bool:
	return _overlaps(_recovery_water, point, radius) or authored_recovery_required(point, radius)

static func authored_recovery_required(point: Vector2, radius: float) -> bool:
	return _overlaps(_authored_obstacles, point, radius)

static func _overlaps(polygons: Array[PackedVector2Array], point: Vector2, radius: float) -> bool:
	for poly in polygons:
		if Geometry2D.is_point_in_polygon(point,poly): return true
		for i in range(poly.size()):
			var nearest:=Geometry2D.get_closest_point_to_segment(point,poly[i],poly[(i+1)%poly.size()])
			if point.distance_squared_to(nearest)<=radius*radius: return true
	return false

static func recovery_position(point: Vector2, radius: float, bounds: Rect2, allowed: Callable, terrain_blocked := Callable()) -> Vector2:
	var custom := terrain_blocked.is_valid()
	if not (terrain_blocked.call(point, radius) if custom else recovery_required(point, radius)): return point
	# Deterministic nearest sample on a 2px grid, local to the original
	# physical map. No world-spanning fallback, no RNG, no time advance.
	var clearance:=radius+0.15
	var interior:=bounds.grow(-clearance-2.0)
	var best:=Vector2.INF
	var best_d:=180.0*180.0+0.001
	# Search concentric 2px square rings. Once the next ring cannot
	# improve Euclidean distance, the search is complete.
	for ring in range(1,91):
		var extent:=2*ring
		if float(extent*extent)>=best_d: break
		for x in range(-extent,extent+1,2):
			for y in range(-extent,extent+1,2):
				if absi(x)!=extent and absi(y)!=extent: continue
				var d:=float(x*x+y*y)
				if d>=best_d: continue
				var candidate:=point+Vector2(x,y)
				if not interior.has_point(candidate) or not allowed.call(candidate): continue
				if not (not terrain_blocked.call(candidate, clearance) if custom else segment_clear(candidate, candidate, clearance)): continue
				best=candidate
				best_d=d
	return best

static func _id(point: Vector2) -> int:
	var key := Vector2i(roundi(point.x * 100.0), roundi(point.y * 100.0))
	if not _ids.has(key):
		_ids[key] = _ids.size()
		_graph.add_point(_ids[key], point)
	return _ids[key]

static func _connect(a: Vector2, b: Vector2) -> void:
	if not segment_clear(a,b): return
	var first := _id(a)
	var second := _id(b)
	if first != second: _graph.connect_points(first, second)

static func _anchors(point: Vector2) -> Array[int]:
	var candidates: Array = Array(_graph.get_point_ids())
	candidates.sort_custom(func(a: int, b: int) -> bool: return point.distance_squared_to(_graph.get_point_position(a)) < point.distance_squared_to(_graph.get_point_position(b)))
	var result: Array[int] = []
	# Local attachments do not need visibility scans to every remote road
	# node, especially when four nearby nodes already reach the bridge.
	for id in candidates.slice(0,64):
		if segment_clear(point, _graph.get_point_position(id)):
			result.append(id)
			if result.size() == 8: break
	return result

func path(from: Vector2, to: Vector2) -> PackedVector2Array:
	if segment_clear(from,to): return PackedVector2Array([from,to])
	var first := _anchors(from)
	var last := _anchors(to)
	if first.is_empty() or last.is_empty(): return PackedVector2Array()
	_graph.add_point(1000000, from)
	_graph.add_point(1000001, to)
	for id in first: _graph.connect_points(1000000, id)
	for id in last: _graph.connect_points(1000001, id)
	var result := _graph.get_point_path(1000000,1000001)
	_graph.remove_point(1000000)
	_graph.remove_point(1000001)
	return result
