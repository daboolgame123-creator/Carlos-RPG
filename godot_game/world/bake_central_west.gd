extends "res://world/bake_regions.gd"

const Layout = preload("res://world/central_west_layout.gd")
const OAK_SCENE := "res://world/regions/oak.tscn"
const OAK_ART := "res://assets/art03_terrain/oak.png"
const JOIN_ART := "res://assets/regions/oak_west_join.png"
const RIPPLES := "res://assets/art01_water/ripples.png"
const TRACE_WIDTH := 12

class Terrain:
	var ground: Image
	var solids: Array[Rect2i] = []
	var polygon_solids: Array[PackedVector2Array] = []

	func image() -> Image:
		return ground

func _initialize() -> void:
	if not "--central-west" in OS.get_cmdline_user_args():
		push_error("Run the west terrain bake with --central-west")
		quit(2)
		return
	var oak := Image.new()
	if oak.load_png_from_buffer(FileAccess.get_file_as_bytes(OAK_ART)) != OK or oak.get_height() != Layout.SIZE.y:
		push_error("Western seam needs the current Oak terrain source")
		quit(1)
		return
	var oak_scene := _opened_oak()
	if oak_scene.is_empty():
		quit(1)
		return
	var water_detail := Image.new()
	if water_detail.load_png_from_buffer(FileAccess.get_file_as_bytes(RIPPLES)) != OK:
		push_error("Could not read the shared water detail")
		quit(1)
		return
	var edge := _oak_edge(oak)
	var result := _make_terrain(edge, water_detail)
	if not _write_region("Central_West", result, 0):
		quit(1)
		return
	if not _write_water_flow(result, 0, Rect2i(0, 380, 706, 196), "west_creek_flow") \
			or not _write_water_flow(result, 1, Rect2i(161, 127, 49, 37), "west_spring_flow"):
		push_error("Could not save both west water masks")
		quit(1)
		return
	var join := Image.create_empty(TRACE_WIDTH, Layout.SIZE.y, false, Image.FORMAT_RGB8)
	for y in Layout.SIZE.y:
		for x in TRACE_WIDTH:
			var side: Color = result.ground.get_pixel(Layout.SIZE.x - 1, y)
			var fraction := float(x) / (TRACE_WIDTH - 1)
			join.set_pixel(x, y, side.lerp(oak.get_pixel(TRACE_WIDTH, y), pow(fraction, 3.0)))
	if join.save_png(JOIN_ART) != OK:
		push_error("Could not save the Oak transition")
		quit(1)
		return
	var oak_file := FileAccess.open(OAK_SCENE, FileAccess.WRITE)
	if oak_file == null:
		push_error("Could not update the Oak seam collider")
		quit(1)
		return
	oak_file.store_string(oak_scene)
	oak_file.close()
	print("CARLOS_P9_WEST_BAKE PASS: west terrain, Oak edge, existing owner scenes preserved")
	quit()

func _opened_oak() -> String:
	var source := FileAccess.get_file_as_string(OAK_SCENE).replace("\r\n", "\n")
	var body := RegEx.create_from_string('(?m)^\\[node name="Rect[0-9]+" type="CollisionShape2D" parent="TerrainColliders"\\]\\nposition = Vector2\\(4\\.0, 288\\.0\\)\\nshape = SubResource\\("Rect_8x560"\\)\\n\\n')
	var shape := '[sub_resource type="RectangleShape2D" id="Rect_8x560"]\nsize = Vector2(8, 560)\n\n'
	var occurrences := body.search_all(source).size()
	if occurrences == 0 and not source.contains('Rect_8x560') and source.contains('name="Oak"'):
		return source
	if occurrences != 1 or not source.contains(shape):
		push_error("Oak west boundary changed; review the seam before baking")
		return ""
	var header := RegEx.create_from_string('load_steps=([0-9]+)')
	var match := header.search(source)
	if match == null:
		push_error("Oak scene is missing its resource header")
		return ""
	source = body.sub(source, "").replace(shape, "")
	return header.sub(source, "load_steps=%d" % (int(match.get_string(1)) - 1))

func _oak_edge(oak: Image) -> Array[Color]:
	var result: Array[Color] = []
	for y in Layout.SIZE.y:
		var center := oak.get_pixel(TRACE_WIDTH, y)
		var sum := Color(0, 0, 0, 0)
		var count := 0
		for offset in range(-12, 13, 2):
			var row := clampi(y + offset, 0, Layout.SIZE.y - 1)
			var sample := oak.get_pixel(TRACE_WIDTH, row)
			if absf(center.get_luminance() - sample.get_luminance()) < 0.12:
				sum += sample
				count += 1
		result.append(sum / float(count))
	return result

