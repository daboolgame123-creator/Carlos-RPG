@tool
extends Node2D
## Shared presentation for a painted piece of the surface. Paths retain global
## coordinates so clipping a stroke at the edge of a tile never adds an end cap.

const Plan = preload("../surface_plan.gd")
const GROUND_SHADER = preload("ground.gdshader")
const TERRAIN := "res://assets/p9_nature/terrain/"
const TEXTURES := {
	"meadow": preload(TERRAIN + "natural_meadow.png"),
	"grass": preload(TERRAIN + "dense_sward.png"),
	"soil": preload(TERRAIN + "used_dirt_road.png"),
	"lane": preload(TERRAIN + "weathered_lane.png"),
	"bank": preload(TERRAIN + "wet_bank.png"),
	"shallows": preload(TERRAIN + "shallow_water.png"),
	"deep": preload(TERRAIN + "deep_water.png")
}
const KINDS := ["grass", "soil", "gravel", "rock", "bank", "erase"]
const BASE := -1
const ROAD := 6
const RIVER := 7
const LAKE := 8
const DECK := 9
const MAX_POINTS := 32
const PLANK := Color("#aa845a")
const RAIL := Color("#74654e")

var _bounds: Rect2
var _clip: PackedVector2Array

var edges := Vector4.ZERO
var corners := Vector4.ZERO

static func neighbors(tiles: Dictionary, tile: Vector2i) -> int:
	var mask := 0
	for d in [Vector2i.LEFT, Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN,
			Vector2i(-1,-1), Vector2i(1,-1), Vector2i(1,1), Vector2i(-1,1)]:
		mask = (mask << 1) | int(tiles.has(tile+d))
	return mask

func configure(plan: RefCounted, bounds: Rect2, strokes: Array, mask: int) -> void:
	# Fade only toward unpainted planning tiles. Include diagonal neighbors
	# to keep the exact same mask at the corners of L-shaped edits.
	edges = Vector4(mask & 128,mask & 64,mask & 32,mask & 16) * 256.0
	corners = Vector4(mask & 8,mask & 4,mask & 2,mask & 1) * 256.0
	for child in get_children():
		remove_child(child)
		child.queue_free()
	z_index = -2
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_bounds = bounds.intersection(plan.bounds)
	if not _bounds.has_area():
		return
	_clip = Plan.rect_poly(_bounds)
	_layer(_clip, BASE)
	for stroke in strokes:
		var kind := KINDS.find(stroke.kind)
		if kind >= 0:
			_path(Plan.points(stroke.points), kind, stroke.radius, stroke.strength, stroke.softness)
	# Keep the real road and water network above cosmetic paint. This also
	# preserves bridge entrances when the designer paints across a crossing.
	for id in plan.routes:
		_path(plan.routes[id], ROAD, plan._road_width(id) * 0.5, 1.0, 0.33)
	for record in plan.source.waterways.rivers:
		var river: PackedVector2Array = Plan.points(record.points)
		if plan._edits.rivers.has(record.id):
			river = plan._edits.rivers[record.id].points
		_path(river, RIVER, plan._river_width(record.id) * 0.5)
	# Lakes and the coast are uncut polygons. Rivers above use the original
	# center line to give continuous banks even underneath a bridge.
	for i in plan.source.waterways.lakes.size():
		var lake: Dictionary = plan.source.waterways.lakes[i]
		var shape: PackedVector2Array = plan._edits.lakes.get(i,
			Plan.ellipse(Plan.point(lake.center), Plan.point(lake.radius), 48))
		_fill_water(shape)
	var coast := Plan.points(plan.source.surface_world.coast)
	coast.append(Vector2(0, plan.bounds.end.y))
	coast.append(Vector2.ZERO)
	_fill_water(coast)
	_overlays(plan)

func _fill_water(shape: PackedVector2Array) -> void:
	for part in Geometry2D.intersect_polygons(shape, _clip):
		_layer(part, LAKE)

