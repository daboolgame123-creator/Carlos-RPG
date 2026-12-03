extends Node2D

const SIZE := Vector2i(1536, 576)
const AREA := Rect2(0, 0, 1536, 576)
const GRASS := Color("#586d49")
const GRASS_DARK := Color("#485e43")
const GRASS_LIGHT := Color("#697a50")
const DIRT := Color("#a58a62")
const DIRT_LIGHT := Color("#b99b70")
const DIRT_DARK := Color("#796c54")
const WOOD_DARK := Color("#3e3430")
const WOOD := Color("#795840")
const WOOD_LIGHT := Color("#a57b53")
const STONE_DARK := Color("#4e5250")
const STONE := Color("#797b69")
const STONE_LIGHT := Color("#9c9a7e")
const GOLD := Color("#edbd6e")

var _paint: Image
var _landscape: ImageTexture
var _solids: StaticBody2D
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.seed = 71246
	_solids = StaticBody2D.new()
	_solids.name = "TerrainColliders"
	_solids.collision_layer = 1
	_solids.collision_mask = 0
	add_child(_solids)
	_paint = Image.create_empty(SIZE.x, SIZE.y, false, Image.FORMAT_RGBA8)
	_paint.fill(GRASS)
	_ground()
	_village()
	_wilderness()
	_world_edge()
	_landscape = ImageTexture.create_from_image(_paint)
	_paint = null
	queue_redraw()


func _draw() -> void:
	if _landscape:
		draw_texture(_landscape, Vector2.ZERO)


func _ground() -> void:
	_poly([Vector2i(750, 0), Vector2i(1536, 0), Vector2i(1536, 576),
		Vector2i(768, 576), Vector2i(822, 444), Vector2i(767, 329), Vector2i(810, 160)], GRASS_DARK)
	_poly([Vector2i(0, 420), Vector2i(222, 437), Vector2i(418, 484),
		Vector2i(786, 477), Vector2i(824, 576), Vector2i(0, 576)], Color("#526647"))
	_poly([Vector2i(0, 63), Vector2i(201, 46), Vector2i(422, 104), Vector2i(604, 37),
		Vector2i(724, 118), Vector2i(678, 180), Vector2i(403, 153),
		Vector2i(123, 174), Vector2i(0, 152)], Color("#61744d"))
	_poly([Vector2i(915, 233), Vector2i(987, 185), Vector2i(1100, 178), Vector2i(1233, 235),
		Vector2i(1280, 357), Vector2i(1234, 437), Vector2i(1049, 434),
		Vector2i(918, 379), Vector2i(876, 293)], Color("#596849"))

	for particle in range(1250):
		var x := _rng.randi_range(0, SIZE.x - 9)
		var y := _rng.randi_range(0, SIZE.y - 8)
		var light := particle % 3 == 0
		var tint := GRASS_LIGHT if light else Color("#4e6146")
		if x > 820:
			tint = Color("#64734f") if light else Color("#43583e")
		_rect(x, y, _rng.randi_range(2, 7), 1, tint)
		if particle % 4 == 0:
			_rect(x + 2, y - 2, 1, 2, tint)

	# The common road joins both regions at the same height and bends in the woods.
	_road_strip([Vector2i(0, 306), Vector2i(150, 303), Vector2i(340, 305), Vector2i(494, 307),
		Vector2i(672, 301), Vector2i(824, 309), Vector2i(950, 313), Vector2i(1075, 300),
		Vector2i(1208, 314), Vector2i(1368, 348), Vector2i(1536, 347)], 31)
	_poly([Vector2i(259, 301), Vector2i(275, 237), Vector2i(312, 214), Vector2i(405, 215),
		Vector2i(439, 243), Vector2i(448, 312), Vector2i(382, 338), Vector2i(300, 334)],
		DIRT_DARK)
	_poly([Vector2i(264, 300), Vector2i(282, 240), Vector2i(316, 219), Vector2i(400, 220),
		Vector2i(434, 246), Vector2i(442, 307), Vector2i(378, 332), Vector2i(302, 328)], DIRT_LIGHT)
	for row in range(11):
		for column in range(14):
			var x := 284 + column * 10 + (row % 2) * 5
			var y := 236 + row * 7
			if _paint.get_pixel(x, y).is_equal_approx(DIRT_LIGHT):
				_rect(x, y, 8, 5, Color("#a88b66") if (column + row) % 3 == 0 else Color("#af936d"))
				_rect(x + 1, y, 5, 1, Color("#c1a47b"))

	_road_strip([Vector2i(540, 307), Vector2i(557, 278), Vector2i(586, 244), Vector2i(586, 202)], 13)
	_road_strip([Vector2i(177, 306), Vector2i(179, 350), Vector2i(204, 366), Vector2i(207, 446)], 8)
	_road_strip([Vector2i(263, 309), Vector2i(265, 352), Vector2i(313, 368), Vector2i(315, 454)], 8)
	_road_strip([Vector2i(461, 309), Vector2i(460, 351), Vector2i(517, 367), Vector2i(518, 452)], 8)

	for grain in range(220):
		var x := _rng.randi_range(12, SIZE.x - 12)
		var y := _rng.randi_range(219, 368)
		var sample := _paint.get_pixel(x, y)
		if sample.is_equal_approx(DIRT) or sample.is_equal_approx(DIRT_LIGHT):
			_rect(x, y, _rng.randi_range(2, 5), 1, Color("#947b58") if grain % 3 == 0 else Color("#bfa077"))

	for tuft in range(156):
		var x := _rng.randi_range(14, SIZE.x - 13)
		var y := _rng.randi_range(22, SIZE.y - 19)
		var sample := _paint.get_pixel(x, y)
		if sample.is_equal_approx(GRASS) or sample.is_equal_approx(GRASS_DARK):
			_sprig(x, y, tuft)


