@tool
extends RefCounted

const PlanData = preload("res://world_blockout/plan_data.gd")
const TerrainSource = preload("res://world_blockout/authoring/terrain_source.gd")
const CHUNK := 2048
const ROAD_WIDTH := 132.0
const SECRET_WIDTH := 108.0
const WALL_WIDTH := 64.0
const WATER_WIDTHS := {"main": 220.0, "east": 128.0, "south": 128.0, "central": 114.0}
const REGION_COLORS := {
	"north": Color("#839995"), "west": Color("#58704f"), "central": Color("#798557"),
	"east": Color("#777866"), "south": Color("#9e8a59")
}
const WATER := Color("#375e6c")
const ROAD := Color("#ad956c")
const DECK := Color("#d1ac77")
const WALL := Color("#424b4c")
const SITE_COLORS := {
	"city": Color("#e4be82"), "optional_city": Color("#e4be82"), "village": Color("#e4be82"),
	"settlement": Color("#e4be82"), "tower": Color("#db9571"), "dungeon": Color("#343a3f"),
	"ruin": Color("#9a9a8c"), "fort": Color("#c0b4a2"), "camp": Color("#af7761"),
	"natural": Color("#a4c091"), "farm": Color("#cab576")
}

var source: Dictionary = JSON.parse_string(PlanData.DATA)
var water: RefCounted
var relief: RefCounted
var bounds := Rect2()
var sites: Dictionary = {}
var regions: Dictionary = {}
var routes: Dictionary = {}
var secret_routes: Dictionary = {}
var bridges: Dictionary = {}
var slopes: Array[PackedVector2Array] = []
var gate: Vector2
var gate_required: String
var gate_optional_count: int
var wall: PackedVector2Array
var features: Array[Dictionary] = []
var _index: Dictionary = {}
var _edits: RefCounted
var edit_issue := ""

func _init(override_scene: PackedScene = null, use_saved_scene := true) -> void:
	var surface: Dictionary = source.surface_world
	bounds = Rect2(0, 0, float(surface.width), float(surface.height))
	if override_scene == null and use_saved_scene and ResourceLoader.exists(TerrainSource.FILE):
		override_scene = load(TerrainSource.FILE) as PackedScene
	_edits = TerrainSource.new(source, bounds, override_scene)
	edit_issue = _edits.issue
	if not edit_issue.is_empty():
		_edits = TerrainSource.new(source, bounds, null)
	_build()
	if _edits.has_changes():
		if edit_issue.is_empty():
			edit_issue = _verify_edit_clearance()
		if not edit_issue.is_empty():
			_edits = TerrainSource.new(source, bounds, null)
			_build()

func _build() -> void:
	features.clear()
	_index.clear()
	bridges.clear()
	slopes.clear()
	sites.clear()
	routes.clear()
	wall = points(source.surface_world.wall)
	var coast := points(source.surface_world.coast)
	for region in source.regions.regions:
		regions[region.id] = points(region.polygon)
		_add(regions[region.id], REGION_COLORS[region.id])
	for forest in source.terrain.forest_polygons:
		_add(points(forest), Color("#415e49"))
	_add(points(source.terrain.desert_polygon), Color("#b29a65"))
	for route in source.roads.routes:
		routes[route.id] = _edits.roads[route.id].points if _edits.roads.has(route.id) else points(route.points)
	for route in source.crossings.secret_routes:
		secret_routes[route.id] = points(route.points)
	var gate_record: Dictionary = source.roads.gate
	gate_required = gate_record.required_tower
	gate_optional_count = int(gate_record.optional_count)
	gate = point(gate_record.position)
	# The masterplan gate symbol is south of its wall. Keep it as the
	# approach and insert a portal on the actual wall at the same east coordinate.
	gate.y = wall_y(gate.x)
	var approach: PackedVector2Array = routes.gate
	approach.append(gate)
	routes.gate = approach
	var north: PackedVector2Array = routes.north
	north.set(0, gate)
	routes.north = north
	_build_mountains()
	for id in routes:
		_ribbon(routes[id], _road_width(id), ROAD)
	for route in secret_routes.values():
		_ribbon(route, SECRET_WIDTH, Color("#9d987d"))
	_build_water()
	_build_wall()
	_build_sites()
	coast.append(Vector2(0, bounds.end.y))
	coast.append(Vector2.ZERO)
	_add(coast, WATER, true)
	var outer := bounds.grow(2.0)
	_add(rect_poly(Rect2(outer.position - Vector2(32, 32), Vector2(outer.size.x + 64, 34))), Color.TRANSPARENT, true)
	_add(rect_poly(Rect2(Vector2(outer.position.x - 32, bounds.end.y - 1), Vector2(outer.size.x + 64, 34))), Color.TRANSPARENT, true)
	_add(rect_poly(Rect2(Vector2(bounds.end.x - 1, 0), Vector2(34, bounds.size.y))), Color.TRANSPARENT, true)

