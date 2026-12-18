@tool
extends RefCounted

const FILE := "res://world_blockout/authoring/terrain_edits.tscn"

var roads := {}
var rivers := {}
var lakes := {}
var ramps := {}
var issue := ""

func _init(source: Dictionary, bounds: Rect2, packed: PackedScene) -> void:
	if packed == null:
		return
	var scene := packed.instantiate()
	var node := scene as Node2D
	if node == null:
		scene.free()
		issue = "terrain override root"
		return
	var water_widths := {"main": 220.0, "east": 128.0, "south": 128.0, "central": 114.0}
	roads = _read_lines(node.get_node_or_null("Roads"), source.roads.routes, {}, bounds)
	rivers = _read_lines(node.get_node_or_null("Rivers"), source.waterways.rivers, water_widths, bounds)
	var lake_root := node.get_node_or_null("Lakes") as Node2D
	for i in source.waterways.lakes.size():
		var id := "lake_%02d" % (i + 1)
		var lake := lake_root.get_node_or_null(id) as Polygon2D if lake_root else null
		if not lake:
			continue
		var poly: PackedVector2Array = lake_root.transform * (lake.transform * lake.polygon)
		if not _valid_points(poly, bounds, true) or not _simple_polygon(poly):
			issue = id
			break
		var base: Dictionary = source.waterways.lakes[i]
		var expected := PackedVector2Array()
		for angle in 48:
			expected.append(_point(base.center) + Vector2.from_angle(TAU * angle / 48.0) * _point(base.radius))
		if not _same_points(poly, expected):
			lakes[i] = poly
	var ramp_root := node.get_node_or_null("Slopes") as Node2D
	for i in source.terrain.mountain_centers.size():
		var id := "slope_%02d" % (i + 1)
		var ramp := ramp_root.get_node_or_null(id) as Marker2D if ramp_root else null
		if not ramp:
			continue
		var line := ramp.get_node_or_null("Ramp") as Line2D
		if ramp_root.transform != Transform2D.IDENTITY or not ramp.position.is_equal_approx(_point(source.terrain.mountain_centers[i])) 				or not ramp.scale.is_equal_approx(Vector2.ONE) or not line or not is_finite(ramp.rotation) 				or not is_finite(line.width) or line.width < 80 or line.width > 260:
			issue = id
			break
		if not is_zero_approx(ramp.rotation) or not is_equal_approx(line.width, 160.0):
			ramps[i] = {"angle": ramp.rotation, "width": line.width}
	node.free()

func has_changes() -> bool:
	return not roads.is_empty() or not rivers.is_empty() or not lakes.is_empty() or not ramps.is_empty()

func _read_lines(group: Node2D, records: Array, widths: Dictionary, bounds: Rect2) -> Dictionary:
	var result := {}
	if not group:
		return result
	var seen := {}
	for record in records:
		for pair in record.points:
			var at := _point(pair)
			seen[at] = int(seen.get(at, 0)) + 1
	for record in records:
		var id: String = record.id
		var line := group.get_node_or_null(id) as Line2D
		if not line:
			continue
		var path := group.transform * (line.transform * line.points)
		var default_width: float = widths.get(id, 132.0)
		var original := PackedVector2Array()
		for pair in record.points:
			original.append(_point(pair))
		if not _valid_points(path, bounds, false) or not is_finite(line.width) or line.width < 60 or line.width > 420:
			issue = "%s/%s" % [group.name, id]
			return {}
		if not _same_points(path, original):
			if path[0].distance_to(original[0]) > 0.015 or path[-1].distance_to(original[-1]) > 0.015:
				issue = "%s/%s endpoint" % [group.name, id]
				return {}
			for at in original:
				if seen[at] > 1 and not path.has(at):
					issue = "%s/%s junction" % [group.name, id]
					return {}
		if not _same_points(path, original) or not is_equal_approx(line.width, default_width):
			result[id] = {"points": path, "width": line.width}
	return result

static func intersections(first: PackedVector2Array, second: PackedVector2Array) -> Array[Vector2]:
	var result: Array[Vector2] = []
	for a in range(1, first.size()):
		for b in range(1, second.size()):
			var hit: Variant = Geometry2D.segment_intersects_segment(first[a - 1], first[a], second[b - 1], second[b])
			if hit != null and not result.any(func(point: Vector2) -> bool: return point.distance_to(hit) < 0.05):
				result.append(hit)
	return result

static func _valid_points(points: PackedVector2Array, bounds: Rect2, polygon: bool) -> bool:
	if points.size() < (3 if polygon else 2) or points.size() > 256:
		return false
	for i in points.size():
		if not points[i].is_finite() or not bounds.grow(0.1).has_point(points[i]):
			return false
		if (polygon or i > 0) and points[i].distance_squared_to(points[i - 1]) < 1.0:
			return false
	return true

static func _simple_polygon(points: PackedVector2Array) -> bool:
	if Geometry2D.triangulate_polygon(points).is_empty():
		return false
	for i in points.size():
		for j in range(i + 2, points.size()):
			if i != 0 or j != points.size() - 1:
				if Geometry2D.segment_intersects_segment(points[i], points[i + 1], points[j], points[(j + 1) % points.size()]) != null:
					return false
	return true

static func _same_points(a: PackedVector2Array, b: PackedVector2Array) -> bool:
	if a.size() != b.size():
		return false
	for i in a.size():
		if a[i].distance_squared_to(b[i]) > 0.000225:
			return false
	return true

static func _point(pair: Array) -> Vector2:
	return Vector2(float(pair[0]), float(pair[1]))