func _village() -> void:
	_cottage(Vector2i(118, 376), Color("#a45642"), Color("#d58b60"))
	_cottage(Vector2i(225, 378), Color("#647b77"), Color("#8fa29a"))
	_cottage(Vector2i(420, 379), Color("#a16b46"), Color("#c79158"))
	_cottage(Vector2i(94, 184), Color("#647b77"), Color("#8fa29a"))
	_cottage(Vector2i(396, 156), Color("#a45642"), Color("#d58b60"))
	_farm(Vector2i(187, 188))
	_stall(Vector2i(319, 215), Color("#b55742"), Color("#dfbe85"), true)
	_stall(Vector2i(420, 235), Color("#506d65"), Color("#c4c58b"), false)
	_well(Vector2i(350, 373))
	_mine(Vector2i(585, 195))

	for pos in [Vector2i(65, 228), Vector2i(275, 178), Vector2i(313, 156), Vector2i(346, 163),
		Vector2i(453, 173), Vector2i(85, 365), Vector2i(110, 474), Vector2i(191, 473),
		Vector2i(380, 474), Vector2i(542, 421), Vector2i(582, 393), Vector2i(660, 386),
		Vector2i(710, 209), Vector2i(688, 163), Vector2i(664, 197)]:
		_tree(pos, false)

	_fence(18, 256, 75)
	_fence(14, 349, 92)
	_fence(558, 346, 96)
	_fence(558, 380, 72)
	_fence(658, 255, 57)
	_stone_wall(707, 268, 56)
	_stone_wall(707, 339, 56)
	_lantern(294, 253)
	_lantern(376, 323)
	_lantern(630, 263)
	_lantern(746, 263)
	_lantern(746, 345)
	_sign(691, 325)
	_sign(545, 266)