func _road_width(id: String) -> float:
	return _edits.roads[id].width if _edits.roads.has(id) else ROAD_WIDTH

func _verify_edit_clearance() -> String:
	# Validate shared world geometry before it is clipped into terrain tiles.
	for id in routes:
		if not _clear_path(routes[id]):
			return "blocked road " + id
	for id in secret_routes:
		if not _clear_path(secret_routes[id]):
			return "blocked pass " + id
	for i in slopes.size():
		if not _clear_path(slopes[i]):
			return "blocked slope %02d" % (i + 1)
	for id in sites:
		if not is_clear(sites[id].access_position, [gate_required, "tower_02", "tower_03"]):
			return "blocked landmark " + id
	return ""

func _clear_path(path: PackedVector2Array) -> bool:
	var gate_towers := [gate_required, "tower_02", "tower_03"]
	for i in range(1, path.size()):
		var count := maxi(1, ceili(path[i - 1].distance_to(path[i]) / 22.0))
		for sample in count + 1:
			var at := path[i - 1].lerp(path[i], float(sample) / count)
			for offset in [Vector2.ZERO, Vector2.UP * 8, Vector2.DOWN * 8, Vector2.LEFT * 8, Vector2.RIGHT * 8]:
				if not is_clear(at + offset, gate_towers):
					return false
	return true

static func point(pair: Array) -> Vector2:
	return Vector2(float(pair[0]), float(pair[1]))

static func points(items: Array) -> PackedVector2Array:
	var result := PackedVector2Array()
	for pair in items:
		result.append(point(pair))
	return result

static func rect_poly(rect: Rect2) -> PackedVector2Array:
	return PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y),
		rect.end, Vector2(rect.position.x, rect.end.y)])

static func capsule_segment(a: Vector2, b: Vector2, width: float) -> PackedVector2Array:
	var normal := (b - a).normalized().orthogonal() * width * 0.5
	return PackedVector2Array([a + normal, b + normal, b - normal, a - normal])

static func ellipse(center: Vector2, radius: Vector2, count := 24) -> PackedVector2Array:
	var result := PackedVector2Array()
	for i in count:
		result.append(center + Vector2.from_angle(TAU * i / count) * radius)
	return result

static func tile_at(at: Vector2) -> Vector2i:
	return Vector2i((at / CHUNK).floor())

func tile_bounds(tile: Vector2i) -> Rect2:
	return Rect2(Vector2(tile * CHUNK), Vector2.ONE * CHUNK).intersection(bounds)

func wall_y(x: float) -> float:
	for i in range(1, wall.size()):
		if x <= wall[i].x:
			return lerpf(wall[i - 1].y, wall[i].y, inverse_lerp(wall[i - 1].x, wall[i].x, x))
	return wall[-1].y

func region_at(at: Vector2) -> String:
	for id in regions:
		if Geometry2D.is_point_in_polygon(at, regions[id]):
			return id
	return ""

func site_position(id: String) -> Vector2:
	return sites[id].position

func opens_gate(towers: Array) -> bool:
	if gate_required not in towers:
		return false
	var optional := 0
	for id in sites:
		if sites[id].get("gate_role", "") == "optional" and id in towers:
			optional += 1
	return optional >= gate_optional_count

func is_clear(at: Vector2, towers: Array) -> bool:
	if water != null and water.hit(at,7.) >= 0:
		return false
	if relief != null and not relief.clear_placement(at,7.0):
		return false
	if not bounds.has_point(at):
		return false
	for index in indices(tile_at(at)):
		var feature: Dictionary = features[index]
		if feature.solid and (not feature.gate or not opens_gate(towers)):
			if feature.bounds.has_point(at) and Geometry2D.is_point_in_polygon(at, feature.poly):
				return false
	return true

func indices(tile: Vector2i) -> Array:
	return _index.get(tile, [])

func _add(poly: PackedVector2Array, color: Color, solid := false, gate_bar := false) -> void:
	var rect := Rect2(poly[0], Vector2.ZERO)
	for at in poly:
		rect = rect.expand(at)
	var first := tile_at(rect.position.max(bounds.position))
	var last := tile_at(rect.end.min(bounds.end - Vector2.ONE))
	if last.x < first.x or last.y < first.y:
		return
	var index := features.size()
	features.append({"poly": poly, "bounds": rect, "color": color, "solid": solid, "gate": gate_bar})
	for row in range(first.y, last.y + 1):
		for col in range(first.x, last.x + 1):
			var key := Vector2i(col, row)
			if not _index.has(key):
				_index[key] = []
			_index[key].append(index)

