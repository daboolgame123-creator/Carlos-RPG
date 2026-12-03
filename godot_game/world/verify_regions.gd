extends SceneTree

const Game = preload("res://game.gd")
const Stream = preload("res://region_stream.gd")
const RegionDefinition = preload("res://regions/region_definition.gd")
const ResidentDefinition = preload("res://residents/resident_definition.gd")
const ROAD_Y := 306.0
const CLEARANCE := 7.05

var _world := Node2D.new()
var _query := PhysicsShapeQueryParameters2D.new()
var _regions: Dictionary[StringName, RegionDefinition] = {}
var _errors: Array[String] = []
var _samples := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	root.add_child(_world)
	var extent := _mount_regions()
	if not _errors.is_empty():
		_finish()
		return
	var disc := CircleShape2D.new()
	disc.radius = CLEARANCE
	_query.shape = disc
	_query.collision_mask = 1
	await physics_frame
	await physics_frame

	_clear("main road through every region", PackedVector2Array([
		Vector2(20, ROAD_Y), Vector2(extent - 20, ROAD_Y)]))
	for region in _regions.values():
		for place in region.places:
			var point: Vector2 = place["position"]
			_clear("landmark %s" % place["id"], PackedVector2Array([Vector2(point.x, ROAD_Y), point]))
	_clear("canal bridge to south bank", PackedVector2Array([
		Vector2(4397, ROAD_Y), Vector2(4397, 525)]))
	for id in Game.PEOPLE:
		_check_resident(id)
	var obstacles: Dictionary[String, Vector2] = {
		"water above bridge": Vector2(2296, 257),
		"water below bridge": Vector2(2336, 366),
		"north bridge rail": Vector2(2296, 280),
		"south bridge rail": Vector2(2296, 329),
		"spring water": Vector2(2703, 148),
		"canal east of footbridge": Vector2(4422, 495),
		"canal west of footbridge": Vector2(4372, 497),
		"footbridge west rail": Vector2(4385, 501),
		"footbridge east rail": Vector2(4409, 501),
		"oak fence": Vector2(590, 348),
		"willow wheat fence": Vector2(4050, 445),
		"west boundary": Vector2(5, ROAD_Y),
		"east boundary": Vector2(extent - 5, ROAD_Y),
		"north edge at first join": Vector2(1537, 6),
		"south edge at second join": Vector2(3071, 573),
	}
	for expected in obstacles:
		var point := obstacles[expected]
		if not _blocked(point):
			_errors.append("Expected collision at %s (%s)" % [expected, point])
	_finish()


func _mount_regions() -> float:
	var extent := 0.0
	var previous: Image
	var titles: Array[String] = []
	for path in Stream.REGION_PATHS:
		var region := load(path) as RegionDefinition
		if region == null or region.id.is_empty() or region.id in _regions:
			_errors.append("Missing or duplicate region definition %s" % path)
			continue
		if region.title.strip_edges().is_empty() or region.title in titles:
			_errors.append("Missing or duplicate region name in %s" % path)
		titles.append(region.title)
		if region.bounds.position != Vector2(extent, 0) or region.bounds.size != Vector2(1536, 576):
			_errors.append("Unexpected region bounds: %s" % region.id)
		extent = region.bounds.end.x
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
		if previous != null:
			_check_join(previous, raster, region.id)
		previous = raster
	return extent


func _check_join(west: Image, east: Image, id: StringName) -> void:
	for y in range(east.get_height()):
		if west.get_pixel(west.get_width() - 1, y) != east.get_pixel(0, y):
			_errors.append("Pixel mismatch entering %s at y=%d" % [id, y])
			return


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
