extends SceneTree

const Game = preload("res://game.gd")
const Stream = preload("res://region_stream.gd")
const RegionDefinition = preload("res://regions/region_definition.gd")
const ResidentDefinition = preload("res://residents/resident_definition.gd")
const CLEARANCE := 7.05

var _world := Node2D.new()
var _query := PhysicsShapeQueryParameters2D.new()
var _regions: Dictionary[StringName, RegionDefinition] = {}
var _maps: Dictionary[StringName, Image] = {}
var _errors: Array[String] = []
var _samples := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	root.add_child(_world)
	_mount_regions()
	if not _errors.is_empty():
		_finish()
		return
	var disc := CircleShape2D.new()
	disc.radius = CLEARANCE
	_query.shape = disc
	_query.collision_mask = 1
	await physics_frame
	await physics_frame

	_check_joins()
	for region in _regions.values():
		_check_roads(region)
		_check_boundaries(region.bounds)
	for id in Game.PEOPLE:
		_check_resident(id)
	_check_portals()
	_check_obstacles()
	_finish()


func _mount_regions() -> void:
	var titles: Array[String] = []
	for path in Stream.REGION_PATHS:
		var region := load(path) as RegionDefinition
		if region == null or region.id.is_empty() or region.id in _regions:
			_errors.append("Missing or duplicate region definition %s" % path)
			continue
		if region.title.strip_edges().is_empty() or region.title in titles:
			_errors.append("Missing or duplicate region name in %s" % path)
		titles.append(region.title)
		if region.bounds.size != Vector2(1536, 576):
			_errors.append("Unexpected region size: %s" % region.id)
		for previous in _regions.values():
			if region.bounds.intersects(previous.bounds):
				_errors.append("Regions %s and %s overlap" % [region.id, previous.id])
		_regions[region.id] = region
		var scene := load(region.terrain_scene) as PackedScene
		if scene == null:
			_errors.append("Missing terrain scene for %s" % region.id)
			continue
		var chunk := scene.instantiate() as Node2D
		chunk.position = region.bounds.position
		_world.add_child(chunk)
		var sprite := chunk.get_node_or_null("Map") as Sprite2D
		var raster := sprite.texture.get_image() if sprite and sprite.texture else null
		if raster == null or raster.get_size() != Vector2i(region.bounds.size):
			_errors.append("Missing or mis-sized terrain texture for %s" % region.id)
			continue
		_maps[region.id] = raster
	for id in [&"oak", &"forest", &"willow", &"hollow", &"wind"]:
		if id not in _regions:
			_errors.append("Missing region %s" % id)


func _check_joins() -> void:
	for first in _regions.values():
		for second in _regions.values():
			var a: Rect2 = first.bounds
			var b: Rect2 = second.bounds
			var label := "%s to %s" % [first.id, second.id]
			if a.end.x == b.position.x:
				for y in range(int(maxf(a.position.y, b.position.y)), int(minf(a.end.y, b.end.y))):
					_compare_pixel(first.id, Vector2i(a.size.x - 1, y - a.position.y),
						second.id, Vector2i(0, y - b.position.y), label)
			if a.end.y == b.position.y:
				for x in range(int(maxf(a.position.x, b.position.x)), int(minf(a.end.x, b.end.x))):
					_compare_pixel(first.id, Vector2i(x - a.position.x, a.size.y - 1),
						second.id, Vector2i(x - b.position.x, 0), label)


func _compare_pixel(first: StringName, first_pixel: Vector2i, second: StringName, second_pixel: Vector2i,
		label: String) -> void:
	if _maps[first].get_pixelv(first_pixel) != _maps[second].get_pixelv(second_pixel):
		var problem := "Texture seam mismatch: %s" % label
		if problem not in _errors:
			_errors.append(problem)


func _check_roads(region: RegionDefinition) -> void:
	if region.roads.is_empty():
		_errors.append("No roads in %s" % region.id)
	for road in region.roads:
		if road.size() < 2:
			_errors.append("Short road in %s" % region.id)
			continue
		for point in road:
			if not region.bounds.grow(0.01).has_point(point):
				_errors.append("Road outside %s at %s" % [region.id, point])
		_clear("road in %s" % region.id, road)
	for place in region.places:
		var point: Vector2 = place["position"]
		if not region.bounds.has_point(point) or _blocked(point):
			_errors.append("Invalid landmark %s at %s" % [place["id"], point])
			continue
		# An off-road secret needs a verified physical approach, not a
		# visible atlas road leading straight to the reward. Ordinary
		# landmarks retain the same direct road-clearance requirement.
		var entry:=point
		if place.has("approach"):
			var path: PackedVector2Array=place.approach
			if path.size()<2 or path[-1]!=point:
				_errors.append("Invalid landmark approach endpoint %s" % place.id)
				continue
			for p in path:
				if not region.bounds.has_point(p):
					_errors.append("Landmark approach leaves region %s" % place.id)
			_clear("off-road landmark approach %s" % place.id,path)
			entry=path[0]
		var distance := INF
		for road in region.roads:
			for index in range(road.size() - 1):
				var closest := Geometry2D.get_closest_point_to_segment(entry, road[index], road[index + 1])
				distance = minf(distance, entry.distance_to(closest))
		if distance > CLEARANCE:
			_errors.append("Landmark %s has no road approach" % place["id"])