func _ribbon(path: PackedVector2Array, width: float, color: Color) -> void:
	for i in range(1, path.size()):
		_add(capsule_segment(path[i - 1], path[i], width), color)
	for at in path:
		_add(ellipse(at, Vector2.ONE * width * 0.5, 12), color)

func _cut(poly: PackedVector2Array, openings: Array[PackedVector2Array]) -> Array[PackedVector2Array]:
	var pieces: Array[PackedVector2Array] = [poly]
	for opening in openings:
		var result: Array[PackedVector2Array] = []
		for piece in pieces:
			result.append_array(Geometry2D.clip_polygons(piece, opening))
		pieces = result
	return pieces

func _build_water() -> void:
	var cuts := {}
	var rivers := {}
	for river in source.waterways.rivers:
		rivers[river.id] = _edits.rivers[river.id].points if _edits.rivers.has(river.id) else points(river.points)
	var deck_widths := {}
	for crossing in source.crossings.crossings:
		var at := point(crossing.position)
		var route: PackedVector2Array = routes[crossing.road]
		var half_length := 650.0
		if _edits.roads.has(crossing.road) or _edits.rivers.has(crossing.river):
			var river_path: PackedVector2Array = rivers[crossing.river]
			var hits := TerrainSource.intersections(route, river_path)
			if hits.size() != 1:
				edit_issue = "bridge %s/%s needs one crossing" % [crossing.road, crossing.river]
				continue
			at = hits[0]
			var sine := absf(_nearest_heading(at, route).cross(_nearest_heading(at, river_path)))
			half_length = maxf(650.0, _river_width(crossing.river) / (2.0 * maxf(sine, 0.01)) + 120.0)
			if half_length > 1400.0:
				edit_issue = "bridge %s/%s approaches parallel to water" % [crossing.road, crossing.river]
				continue
		var heading := _nearest_heading(at, route)
		var deck := PackedVector2Array([at - heading * half_length, at + heading * half_length])
		var id := "%s/%s" % [crossing.road, crossing.river]
		var width := _road_width(crossing.road)
		bridges[id] = deck
		deck_widths[id] = width
		if not cuts.has(crossing.river):
			var empty: Array[PackedVector2Array] = []
			cuts[crossing.river] = empty
		cuts[crossing.river].append(capsule_segment(deck[0], deck[1], width))
	for river in source.waterways.rivers:
		var path: PackedVector2Array = rivers[river.id]
		var width := _river_width(river.id)
		var openings: Array[PackedVector2Array] = cuts.get(river.id, [] as Array[PackedVector2Array])
		for i in range(1, path.size()):
			_water_piece(capsule_segment(path[i - 1], path[i], width), openings)
		for at in path:
			_water_piece(ellipse(at, Vector2.ONE * width * 0.5, 16), openings)
	for i in source.waterways.lakes.size():
		var lake: Dictionary = source.waterways.lakes[i]
		var poly: PackedVector2Array = _edits.lakes.get(i, ellipse(point(lake.center), point(lake.radius), 48))
		_add(poly, WATER, true)
	for id in bridges:
		var deck: PackedVector2Array = bridges[id]
		var width: float = deck_widths[id]
		_add(capsule_segment(deck[0], deck[1], width), DECK)
		var heading: Vector2 = deck[0].direction_to(deck[1])
		var normal := heading.orthogonal()
		for length in range(24, roundi(deck[0].distance_to(deck[1])), 24):
			var at: Vector2 = deck[0] + heading * length
			_add(capsule_segment(at - normal * (width * 0.5 - 4.0), at + normal * (width * 0.5 - 4.0), 2.5), Color("#aa845a"))
		for offset in [-1, 1]:
			var side: Vector2 = (deck[1] - deck[0]).normalized().orthogonal() * (width * 0.48 * offset)
			_add(capsule_segment(deck[0] + side, deck[1] + side, 6), Color("#74654e"))

func _river_width(id: String) -> float:
	return _edits.rivers[id].width if _edits.rivers.has(id) else WATER_WIDTHS[id]

func _water_piece(poly: PackedVector2Array, openings: Array[PackedVector2Array]) -> void:
	for piece in _cut(poly, openings):
		_add(piece, WATER, true)

func _nearest_heading(at: Vector2, path: PackedVector2Array) -> Vector2:
	var distance := INF
	var heading := Vector2.ZERO
	for i in range(1, path.size()):
		var candidate := at.distance_squared_to(Geometry2D.get_closest_point_to_segment(at, path[i - 1], path[i]))
		if candidate < distance:
			distance = candidate
			heading = (path[i] - path[i - 1]).normalized()
	return heading

