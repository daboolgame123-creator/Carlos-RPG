extends SceneTree

const Game = preload("res://game.gd")
const Stream = preload("res://region_stream.gd")
const RegionDefinition = preload("res://regions/region_definition.gd")
const ResidentDefinition = preload("res://residents/resident_definition.gd")
const Nature = preload("res://presentation/art02_nature.gd")
const CLEARANCE := 7.05
const EXPECTED_BOUNDS := {
	&"oak": Rect2(0, 0, 1536, 576),
	&"forest": Rect2(1536, 0, 1536, 576),
	&"willow": Rect2(1536, -576, 1536, 576),
	&"hollow": Rect2(1536, 576, 1536, 576),
	&"wind": Rect2(0, -576, 1536, 576),
	&"central_west": Rect2(-960, 0, 960, 576),
}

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
		if not EXPECTED_BOUNDS.has(region.id) or region.bounds != EXPECTED_BOUNDS[region.id]:
			_errors.append("Unexpected region bounds: %s %s" % [region.id, region.bounds])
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
	for id in EXPECTED_BOUNDS:
		if id not in _regions:
			_errors.append("Missing region %s" % id)


func _check_joins() -> void:
	for first in _regions.values():
		for second in _regions.values():
			var a: Rect2 = first.bounds
			var b: Rect2 = second.bounds
			var label := "%s to %s" % [first.id, second.id]
			if a.end.x == b.position.x:
				if first.id == &"central_west" and second.id == &"oak":
					_check_west_overlay(_maps[first.id])
					continue
				for y in range(int(maxf(a.position.y, b.position.y)), int(minf(a.end.y, b.end.y))):
					_compare_pixel(first.id, Vector2i(a.size.x - 1, y - a.position.y),
						second.id, Vector2i(0, y - b.position.y), label)
			if a.end.y == b.position.y:
				for x in range(int(maxf(a.position.x, b.position.x)), int(minf(a.end.x, b.end.x))):
					_compare_pixel(first.id, Vector2i(x - a.position.x, a.size.y - 1),
						second.id, Vector2i(x - b.position.x, 0), label)

func _check_west_overlay(west: Image) -> void:
	# Nature.configure draws the west strip over Oak's first columns.
	# Sample both joints in the same textures the player actually sees.
	var strip: Image = Nature.OAK_WEST_JOIN.get_image()
	var oak: Image = Nature.GROUND[&"oak"].get_image()
	var width := strip.get_width()
	if strip.get_height() != west.get_height() or oak.get_height() != west.get_height() \
			or width <= 0 or width >= oak.get_width():
		_errors.append("Invalid texture dimensions at Central West to Oak overlay")
		return
	for y in west.get_height():
		if west.get_pixel(west.get_width() - 1, y) != strip.get_pixel(0, y):
			_errors.append("Texture seam mismatch: Central West to Oak overlay at row %d" % y)
			return
		if strip.get_pixel(width - 1, y) != oak.get_pixel(width, y):
			_errors.append("Texture seam mismatch: Oak overlay to Oak at row %d" % y)
			return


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
	if "--legacy-closed-world" in OS.get_cmdline_user_args(): _check_legacy_boundaries(bounds)
	else: _check_open_boundaries(bounds)

func _check_legacy_boundaries(bounds: Rect2) -> void:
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
	if "--legacy-closed-world" in OS.get_cmdline_user_args(): _check_legacy_portals()
	else: _check_open_portals()

func _check_legacy_portals() -> void:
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
	if not "--legacy-closed-world" in OS.get_cmdline_user_args(): _check_open_obstacles()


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


# WORLD-02C1: verified five-seam contract. Legacy controls are explicit.
func _check_open_boundaries(bounds: Rect2) -> void:
	for x in range(int(bounds.position.x) + 12, int(bounds.end.x) - 12, 8):
		_check_exterior_edge(Vector2(x, bounds.position.y), Vector2.UP)
		_check_exterior_edge(Vector2(x, bounds.end.y), Vector2.DOWN)
	for y in range(int(bounds.position.y) + 12, int(bounds.end.y) - 12, 8):
		_check_exterior_edge(Vector2(bounds.position.x, y), Vector2.LEFT)
		_check_exterior_edge(Vector2(bounds.end.x, y), Vector2.RIGHT)