func _wilderness() -> void:
	for pos in [Vector2i(789, 181), Vector2i(818, 198), Vector2i(844, 143), Vector2i(871, 218),
		Vector2i(902, 156), Vector2i(916, 230), Vector2i(954, 196), Vector2i(975, 146),
		Vector2i(1004, 175), Vector2i(1046, 151), Vector2i(1089, 133), Vector2i(1135, 166),
		Vector2i(1167, 199), Vector2i(1204, 180), Vector2i(1250, 235), Vector2i(1283, 179),
		Vector2i(1314, 216), Vector2i(1349, 166), Vector2i(1396, 226), Vector2i(1434, 207),
		Vector2i(1473, 244), Vector2i(1505, 189), Vector2i(785, 397), Vector2i(810, 421),
		Vector2i(850, 383), Vector2i(883, 439), Vector2i(930, 420), Vector2i(966, 455),
		Vector2i(996, 398), Vector2i(1037, 450), Vector2i(1106, 464), Vector2i(1158, 445),
		Vector2i(1201, 460), Vector2i(1241, 432), Vector2i(1275, 454), Vector2i(1318, 427),
		Vector2i(1357, 464), Vector2i(1394, 424), Vector2i(1436, 450), Vector2i(1480, 414)]:
		_tree(pos, true)
	for x in range(784, 1520, 31):
		_tree(Vector2i(x, _rng.randi_range(52, 96)), true)
		_tree(Vector2i(x + 9, _rng.randi_range(520, 554)), true)
	for pos in [Vector2i(834, 262), Vector2i(894, 357), Vector2i(971, 259), Vector2i(1011, 358),
		Vector2i(1126, 251), Vector2i(1207, 363), Vector2i(1294, 279), Vector2i(1355, 394),
		Vector2i(1429, 286), Vector2i(1484, 386)]:
		_boulder(pos, 24)
	_deadfall(Vector2i(1054, 393))
	_deadfall(Vector2i(1170, 236))
	_sign(795, 327)
	_sign(1435, 364)

	for x in range(1030, 1131, 17):
		_rect(x, 320 + (x % 4) * 3, 6, 1, Color("#6d704c"))
		_rect(x + 2, 322 + (x % 4) * 3, 4, 1, Color("#737654"))


func _world_edge() -> void:
	# Low retaining edges are drawn at the same bands used for the world bounds.
	_rect(0, 0, SIZE.x, 8, Color("#364639"))
	_rect(0, SIZE.y - 8, SIZE.x, 8, Color("#364639"))
	_rect(0, 0, 8, SIZE.y, Color("#364639"))
	_rect(SIZE.x - 8, 0, 8, SIZE.y, Color("#364639"))
	_rect(8, 8, SIZE.x - 16, 2, Color("#718165"))
	_rect(8, SIZE.y - 10, SIZE.x - 16, 2, Color("#718165"))
	_rect(8, 9, 2, SIZE.y - 18, Color("#718165"))
	_rect(SIZE.x - 10, 9, 2, SIZE.y - 18, Color("#718165"))
	_solid(Rect2i(0, 0, SIZE.x, 8))
	_solid(Rect2i(0, SIZE.y - 8, SIZE.x, 8))
	_solid(Rect2i(0, 8, 8, SIZE.y - 16))
	_solid(Rect2i(SIZE.x - 8, 8, 8, SIZE.y - 16))


func _road_strip(points: Array[Vector2i], half_width: int) -> void:
	var border: Array[Vector2i] = []
	var body: Array[Vector2i] = []
	var center: Array[Vector2i] = []
	# Main road widens vertically. The shorter, northbound lanes widen horizontally.
	var offset := Vector2i(0, 1) if absi(points[points.size() - 1].x - points[0].x) > 500 else Vector2i(1, 0)
	for point in points:
		border.append(point - offset * (half_width + 3))
		body.append(point - offset * half_width)
		center.append(point - offset * maxi(2, half_width - 7))
	for index in range(points.size() - 1, -1, -1):
		border.append(points[index] + offset * (half_width + 3))
		body.append(points[index] + offset * half_width)
		center.append(points[index] + offset * maxi(2, half_width - 7))
	_poly(border, DIRT_DARK)
	_poly(body, DIRT)
	_poly(center, DIRT_LIGHT)