func _make_terrain(edge: Array[Color], water_detail: Image) -> Terrain:
	var design := Terrain.new()
	design.ground = Image.create_empty(Layout.SIZE.x, Layout.SIZE.y, false, Image.FORMAT_RGB8)
	design.solids.assign([Rect2i(0, 0, 960, 8), Rect2i(0, 568, 960, 8), Rect2i(0, 8, 8, 560)])
	design.polygon_solids.append(_stream_banks(19.0))
	var spring := PackedVector2Array()
	for i in 12:
		spring.append(Layout.SPRING + Vector2.from_angle(TAU * i / 12.0) * Vector2(18, 12))
	design.polygon_solids.append(spring)

	var rolling := FastNoiseLite.new()
	rolling.seed = 29407
	rolling.frequency = 0.014
	var detail := FastNoiseLite.new()
	detail.seed = 14071
	detail.frequency = 0.21
	var stream := PackedVector2Array(Layout.STREAM)
	var road := PackedVector2Array(Layout.ROAD)
	var mill := PackedVector2Array(Layout.MILL_PATH)
	var glade := PackedVector2Array(Layout.GLADE_PATH)
	var meadow_path := PackedVector2Array(Layout.MEADOW_PATH)
	var field_path := PackedVector2Array(Layout.FIELD_PATH)
	var yard := PackedVector2Array([Vector2(447, 354), Vector2(484, 365), Vector2(530, 383)])
	for y in range(0, Layout.SIZE.y, 2):
		for x in range(0, Layout.SIZE.x, 2):
			var point := Vector2(x, y)
			var broad := rolling.get_noise_2dv(point)
			var grain := detail.get_noise_2dv(point)
			var grass := Color("#596a45").lerp(Color("#88915a"), clampf(0.48 + broad * 0.64 + grain * 0.18, 0, 1))
			var speckle := posmod(x * 83 + y * 137 + (x ^ y) * 11, 97)
			var hill := maxf(0.0, 1.0 - (point - Vector2(505, 134)).length() / 145.0)
			grass = grass.lightened(0.12 * hill)
			var meadow := smoothstep(0.10, 0.46, broad + grain * 0.22)
			grass = grass.lerp(Color("#a3a05f"), meadow * 0.23)
			if speckle < 5 or (grain > 0.29 and speckle > 87):
				grass = grass.lerp(Color("#b3a675"), 0.19 + meadow * 0.26)
			elif speckle > 90:
				grass = grass.darkened(0.12)
			var lowland := 1.0 - smoothstep(20.0, 103.0, _distance(point, stream))
			var copse := 1.0 - smoothstep(44.0, 142.0, point.distance_to(Vector2(402, 96)))
			grass = grass.lerp(Color("#677c57"), lowland * 0.32)
			grass = grass.lerp(Color("#4d6144"), copse * 0.38)
			var color := grass
			var broad_road := _distance(point, road)
			var path_width := lerpf(15.0, 34.0, smoothstep(45.0, 560.0, float(x)))
			var earth := Color("#8b7955").lerp(Color("#b2a17c"), clampf(0.55 + broad * 0.35 + grain * 0.20, 0, 1))
			var ruts := 1.0 - smoothstep(1.0, 5.0, absf(broad_road - path_width * 0.39 + grain))
			earth = earth.lerp(Color("#695d44"), ruts * (0.15 + maxf(0.0, broad) * 0.18))
			if speckle < 6:
				earth = earth.lerp(Color("#c5b694"), 0.33)
			elif speckle > 92:
				earth = earth.darkened(0.16)
			var path_depth := broad_road - path_width
			color = color.lerp(earth, 1.0 - smoothstep(-3.0, 3.0, path_depth + grain * 3.0))
			var mill_depth := minf(_distance(point, mill) - 10.0, _distance(point, yard) - 6.5)
			var glade_depth := _distance(point, glade) - lerpf(3.0, 6.5, smoothstep(171.0, 300.0, float(y)))
			color = color.lerp(earth, (1.0 - smoothstep(-3.0, 3.0, mill_depth + grain * 2.0)) * 0.80)
			color = color.lerp(earth, (1.0 - smoothstep(-2.0, 3.0, glade_depth + grain * 2.0)) * 0.62)
			var meadow_depth := _distance(point, meadow_path) - (5.0 + broad * 2.1)
			var field_depth := _distance(point, field_path) - 7.0
			color = color.lerp(earth, (1.0 - smoothstep(-2.0, 5.0, meadow_depth + grain * 4.0)) * 0.60)
			color = color.lerp(earth, (1.0 - smoothstep(-3.0, 4.0, field_depth + grain * 3.0)) * 0.76)
			for field: Rect2 in Layout.FIELDS:
				if field.has_point(point):
					var edge_distance := minf(minf(x - field.position.x, field.end.x - x),
						minf(y - field.position.y, field.end.y - y))
					var loam := Color("#5d4d37").lerp(Color("#978058"), 0.40 + grain * 0.30)
					var furrow := posmod(x - int(field.position.x) + int((y - field.position.y) * 0.20), 12)
					if furrow < 5:
						var wheat := field.position.y < 300.0
						var crop := Color("#a79b5d") if wheat else Color("#7b8351")
						crop = crop.lerp(Color("#c6af70"), 0.25 if speckle < 24 else 0.0)
						loam = loam.lerp(crop, 0.77 if speckle > 17 else 0.50)
					elif furrow > 8:
						loam = loam.darkened(0.14)
					color = grass.lerp(loam, smoothstep(0.0, 4.0, edge_distance + grain * 3.0))
			if x > 23 and x < 60 and absf(y - 322.0) < 27.0:
				color = color.lerp(grass, (60.0 - x) / 37.0)
			var river := _distance(point, stream)
			var spring_depth := ((point - Layout.SPRING) / Vector2(18, 12)).length()
			if river < 29.0 or spring_depth < 1.38:
				var bank := Color("#667257").lerp(Color("#9b9871"), clampf(0.4 + grain * 0.4, 0, 1))
				if speckle < 16:
					bank = bank.lerp(Color("#b2a789"), 0.43)
				color = color.lerp(bank, 0.78 * (1.0 - minf(smoothstep(22.0, 30.0, river),
					smoothstep(1.02, 1.42, spring_depth))))
				if Geometry2D.is_point_in_polygon(point, design.polygon_solids[0]) or Geometry2D.is_point_in_polygon(point, spring):
					var depth := minf(river / 21.0, spring_depth)
					color = Color("#355750").lerp(Color("#81968a"), clampf(depth * 0.89 + grain * 0.20, 0, 1))
					var ripple := water_detail.get_pixel(x % water_detail.get_width(), y % water_detail.get_height())
					color = color.lerp(Color("#97ad9f"), ripple.r * ripple.a * 0.13)
			var exterior := minf(float(x), minf(y, Layout.SIZE.y - 1 - y))
			color = color.darkened((1.0 - smoothstep(3.0, 38.0, exterior)) * 0.27)
			for offset_y in 2:
				for offset_x in 2:
					var column := x + offset_x
					var row := y + offset_y
					var seam_depth := Layout.SIZE.x - 1 - column
					var weight := 1.0 - smoothstep(0.0, 94.0, float(seam_depth))
					var target := edge[row].lerp(color, 0.15 + grain * 0.10)
					design.ground.set_pixel(column, row, color.lerp(target, weight))
	return design