func _check_exterior_edge(at: Vector2, outward: Vector2) -> void:
	for other in _regions.values():
		if other.bounds.has_point(at + outward):
			return
	_expect_blocked("exterior boundary", at)


func _check_open_portals() -> void:
	_clear("oak to forest road", PackedVector2Array([Vector2(1440, 306), Vector2(1632, 306)]))
	_clear("oak to wind road", PackedVector2Array([Vector2(700, 40), Vector2(700, -75)]))
	_clear("wind to willow road", PackedVector2Array([Vector2(1460, -270), Vector2(1632, -270)]))
	_clear("wind south off-road west",PackedVector2Array([Vector2(655,26),Vector2(655,-26)]))
	_clear("wind south off-road east",PackedVector2Array([Vector2(745,26),Vector2(745,-26)]))
	_clear("wind east off-road north",PackedVector2Array([Vector2(1510,-330),Vector2(1562,-330)]))
	_clear("wind east off-road south",PackedVector2Array([Vector2(1510,-210),Vector2(1562,-210)]))
	_clear("forest to willow road", PackedVector2Array([Vector2(2436, 58), Vector2(2436, -100)]))
	_clear("forest to hollow road", PackedVector2Array([Vector2(2036, 510), Vector2(2036, 665)]))
	_clear("willow footbridge to south bank", PackedVector2Array([Vector2(2861, -270), Vector2(2861, -51)]))
	_clear("old surface recess north of the closed gate", PackedVector2Array([
		Vector2(2656, 845), Vector2(2656, 796), Vector2(2696, 711),
		Vector2(2766, 737), Vector2(2835, 752), Vector2(2884, 748),
	]))
	_expect_blocked("cave gate",Vector2(2656,864))


func _check_open_obstacles() -> void:
	# West now joins Oak below the Wind corner. Keep the exterior cap
	# probes on both sides of the new corner and require a through route.
	for point: Vector2 in [Vector2(0,-12),Vector2(0,-4),Vector2(0,0),
			Vector2(-12,0),Vector2(-12,576),Vector2(-960,12),Vector2(-960,564)]:
		_expect_blocked("west exterior cap",point)
	for y in [32, 150, 306, 470, 540]:
		_clear("Central West to Oak at %s" % y, PackedVector2Array([Vector2(-26, y), Vector2(26, y)]))
	_check_final_joins()
	_expect_blocked("north river",Vector2(2236,12))
	_expect_blocked("south river",Vector2(2336,565))
	for x: int in [64,250,480,700,960,1100,1500]:
		_clear("wind-oak free land "+str(x),PackedVector2Array([Vector2(x,-26),Vector2(x,26)]))
	for y: int in [96,180,244,306,376,480]:
		_clear("oak-forest free land "+str(y),PackedVector2Array([Vector2(1510,y),Vector2(1562,y)]))

func _check_final_joins() -> void:
	for x: int in [1600,1786,2016,2136,2356,2436,2596,2726,3000]:
		_clear("willow-forest free land "+str(x),PackedVector2Array([Vector2(x,-26),Vector2(x,26)]))
	for x: int in [1600,1786,1936,2036,2136,2226,2506,2586,2766,3000]:
		_clear("forest-hollow free land "+str(x),PackedVector2Array([Vector2(x,550),Vector2(x,602)]))
	# Both old river mouths and the new water basins block the same disc.
	for p: Vector2 in [Vector2(2236,-45),Vector2(2236,-25),Vector2(2236,0),Vector2(2236,12),Vector2(2336,565),Vector2(2336,576),Vector2(2336,600),Vector2(2336,640)]:
		_expect_blocked("continuous natural water",p)
	for p: Vector2 in [Vector2(3072,-12),Vector2(3072,-4),Vector2(3072,0),Vector2(3072,4),Vector2(3072,12),Vector2(3072,572),Vector2(3072,576),Vector2(3072,580),Vector2(1536,580),Vector2(1536,588),Vector2(1532,576)]:
		_expect_blocked("continuous outer boundary at junction",p)
	_clear("four-way diagonal northwest-southeast",PackedVector2Array([Vector2(1510,-26),Vector2(1562,26)]))
	_clear("four-way diagonal northeast-southwest",PackedVector2Array([Vector2(1562,-26),Vector2(1510,26)]))