func _cottage(origin: Vector2i, roof: Color, highlight: Color) -> void:
	var x := origin.x
	var y := origin.y
	_rect(x + 4, y + 48, 75, 13, Color("#4b5944"))
	_rect(x + 6, y + 20, 68, 38, WOOD_DARK)
	_rect(x + 8, y + 22, 64, 33, Color("#c9b488"))
	_rect(x + 9, y + 39, 62, 16, Color("#ad956b"))
	_rect(x + 6, y + 51, 68, 7, STONE_DARK)
	_rect(x + 8, y + 51, 64, 4, STONE)
	for beam in [9, 29, 50, 69]:
		_rect(x + beam, y + 23, 3, 28, WOOD)
	_rect(x + 7, y + 37, 66, 4, WOOD)
	_roof(Rect2i(x, y - 17, 80, 46), roof, highlight)
	_rect(x + 52, y - 15, 10, 22, STONE_DARK)
	_rect(x + 53, y - 16, 8, 19, STONE)
	_rect(x + 51, y - 17, 12, 4, STONE_LIGHT)
	_window(x + 14, y + 31)
	_window(x + 56, y + 31)
	_rect(x + 34, y + 31, 15, 24, WOOD_DARK)
	_rect(x + 36, y + 34, 11, 19, WOOD_LIGHT)
	_rect(x + 38, y + 35, 1, 17, WOOD)
	_rect(x + 44, y + 43, 2, 2, GOLD)
	_rect(x + 32, y + 55, 20, 5, STONE_LIGHT)
	_solid(Rect2i(x + 5, y - 10, 70, 68))


func _roof(bounds: Rect2i, roof: Color, highlight: Color) -> void:
	var x := bounds.position.x
	var y := bounds.position.y
	var w := bounds.size.x
	var h := bounds.size.y
	var peak := roundi(w * 0.30)
	_poly([Vector2i(x, y + h), Vector2i(x + peak, y), Vector2i(x + w - peak, y),
		Vector2i(x + w, y + h)], WOOD_DARK)
	for row in range(1, h - 3):
		var inset := maxi(1, roundi(lerpf(peak, 0.0, float(row) / h))) + 1
		_rect(x + inset, y + row, w - inset * 2, 1, roof if row % 7 < 5 else roof.darkened(0.25))
		if row % 7 == 2:
			for column in range(x + inset + 3, x + w - inset - 2, 9):
				_rect(column, y + row, 5, 1, highlight)
	_rect(x + 4, y + h - 7, w - 8, 3, highlight.darkened(0.12))
	_rect(x, y + h - 3, w, 3, WOOD_DARK)


func _window(x: int, y: int) -> void:
	_rect(x - 1, y - 1, 12, 12, WOOD)
	_rect(x + 1, y + 1, 8, 8, Color("#445853"))
	_rect(x + 1, y + 1, 3, 4, GOLD)
	_rect(x + 6, y + 5, 3, 4, Color("#839b7f"))
	_rect(x + 4, y + 1, 1, 8, WOOD)
	_rect(x, y + 10, 10, 2, STONE_LIGHT)


func _farm(origin: Vector2i) -> void:
	var x := origin.x
	var y := origin.y
	_rect(x, y, 77, 51, Color("#76634c"))
	_rect(x + 2, y + 2, 73, 47, Color("#4f493b"))
	for row in range(4):
		_rect(x + 6, y + row * 10 + 7, 64, 6, Color("#887150"))
		for column in range(7):
			var stalk := x + 9 + column * 9
			var head := y + row * 10 + 8
			_rect(stalk, head - 3, 1, 5, Color("#758851"))
			_rect(stalk - 2, head - 2, 4, 2, Color("#b39a60"))
			_rect(stalk, head - 4, 2, 2, Color("#dec279"))
	_fence(x, y + 48, 77)


func _stall(origin: Vector2i, dye: Color, canvas: Color, ore: bool) -> void:
	var x := origin.x
	var y := origin.y
	var width := 68 if ore else 41
	_rect(x - 5, y + 28, width + 10, 15, DIRT_DARK)
	_rect(x + 1, y + 19, width - 2, 22, WOOD_DARK)
	_rect(x + 4, y + 21, width - 8, 18, WOOD)
	_rect(x + 2, y + 19, width - 4, 7, WOOD_LIGHT)
	for column in range(5, width - 3, 7):
		_rect(x + column, y + 28, 1, 10, WOOD_DARK)
	_rect(x + 2, y - 13, 3, 54, WOOD_DARK)
	_rect(x + width - 5, y - 13, 3, 54, WOOD_DARK)
	for stripe_index in range(ceili(width / 7.0)):
		var stripe := stripe_index * 7
		var tint := canvas if stripe_index % 2 == 0 else dye
		_rect(x + stripe, y - 13, mini(7, width - stripe), 22, tint)
		_rect(x + stripe, y + 6, mini(7, width - stripe), 3, tint.darkened(0.34))
		_rect(x + stripe + 1, y + 9, mini(5, width - stripe - 1), 2, tint)
	_rect(x, y - 14, width, 2, WOOD_DARK)
	if ore:
		for index in range(5):
			var left := x + 8 + index * 10
			_rect(left, y + 20, 7, 4, STONE_DARK)
			_rect(left + 1, y + 19, 4, 3, STONE_LIGHT)
			_rect(left + 2, y + 19, 2, 1, Color("#c9b5a1"))
	else:
		for index in range(4):
			_rect(x + 7 + index * 7, y + 19, 4, 4, GOLD)
	_solid(Rect2i(x, y - 11, width, 51))