func _write_water_flow(design: Terrain, index: int, bounds: Rect2i, name: String) -> bool:
	var flow := Image.create_empty(bounds.size.x, bounds.size.y, false, Image.FORMAT_RGBA8)
	var channel := PackedVector2Array(Layout.STREAM)
	var polygon := design.polygon_solids[index]
	for y in bounds.size.y:
		for x in bounds.size.x:
			var point := Vector2(bounds.position + Vector2i(x, y))
			if not Geometry2D.is_point_in_polygon(point, polygon):
				continue
			var depth := 1.0 - (_distance(point, channel) / 19.0 if index == 0
				else ((point - Layout.SPRING) / Vector2(18, 12)).length())
			var water := smoothstep(0.0, 0.35, depth)
			flow.set_pixel(x, y, Color(0.78, 0.56 + smoothstep(440.0, 640.0, point.x) * 0.24,
				clampf(depth, 0.0, 1.0), 0.68 * water))
	return flow.save_png("res://assets/regions/%s.png" % name) == OK

func _distance(point: Vector2, nodes: PackedVector2Array) -> float:
	var smallest := INF
	for i in nodes.size() - 1:
		var near := Geometry2D.get_closest_point_to_segment(point, nodes[i], nodes[i + 1])
		smallest = minf(smallest, point.distance_squared_to(near))
	return sqrt(smallest)

func _stream_banks(width: float) -> PackedVector2Array:
	var north := PackedVector2Array()
	var south := PackedVector2Array()
	for center: Vector2 in Layout.STREAM:
		north.append(center - Vector2(0, width))
		south.append(center + Vector2(0, width))
	south.reverse()
	north.append_array(south)
	return north