func _check_boundaries(bounds: Rect2) -> void:
	for x in range(int(bounds.position.x) + 12, int(bounds.end.x) - 12, 8):
		for y in [bounds.position.y, bounds.end.y]:
			var north: bool = y == 0 and absi(x - 2436) <= 18
			var south: bool = y == 576 and absi(x - 2036) <= 18
			var wind_south: bool = y == 0 and absi(x - 700) <= 18
			if not north and not south and not wind_south:
				_expect_blocked("horizontal boundary", Vector2(x, y))
	for y in range(int(bounds.position.y) + 12, int(bounds.end.y) - 12, 8):
		for x in [bounds.position.x, bounds.end.x]:
			if not (x == 1536 and (absi(y - 306) <= 34 or absi(y + 270) <= 34)):
				_expect_blocked("vertical boundary", Vector2(x, y))


func _check_portals() -> void:
	_clear("oak to forest road", PackedVector2Array([Vector2(1440, 306), Vector2(1632, 306)]))
	_clear("oak to wind road", PackedVector2Array([Vector2(700, 40), Vector2(700, -75)]))
	_clear("wind to willow road", PackedVector2Array([Vector2(1460, -270), Vector2(1632, -270)]))
	_expect_blocked("wind south wall west of portal",Vector2(655,0))
	_expect_blocked("wind south wall east of portal",Vector2(745,0))
	_expect_blocked("wind east wall north of portal",Vector2(1536,-330))
	_expect_blocked("wind east wall south of portal",Vector2(1536,-210))
	_clear("forest to willow road", PackedVector2Array([Vector2(2436, 58), Vector2(2436, -100)]))
	_clear("forest to hollow road", PackedVector2Array([Vector2(2036, 510), Vector2(2036, 665)]))
	_clear("willow footbridge to south bank", PackedVector2Array([Vector2(2861, -270), Vector2(2861, -51)]))
	_clear("old surface recess north of the closed gate", PackedVector2Array([
		Vector2(2656, 845), Vector2(2656, 796), Vector2(2696, 711),
		Vector2(2766, 737), Vector2(2835, 752), Vector2(2884, 748),
	]))
	_expect_blocked("cave gate",Vector2(2656,864))


func _check_obstacles() -> void:
	var obstacles: Dictionary[String, Vector2] = {
		"water above bridge": Vector2(2296, 257),
		"water below bridge": Vector2(2336, 366),
		"north bridge rail": Vector2(2296, 280),
		"south bridge rail": Vector2(2296, 329),
		"spring water": Vector2(2703, 148),
		"canal east of footbridge": Vector2(2886, -81),
		"canal west of footbridge": Vector2(2836, -79),
		"footbridge west rail": Vector2(2849, -75),
		"footbridge east rail": Vector2(2873, -75),
		"oak fence": Vector2(590, 348),
		"willow wheat fence": Vector2(2514, -131),
		"hollow pool": Vector2(2378, 1005),
		"cave north wall": Vector2(2696, 649),
		"cave west wall": Vector2(2511, 766),
		"cave east wall": Vector2(2976, 741),
	}
	for label in obstacles:
		_expect_blocked(label, obstacles[label])


func _check_resident(id: String) -> void:
	var resident := load("res://residents/%s.tres" % id) as ResidentDefinition
	if resident == null or resident.route.size() < 2 or resident.region not in _regions:
		_errors.append("Missing route for %s" % id)
		return
	for point in resident.route:
		if not _regions[resident.region].bounds.has_point(point):
			_errors.append("Route for %s leaves its region at %s" % [id, point])
			return
	_clear("resident %s" % id, resident.route)


func _clear(label: String, path: PackedVector2Array) -> void:
	for index in range(path.size() - 1):
		var start := path[index]
		var end := path[index + 1]
		var steps := maxi(1, ceili(start.distance_to(end) / 2.0))
		for step in range(steps + 1):
			var point := start.lerp(end, float(step) / steps)
			if _blocked(point):
				_errors.append("Blocked %s at %s" % [label, point])
				return


func _expect_blocked(label: String, point: Vector2) -> void:
	if not _blocked(point):
		_errors.append("Expected collision at %s (%s)" % [label, point])


func _blocked(point: Vector2) -> bool:
	_samples += 1
	_query.transform = Transform2D(0.0, point)
	return not _world.get_world_2d().direct_space_state.intersect_shape(_query, 1).is_empty()


func _finish() -> void:
	for issue in _errors:
		push_error(issue)
	print("Region geometry: %d regions, %d resident routes, %d physics samples, %d failures." %
		[_regions.size(), Game.PEOPLE.size(), _samples, _errors.size()])
	quit(0 if _errors.is_empty() else 1)