func _well(origin: Vector2i) -> void:
	var x := origin.x
	var y := origin.y
	_rect(x - 18, y + 14, 36, 10, Color("#475746"))
	_rect(x - 15, y - 5, 30, 24, STONE_DARK)
	_rect(x - 12, y - 8, 24, 23, STONE)
	_rect(x - 10, y - 5, 20, 13, Color("#273e3e"))
	_rect(x - 8, y - 1, 16, 5, Color("#72928b"))
	_rect(x - 15, y + 8, 30, 4, STONE_LIGHT)
	for side in [-12, 10]:
		_rect(x + side, y - 28, 3, 39, WOOD_DARK)
	_roof(Rect2i(x - 23, y - 43, 46, 23), Color("#865a48"), Color("#ba845d"))
	_rect(x - 1, y - 21, 1, 20, Color("#c2ab7b"))
	_solid(Rect2i(x - 15, y - 7, 30, 25))


func _mine(origin: Vector2i) -> void:
	var x := origin.x
	var y := origin.y
	_poly([Vector2i(x - 104, y + 12), Vector2i(x - 94, y - 38), Vector2i(x - 74, y - 54),
		Vector2i(x - 57, y - 79), Vector2i(x - 11, y - 93), Vector2i(x + 34, y - 92),
		Vector2i(x + 65, y - 76), Vector2i(x + 88, y - 53), Vector2i(x + 119, y - 18),
		Vector2i(x + 113, y + 13)], STONE_DARK)
	_poly([Vector2i(x - 91, y - 12), Vector2i(x - 58, y - 70), Vector2i(x - 14, y - 87),
		Vector2i(x + 33, y - 85), Vector2i(x + 83, y - 52), Vector2i(x + 111, y - 13),
		Vector2i(x + 91, y + 9), Vector2i(x - 74, y + 9)], STONE)
	_poly([Vector2i(x - 49, y - 68), Vector2i(x - 14, y - 85), Vector2i(x + 30, y - 82),
		Vector2i(x + 51, y - 67), Vector2i(x + 26, y - 71), Vector2i(x - 14, y - 70),
		Vector2i(x - 32, y - 52)], STONE_LIGHT)
	for chip in range(38):
		var rx := x + _rng.randi_range(-80, 95)
		var ry := y + _rng.randi_range(-69, 3)
		if _paint.get_pixel(rx, ry).is_equal_approx(STONE):
			_rect(rx, ry, _rng.randi_range(3, 10), 2, STONE_DARK if chip % 3 == 0 else STONE_LIGHT)
	_rect(x - 27, y - 36, 54, 44, WOOD_DARK)
	_rect(x - 23, y - 32, 46, 40, WOOD)
	_rect(x - 18, y - 27, 36, 35, Color("#242e2c"))
	_rect(x - 29, y - 37, 58, 6, WOOD_LIGHT)
	_rect(x - 24, y - 32, 5, 40, WOOD_LIGHT)
	_rect(x + 19, y - 32, 5, 40, WOOD_LIGHT)
	_rect(x - 20, y + 8, 40, 9, STONE_DARK)
	_rect(x - 18, y + 8, 36, 4, STONE_LIGHT)
	for rail_y in range(y - 8, y + 20, 5):
		_rect(x - 12, rail_y, 24, 2, WOOD_DARK)
	_rect(x - 9, y - 8, 2, 26, STONE_LIGHT)
	_rect(x + 7, y - 8, 2, 26, STONE_LIGHT)
	_lantern(x - 34, y - 4)
	_lantern(x + 34, y - 4)
	_solid(Rect2i(x - 55, y - 78, 120, 89))
	_solid(Rect2i(x - 93, y - 35, 38, 44))
	_solid(Rect2i(x + 65, y - 43, 31, 52))
	_solid(Rect2i(x + 96, y - 18, 16, 26))
	_boulder(Vector2i(x - 73, y + 20), 29)
	_boulder(Vector2i(x + 76, y + 27), 36)


