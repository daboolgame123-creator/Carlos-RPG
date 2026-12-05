extends Node2D
## A detached interior scene. The surface simulation and its actors retain
## their canonical coordinates and ownership; no copy of the world is made.
const REGION_ID := &"rock_cave"
const ORIGIN := Vector2(8192, 4096)
const BOUNDS := Rect2(8192, 4096, 960, 768)
const TILE := 32
const GRID := Vector2i(30, 24)
const OUTSIDE_PORTAL := Vector2(2656, 882)
const RETURN_POINT := Vector2(2656, 910)
const ARRIVAL := ORIGIN + Vector2(480, 644)
const EXIT_POINT := ORIGIN + Vector2(480, 688)
const AMBIENT := Color(0.54, 0.58, 0.69)
const FLOORS := [
	Rect2i(12, 18, 6, 4), Rect2i(14, 12, 2, 7), Rect2i(7, 5, 16, 8),
	Rect2i(22, 8, 4, 3), Rect2i(25, 6, 3, 7), Rect2i(4, 8, 4, 4),
]
const ROCKS := [Vector2i(9, 6), Vector2i(20, 11), Vector2i(13, 8), Vector2i(26, 7)]
const TORCHES := [
	Vector2(410, 625), Vector2(550, 625), Vector2(454, 544),
	Vector2(276, 210), Vector2(680, 210), Vector2(372, 370), Vector2(162, 310),
]
const CRYSTALS := [Vector2(850, 270), Vector2(837, 375), Vector2(608, 198)]
static var _glow_texture: GradientTexture2D

static func contains(point: Vector2) -> bool:
	return BOUNDS.has_point(point)

static func walkable_cell(cell: Vector2i) -> bool:
	if cell in ROCKS: return false
	for rect in FLOORS:
		if rect.has_point(cell): return true
	return false

static func contains_floor(point: Vector2) -> bool:
	if not contains(point): return false
	var local := (point - ORIGIN) / float(TILE)
	return walkable_cell(Vector2i(floori(local.x), floori(local.y)))

static func make_light(point: Vector2, tint: Color, energy: float, size: float) -> PointLight2D:
	if _glow_texture == null:
		var gradient := Gradient.new()
		gradient.offsets = PackedFloat32Array([0.0, 0.38, 0.74, 1.0])
		gradient.colors = PackedColorArray([Color.WHITE, Color(1,1,1,0.65), Color(1,1,1,0.15), Color(1,1,1,0)])
		_glow_texture = GradientTexture2D.new()
		_glow_texture.gradient = gradient
		_glow_texture.width = 128
		_glow_texture.height = 128
		_glow_texture.fill = GradientTexture2D.FILL_RADIAL
		_glow_texture.fill_from = Vector2(0.5, 0.5)
		_glow_texture.fill_to = Vector2(1.0, 0.5)
	var lamp := PointLight2D.new()
	lamp.texture = _glow_texture
	lamp.position = point
	lamp.color = tint
	lamp.energy = energy
	lamp.texture_scale = size
	lamp.shadow_enabled = false
	return lamp

func _ready() -> void:
	# One static body, with maximal horizontal runs of solid tiles. Geometry
	# and drawing share walkable_cell rather than maintaining two maps.
	var walls := StaticBody2D.new()
	walls.name = "CaveWalls"
	walls.collision_layer = 1
	walls.collision_mask = 0
	add_child(walls)
	for y in range(GRID.y):
		var x := 0
		while x < GRID.x:
			if walkable_cell(Vector2i(x, y)):
				x += 1
				continue
			var start := x
			while x < GRID.x and not walkable_cell(Vector2i(x, y)):
				x += 1
			var shape := RectangleShape2D.new()
			shape.size = Vector2((x-start)*TILE, TILE)
			var collider := CollisionShape2D.new()
			collider.shape = shape
			collider.position = Vector2((start+x)*TILE*0.5, (y+0.5)*TILE)
			walls.add_child(collider)
	for point in TORCHES:
		add_child(make_light(point, Color("#ffc27a"), 0.95, 2.2))
	for point in CRYSTALS:
		add_child(make_light(point, Color("#67d7d5"), 0.8, 1.7))

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, BOUNDS.size), Color("#080b10"))
	for y in range(GRID.y):
		for x in range(GRID.x):
			var cell := Vector2i(x,y)
			var p := Vector2(cell*TILE)
			if walkable_cell(cell):
				var shade: int = (x*17+y*31+x*y*3)%5
				var floor_color := Color("#33363d").lightened(float(shade)*0.016)
				draw_rect(Rect2(p,Vector2(TILE,TILE)),floor_color)
				if (x+y)%3 == 0:
					draw_line(p+Vector2(5,22),p+Vector2(17,25),Color("#46454b"))
					draw_rect(Rect2(p+Vector2(23,7),Vector2(3,2)),Color("#56545b"))
				if not walkable_cell(cell+Vector2i(0,-1)):
					draw_rect(Rect2(p,Vector2(TILE,4)),Color("#171a21"))
				continue
			var edge := false
			for offset in [Vector2i.UP,Vector2i.DOWN,Vector2i.LEFT,Vector2i.RIGHT]:
				if walkable_cell(cell+offset): edge = true
			if edge:
				draw_rect(Rect2(p,Vector2(TILE,TILE)),Color("#232630"))
				draw_rect(Rect2(p+Vector2(0,3),Vector2(TILE,7)),Color("#41414a"))
				draw_rect(Rect2(p+Vector2(3,11),Vector2(26,18)),Color("#2e303a"))
				draw_line(p+Vector2(4,21),p+Vector2(18,13),Color("#4b4a52"),2)
				if walkable_cell(cell+Vector2i(0,1)):
					draw_rect(Rect2(p+Vector2(0,28),Vector2(TILE,4)),Color("#171b22"))
	# A warm exit and a cold crystal chamber are landmarks, not quest arrows.
	var door := EXIT_POINT-ORIGIN
	draw_rect(Rect2(door-Vector2(25,9),Vector2(50,18)),Color("#191b20"))
	draw_rect(Rect2(door-Vector2(29,15),Vector2(6,26)),Color("#8d7862"))
	draw_rect(Rect2(door+Vector2(23,-15),Vector2(6,26)),Color("#8d7862"))
	draw_rect(Rect2(door-Vector2(25,15),Vector2(50,5)),Color("#a18b70"))
	draw_rect(Rect2(door-Vector2(20,-10),Vector2(40,3)),Color("#c3a875"))
	for point in TORCHES:
		draw_rect(Rect2(point+Vector2(-2,-1),Vector2(4,12)),Color("#6d4a33"))
		draw_rect(Rect2(point+Vector2(-5,-10),Vector2(10,10)),Color("#a55b32"))
		draw_rect(Rect2(point+Vector2(-3,-13),Vector2(6,9)),Color("#f9b65d"))
		draw_rect(Rect2(point+Vector2(-1,-16),Vector2(3,9)),Color("#fff1b3"))
	for point in CRYSTALS:
		for offset in [Vector2(-9,5),Vector2(4,0),Vector2(11,7)]:
			var c: Vector2 = point+offset
			draw_colored_polygon(PackedVector2Array([c+Vector2(-5,7),c+Vector2(-5,-5),c+Vector2(0,-15),c+Vector2(5,-5),c+Vector2(5,7)]),Color("#48979d"))
			draw_line(c+Vector2(0,-14),c+Vector2(0,5),Color("#b6f1dd"),2)
