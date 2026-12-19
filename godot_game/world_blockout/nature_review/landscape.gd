extends Node2D
## Presentation over the existing surface polygons. No collision bodies here.

const Water = preload("res://presentation/art01_water.gd")
const Plan = preload("res://world_blockout/surface_plan.gd")
const WATER_CACHE_STEP := 3
const FIELD := Rect2(27768, 36864, 1512, 1122)
const A := "res://assets/p9_nature/"
const MEADOW = preload(A + "terrain/natural_meadow.png")
const SWARD = preload(A + "terrain/dense_sward.png")
const FOREST = preload(A + "terrain/forest_floor.png")
const ROAD = preload(A + "terrain/used_dirt_road.png")
const BANK = preload(A + "terrain/wet_bank.png")
const SHALLOW = preload(A + "terrain/shallow_water.png")
const DEEP = preload(A + "terrain/deep_water.png")
const MILL = preload(A + "bridges/mill_bridge.png")

var water: Node2D
var decks := Node2D.new()

func configure(plan: RefCounted) -> void:
	z_index = -2
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var grass := Polygon2D.new()
	var frame: PackedVector2Array = plan.rect_poly(FIELD)
	grass.polygon = frame
	var ink := ShaderMaterial.new()
	ink.shader = preload("terrain.gdshader")
	ink.set_shader_parameter("meadow", MEADOW)
	ink.set_shader_parameter("sward", SWARD)
	ink.set_shader_parameter("forest", FOREST)
	ink.set_shader_parameter("center", Vector2(28450, 37285))
	grass.material = ink
	add_child(grass)
	add_child(decks)
	var deck_direction := Vector2.RIGHT
	var deck_center := Vector2(28260,37285)
	for key in plan.bridges:
		var bridge: PackedVector2Array = plan.bridges[key]
		if key == "west_east/central":
			deck_direction = bridge[0].direction_to(bridge[1])
			deck_center = (bridge[0]+bridge[1])*0.5
	var along := deck_direction * 128.0
	var across := deck_direction.orthogonal() * 66.0
	var span := PackedVector2Array([deck_center-along-across, deck_center+along-across,
		deck_center+along+across, deck_center-along+across])
	var plank_dimensions := Vector2(11, 15)
	var planks := ImageTexture.create_from_image(MILL.get_image().get_region(Rect2i(57, 42, 11, 15)))
	for feature in plan.features:
		if not FIELD.intersects(feature.bounds):
			continue
		var tint: Color = feature.color
		if tint not in [Plan.ROAD, Plan.DECK, Color("#aa845a"), Color("#74654e")]:
			continue
		var clip := frame if tint == Plan.ROAD else span
		for shape in Geometry2D.intersect_polygons(feature.poly, clip):
			if Geometry2D.triangulate_polygon(shape).is_empty():
				continue
			var layer := Polygon2D.new()
			layer.polygon = shape
			layer.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
			var uv := PackedVector2Array()
			if tint == Plan.ROAD:
				layer.texture = ROAD
				uv = shape
				add_child(layer)
			else:
				layer.color = tint
				if tint == Plan.DECK:
					layer.texture = planks
					layer.color = Color.WHITE
					for point in shape:
						uv.append(Vector2(point.dot(deck_direction),
							point.dot(deck_direction.orthogonal()) * plank_dimensions.y / Plan.ROAD_WIDTH))
				decks.add_child(layer)
			layer.uv = uv
	_make_water(plan)
	move_child(decks, -1)

func _make_water(plan: RefCounted) -> void:
	# Read the effective path through the same terrain source used for collision.
	var record: Dictionary = {}
	for river in plan.source.waterways.rivers:
		if river.id == "central":
			record = river
	var path: PackedVector2Array = plan._edits.rivers.get("central", {}).get("points", Plan.points(record.points))
	var width: float = plan._edits.rivers.get("central", {}).get("width", Plan.WATER_WIDTHS.central)
	var river_start: Vector2 = path[0]
	var river_end: Vector2 = path[-1]
	var size := Vector2i(FIELD.size) / WATER_CACHE_STEP
	var bed := Image.create_empty(size.x,size.y,false,Image.FORMAT_RGBA8)
	var flow := Image.create_empty(size.x,size.y,false,Image.FORMAT_RGBA8)
	var reflections := Image.create_empty(size.x,size.y,false,Image.FORMAT_RGBA8)
	var sand := SHALLOW.get_image()
	var deep := DEEP.get_image()
	var shore := BANK.get_image()
	for y in size.y:
		for x in size.x:
			var point := FIELD.position + Vector2(x,y) * WATER_CACHE_STEP
			var nearest := Geometry2D.get_closest_point_to_segment(point, river_start, river_end)
			var heading := river_start.direction_to(river_end)
			for i in range(1,path.size()):
				var sample := Geometry2D.get_closest_point_to_segment(point,path[i-1],path[i])
				if i == 1 or point.distance_squared_to(sample) < point.distance_squared_to(nearest):
					nearest = sample
					heading = path[i-1].direction_to(path[i])
			var distance := point.distance_to(nearest)
			if distance > width * 0.5 + 18.0:
				continue
			var tx := posmod(roundi(point.x),256)
			var ty := posmod(roundi(point.y),256)
			var bank := shore.get_pixel(tx,ty)
			var edge := width * 0.5 - distance + (bank.g - 0.4) * 12.0
			var coverage := smoothstep(-17.0,-2.0,edge)
			var wet := smoothstep(-3.0,5.0,edge)
			var bottom := sand.get_pixel(tx,ty)
			var depth := smoothstep(2.0,43.0,edge + (bottom.g - 0.5) * 20.0)
			var color := bank.lerp(bottom.lerp(deep.get_pixel(tx,ty),depth),wet)
			color.a = maxf(coverage,wet)
			bed.set_pixel(x,y,color)
			flow.set_pixel(x,y,Color(0.502 + heading.x * 0.36,0.502 + heading.y * 0.36,depth,wet))
			var lamp := 1.0 - smoothstep(12.0, 42.0, point.distance_to(Vector2(28327,37371)))
			reflections.set_pixel(x,y,Color(0, 0, 0.19 * lamp, (1.0 - smoothstep(0.0,5.0,absf(edge - 1.0))) * 0.05))
	water = Water.new()
	water.scale = Vector2.ONE * WATER_CACHE_STEP
	water.configure_surface(FIELD.position, ImageTexture.create_from_image(bed),
		ImageTexture.create_from_image(flow), Vector2.ZERO, true)
	water.material_water.set_shader_parameter("reflections", ImageTexture.create_from_image(reflections))
	water.material_water.set_shader_parameter("authored_reflections", true)
	water.material_water.set_shader_parameter("point_scale", float(WATER_CACHE_STEP))
	add_child(water)

func advance(observer: Vector2, daylight: Color, delta: float, quality: int) -> void:
	if water.profile != quality:
		water.set_quality(quality)
	water.advance(observer, daylight, delta)