func _overlays(plan: RefCounted) -> void:
	for feature in plan.features:
		var tint: Color = feature.color
		if not _bounds.intersects(feature.bounds) or tint.a <= 0.0:
			continue
		if tint in Plan.REGION_COLORS.values() or tint in [Plan.ROAD, Plan.WATER,
				Color("#415e49"), Color("#b29a65"), PLANK, RAIL]:
			continue
		var visible_shape: PackedVector2Array = feature.poly
		if tint == Plan.DECK:
			# The physical opening includes both long approaches. Cover only
			# the river span with planks, leaving the route visible on land.
			var start := (visible_shape[0] + visible_shape[3]) * 0.5
			var end := (visible_shape[1] + visible_shape[2]) * 0.5
			var middle := (start + end) * 0.5
			var direction := start.direction_to(end)
			var reach := start.distance_to(end) * 0.5
			for river in plan.source.waterways.rivers:
				var path := Plan.points(river.points)
				if plan._edits.rivers.has(river.id):
					path = plan._edits.rivers[river.id].points
				var heading: Vector2 = plan._nearest_heading(middle, path)
				for i in range(1, path.size()):
					if Geometry2D.get_closest_point_to_segment(middle,path[i-1],path[i]).distance_to(middle) < 2.0:
						var sine := maxf(absf(heading.cross(direction)),0.01)
						reach = minf(reach, (plan._river_width(river.id)*0.5 + 54.0)/sine)
			visible_shape = Plan.capsule_segment(middle - direction*reach, middle + direction*reach,
				feature.poly[0].distance_to(feature.poly[3]))
		for part in Geometry2D.intersect_polygons(visible_shape, _clip):
			if tint == Plan.DECK:
				var deck: PackedVector2Array = feature.poly
				var origin := (deck[0] + deck[3]) * 0.5
				var direction := deck[0].direction_to(deck[1])
				var width := deck[0].distance_to(deck[3])
				_layer(part, DECK, PackedVector2Array([origin, direction]), width * 0.5)
			elif not Geometry2D.triangulate_polygon(part).is_empty():
				var landmark := Polygon2D.new()
				landmark.polygon = part
				landmark.color = tint
				add_child(landmark)

func _path(points: PackedVector2Array, kind: int, radius: float,
		strength := 1.0, softness := 0.0) -> void:
	if points.is_empty() or radius <= 0.0 or strength <= 0.0:
		return
	# Bound the GPU distance search independently of the length of the gesture.
	var first := 0
	while first < points.size():
		var end := mini(first + MAX_POINTS, points.size())
		var segment := points.slice(first, end)
		var rect := Rect2(segment[0], Vector2.ZERO)
		for point in segment:
			rect = rect.expand(point)
		var padding := 26.0 if kind == RIVER else 6.0
		rect = rect.grow(radius + padding).intersection(_bounds)
		if rect.has_area():
			_path_layer(rect, kind, segment, radius, padding, strength, softness)
		if end == points.size():
			break
		first = end - 1

func _path_layer(rect: Rect2, kind: int, points: PackedVector2Array, radius: float,
		padding: float, strength: float, softness: float) -> void:
	var clip := Plan.rect_poly(rect)
	if points.size() == 1:
		_layer(clip, kind, points, radius, strength, softness)
		return
	# The shader still computes the exact feather and shoreline from the same
	# control points. Bound its fragments to a conservative corridor.
	var shape := Geometry2D.offset_polyline(points, radius + padding + 4.0,
		Geometry2D.JOIN_ROUND, Geometry2D.END_ROUND)
	if shape.is_empty():
		_layer(clip, kind, points, radius, strength, softness)
		return
	for outline in shape:
		if Geometry2D.is_polygon_clockwise(outline):
			continue
		for piece in Geometry2D.intersect_polygons(outline, clip):
			_layer(piece, kind, points, radius, strength, softness)

func _layer(shape: PackedVector2Array, kind: int, points := PackedVector2Array(),
		radius := 1.0, strength := 1.0, softness := 0.0) -> void:
	if Geometry2D.triangulate_polygon(shape).is_empty():
		return
	var material := ShaderMaterial.new()
	material.shader = GROUND_SHADER
	material.set_shader_parameter("bounds", Vector4(_bounds.position.x,_bounds.position.y,_bounds.end.x,_bounds.end.y))
	material.set_shader_parameter("edges", edges)
	material.set_shader_parameter("corners", corners)
	for key in TEXTURES:
		material.set_shader_parameter(key, TEXTURES[key])
	material.set_shader_parameter("kind", kind)
	material.set_shader_parameter("radius", radius)
	material.set_shader_parameter("strength", strength)
	material.set_shader_parameter("softness", softness)
	material.set_shader_parameter("count", points.size())
	if not points.is_empty():
		var controls := points.duplicate()
		controls.resize(MAX_POINTS)
		material.set_shader_parameter("controls", controls)
	var layer := Polygon2D.new()
	layer.polygon = shape
	layer.material = material
	add_child(layer)
