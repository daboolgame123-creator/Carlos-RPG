extends RefCounted
## Routes in one greybox arena. Terrain is static, so cache a visibility graph
## for each existing collision radius. Use actual body sweeps for live steering.
var bounds := Rect2()
var blockers: Array[Rect2] = []
var _graphs: Dictionary = {}


func configure(area: Rect2, solids: Array[Rect2]) -> void:
	bounds = area
	blockers = solids.duplicate()
	_graphs.clear()


func fits(point: Vector2, radius: float) -> bool:
	if not bounds.grow(-radius).has_point(point):
		return false
	for solid in blockers:
		if solid.grow(radius).has_point(point):
			return false
	return true


func segment_clear(origin: Vector2, destination: Vector2, radius: float) -> bool:
	if not fits(origin, radius) or not fits(destination, radius):
		return false
	for solid in blockers:
		var corners := _corners(solid.grow(radius))
		for i in corners.size():
			if Geometry2D.segment_intersects_segment(origin, destination, corners[i], corners[(i + 1) % 4]) != null:
				return false
	return true


func waypoint(origin: Vector2, destination: Vector2, radius: float) -> Vector2:
	if segment_clear(origin, destination, radius):
		return destination
	if not fits(origin, radius) or not fits(destination, radius):
		return Vector2.INF
	if not _graphs.has(radius):
		_graphs[radius] = _build_graph(radius)
	var graph: AStar2D = _graphs[radius]
	var corners := graph.get_point_ids()
	var start := graph.get_available_point_id()
	graph.add_point(start, origin)
	var finish := graph.get_available_point_id()
	graph.add_point(finish, destination)
	for id in corners:
		var point := graph.get_point_position(id)
		if segment_clear(origin, point, radius):
			graph.connect_points(start, id)
		if segment_clear(destination, point, radius):
			graph.connect_points(finish, id)
	var route := graph.get_point_path(start, finish) if graph.get_point_connections(start).size() > 0 and graph.get_point_connections(finish).size() > 0 else PackedVector2Array()
	graph.remove_point(start)
	graph.remove_point(finish)
	return route[1] if route.size() >= 2 else Vector2.INF


func _build_graph(radius: float) -> AStar2D:
	var graph := AStar2D.new()
	for solid in blockers:
		for point in _corners(solid.grow(radius + 2.0)):
			if fits(point, radius):
				graph.add_point(graph.get_available_point_id(), point)
	for i in graph.get_point_ids():
		for j in range(i):
			if segment_clear(graph.get_point_position(i), graph.get_point_position(j), radius):
				graph.connect_points(i, j)
	return graph


static func _corners(rect: Rect2) -> PackedVector2Array:
	return PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)])