func _tree(base: Vector2i, pine: bool) -> void:
	var x := base.x
	var y := base.y
	var shade := Color("#34493a")
	var middle := Color("#45604a")
	var leaf := Color("#5e7855")
	_rect(x - 12, y - 3, 28, 9, Color("#3f513e"))
	_rect(x - 4, y - 27, 8, 32, WOOD_DARK)
	_rect(x - 3, y - 21, 3, 24, WOOD_LIGHT)
	if pine:
		var height := 45 + _rng.randi_range(-4, 11)
		for branch in range(3):
			var tip := y - height + branch * 10
			var w := 9 + branch * 5
			_poly([Vector2i(x, tip), Vector2i(x + w, tip + 22), Vector2i(x + w - 4, tip + 26),
				Vector2i(x - w - 2, tip + 25), Vector2i(x - w, tip + 19)], shade)
			_poly([Vector2i(x, tip + 2), Vector2i(x + w - 4, tip + 21), Vector2i(x - w + 3, tip + 20)], middle)
			_rect(x - 6, tip + 17, 9, 2, leaf)
			_rect(x - 2, tip + 11, 6, 2, leaf)
	else:
		_poly([Vector2i(x - 20, y - 20), Vector2i(x - 20, y - 35), Vector2i(x - 10, y - 48),
			Vector2i(x + 9, y - 48), Vector2i(x + 23, y - 35), Vector2i(x + 20, y - 17),
			Vector2i(x + 4, y - 12), Vector2i(x - 9, y - 13)], shade)
		_poly([Vector2i(x - 17, y - 24), Vector2i(x - 13, y - 36), Vector2i(x - 8, y - 45),
			Vector2i(x + 9, y - 44), Vector2i(x + 19, y - 35), Vector2i(x + 14, y - 24),
			Vector2i(x - 5, y - 18)], Color("#647549"))
		_rect(x - 11, y - 37, 13, 3, Color("#7c8b56"))
		_rect(x - 7, y - 40, 8, 2, Color("#84935b"))
		_rect(x + 2, y - 31, 9, 2, Color("#84935b"))
		_rect(x - 13, y - 27, 9, 3, Color("#526745"))
	_solid(Rect2i(x - 4, y - 11, 8, 16))


func _boulder(base: Vector2i, width: int) -> void:
	var x := base.x
	var y := base.y
	var half := width >> 1
	_poly([Vector2i(x - half, y + 3), Vector2i(x - half + 3, y - 6), Vector2i(x - 4, y - 12),
		Vector2i(x + half - 6, y - 12), Vector2i(x + half, y - 5), Vector2i(x + half, y + 4)], STONE_DARK)
	_poly([Vector2i(x - half + 3, y), Vector2i(x - half + 5, y - 6), Vector2i(x - 3, y - 10),
		Vector2i(x + half - 7, y - 10), Vector2i(x + half - 3, y - 4), Vector2i(x + 4, y)], STONE)
	_rect(x - 6, y - 8, 10, 2, STONE_LIGHT)
	_solid(Rect2i(x - half + 2, y - 6, width - 4, 10))


func _deadfall(origin: Vector2i) -> void:
	var x := origin.x
	var y := origin.y
	_rect(x, y + 3, 48, 9, Color("#435342"))
	_rect(x, y - 4, 47, 12, WOOD_DARK)
	_rect(x + 3, y - 2, 42, 7, Color("#6d5946"))
	_rect(x + 4, y - 2, 37, 2, Color("#80705a"))
	_rect(x + 42, y - 3, 5, 10, WOOD_LIGHT)
	_rect(x + 43, y - 1, 3, 6, WOOD)
	_solid(Rect2i(x, y - 4, 47, 12))