func _build_wall() -> void:
	var gate_cut := capsule_segment(gate + Vector2.UP * 250.0, gate + Vector2.DOWN * 250.0, 176.0)
	var openings: Array[PackedVector2Array] = [gate_cut]
	for path in secret_routes.values():
		for i in range(1, path.size()):
			openings.append(capsule_segment(path[i - 1], path[i], SECRET_WIDTH))
		for at in path:
			openings.append(ellipse(at, Vector2.ONE * SECRET_WIDTH * 0.5, 16))
	for i in range(1, wall.size()):
		var slab := capsule_segment(wall[i - 1], wall[i], WALL_WIDTH)
		for piece in _cut(slab, openings):
			_add(piece, WALL, true)
		for bar in Geometry2D.intersect_polygons(slab, gate_cut):
			_add(bar, Color("#ad6750"), true, true)
	for i in range(1, wall.size() - 1):
		_add(ellipse(wall[i], Vector2.ONE * WALL_WIDTH * 0.5, 12), WALL, true)

func _build_mountains() -> void:
	for index in source.terrain.mountain_centers.size():
		var center := point(source.terrain.mountain_centers[index])
		var clearance := 640.0
		for id in routes:
			var route: PackedVector2Array = routes[id]
			for i in range(1, route.size()):
				var nearest := Geometry2D.get_closest_point_to_segment(center, route[i - 1], route[i])
				clearance = minf(clearance, center.distance_to(nearest) - _road_width(id) * 0.5 - 42.0)
		var size_factor := clampf(clearance / 640.0, 0.32, 1.0)
		var setting: Dictionary = _edits.ramps.get(index, {})
		var angle: float = setting.get("angle", 0.0)
		var width: float = setting.get("width", 160.0)
		var rim := ellipse(center, Vector2(640, 500) * size_factor, 20)
		if absf(angle) > 0.001:
			rim = Transform2D(angle, center) * (Transform2D(0.0, -center) * rim)
		_add(rim, Color("#65676b"))
		_add(ellipse(center + Vector2(0, -70) * size_factor, Vector2(440, 315) * size_factor, 20), Color("#777d81"))
		var slope := PackedVector2Array([center + Vector2(0, 790 if not setting.is_empty() else 655).rotated(angle) * size_factor,
			center + Vector2(0, 180 if not setting.is_empty() else 230).rotated(angle) * size_factor])
		var openings: Array[PackedVector2Array] = [capsule_segment(slope[0], slope[1], width)]
		for i in rim.size():
			# The two south-facing edges are the only route between levels.
			if not setting.is_empty():
				for part in _cut(capsule_segment(rim[i], rim[(i + 1) % rim.size()], 38), openings):
					_add(part, Color("#4b4e54"), true)
				for part in _cut(ellipse(rim[i], Vector2.ONE * 19.0, 12), openings):
					_add(part, Color("#4b4e54"), true)
			elif i not in [4, 5]:
				_add(capsule_segment(rim[i], rim[(i + 1) % rim.size()], 38), Color("#4b4e54"), true)
				if i != 6:
					_add(ellipse(rim[i], Vector2.ONE * 19.0, 12), Color("#4b4e54"), true)
		slopes.append(slope)
		_ribbon(slope, width, Color("#a3967d"))
		for y in [300, 365, 430, 495, 560]:
			var half := width * 0.5 - 12.0
			_add(capsule_segment(center + Vector2(-half, y * size_factor).rotated(angle),
				center + Vector2(half, y * size_factor).rotated(angle), 6), Color("#b8a98a"))

func _build_sites() -> void:
	for site in source.settlements.sites + source.landmarks.sites:
		var at := Vector2(float(site.x), float(site.y))
		var record: Dictionary = site.duplicate()
		record.position = at
		record.access_position = point(site.blockout_access) if site.has("blockout_access") else at
		sites[site.id] = record
		at = record.access_position
		var radius: float = source.footprints.radius_by_type[site.type]
		var color: Color = SITE_COLORS[site.type]
		if site.type in ["city", "optional_city", "village", "settlement", "fort"]:
			_add(ellipse(at, Vector2(radius * 0.52, radius * 0.40), 24), Color("#a69676"))
			for offset in [Vector2(-0.27, -0.23), Vector2(0.25, -0.18), Vector2(0.23, 0.23), Vector2(-0.25, 0.23)]:
				var size := Vector2(0.19, 0.13) * radius
				var roof: Vector2 = at + offset * radius
				_add(rect_poly(Rect2(roof - size * 0.5 + Vector2(0, 10), size)), Color("#54514b"))
				_add(rect_poly(Rect2(roof - size * 0.5, size)), color)
		elif site.type == "tower":
			_add(rect_poly(Rect2(at - Vector2(70, 75), Vector2(140, 150))), Color("#494b48"))
			_add(rect_poly(Rect2(at - Vector2(49, 70), Vector2(98, 108))), color)
		else:
			_add(ellipse(at, Vector2(radius * 0.42, radius * 0.34), 12), color)