func _fence(x: int, y: int, width: int) -> void:
	_rect(x, y + 4, width, 4, Color("#465646"))
	_rect(x, y - 1, width, 3, WOOD_DARK)
	_rect(x, y - 7, width, 3, WOOD)
	_rect(x, y - 7, width, 1, WOOD_LIGHT)
	for post in range(x, x + width, 13):
		_rect(post, y - 10, 4, 16, WOOD_DARK)
		_rect(post + 1, y - 10, 2, 12, WOOD_LIGHT)
	_solid(Rect2i(x, y - 7, width, 11))


func _stone_wall(x: int, y: int, width: int) -> void:
	_rect(x, y, width, 13, STONE_DARK)
	_rect(x, y, width, 7, STONE)
	for block in range(x, x + width, 8):
		_rect(block + 1, y + 1, 6, 2, STONE_LIGHT)
		_rect(block, y + 6, 1, 6, STONE_DARK)
	_solid(Rect2i(x, y, width, 13))


func _lantern(x: int, y: int) -> void:
	_rect(x - 5, y + 1, 11, 3, Color("#4b5440"))
	_rect(x - 1, y - 25, 3, 29, WOOD_DARK)
	_rect(x - 1, y - 24, 2, 24, WOOD_LIGHT)
	_rect(x - 5, y - 29, 9, 11, WOOD_DARK)
	_rect(x - 3, y - 27, 5, 7, GOLD)
	_rect(x - 3, y - 27, 2, 3, Color("#fae2a3"))


func _sign(x: int, y: int) -> void:
	_rect(x - 1, y - 19, 3, 20, WOOD_DARK)
	_rect(x - 9, y - 20, 20, 8, WOOD_DARK)
	_rect(x - 8, y - 19, 16, 5, WOOD_LIGHT)
	_rect(x - 5, y - 17, 9, 1, Color("#d1aa78"))
	_rect(x + 5, y - 18, 2, 3, Color("#d1aa78"))


func _sprig(x: int, y: int, variant: int) -> void:
	_rect(x + 1, y - 2, 1, 5, Color("#7d8b5c"))
	_rect(x - 2, y, 2, 1, Color("#7d8b5c"))
	_rect(x + 2, y - 1, 2, 1, Color("#79855b"))
	if variant % 5 == 0:
		_rect(x, y - 3, 3, 2, Color("#d0b879"))
	elif variant % 7 == 0:
		_rect(x, y - 3, 3, 2, Color("#ba846c"))


func _solid(bounds: Rect2i) -> void:
	var collider := CollisionShape2D.new()
	var rectangle := RectangleShape2D.new()
	rectangle.size = Vector2(bounds.size)
	collider.shape = rectangle
	collider.position = Vector2(bounds.position) + rectangle.size * 0.5
	_solids.add_child(collider)


func _rect(x: int, y: int, width: int, height: int, color: Color) -> void:
	if width > 0 and height > 0:
		_paint.fill_rect(Rect2i(x, y, width, height), color)


func _poly(outline: Array[Vector2i], color: Color) -> void:
	# Rasterize each polygon once at the canvas's native pixel size.
	var top := outline[0].y
	var bottom := top
	for point in outline:
		top = mini(top, point.y)
		bottom = maxi(bottom, point.y)
	for y in range(maxi(0, top), mini(SIZE.y, bottom)):
		var intersections: Array[float] = []
		var scan_y := y + 0.5
		for index in range(outline.size()):
			var from := outline[index]
			var to := outline[(index + 1) % outline.size()]
			if (from.y > scan_y) != (to.y > scan_y):
				var fraction := (scan_y - from.y) / (to.y - from.y)
				intersections.append(lerpf(from.x, to.x, fraction))
		intersections.sort()
		for index in range(0, intersections.size() - 1, 2):
			var left := maxi(0, ceili(intersections[index]))
			var right := mini(SIZE.x, ceili(intersections[index + 1]))
			_rect(left, y, right - left, 1, color)
