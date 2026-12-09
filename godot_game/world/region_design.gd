extends "res://world/pixel_painter.gd"


const FRINGE := Color("#576c4c")
const VERGE := Color("#364639")
const VERGE_LIGHT := Color("#718165")
const RIVER := Color("#4b8183")
const RIVER_DEEP := Color("#407478")
const RIVER_FOAM := Color("#789f97")
const PALE_BLUE := Color("#64858d")
const BLUE_LIGHT := Color("#a5bfbd")
const WHEAT := Color("#ccaa65")

# The connecting roads share a profile and verge palette at their portals.
func paint_oak(wind_connection:=false) -> void:
	_groundwork(71246, Color("#647650"), Color("#61714c"), Color("#566849"))
	_paths_to_center()
	if wind_connection:
		_trail([Vector2i(700,0),Vector2i(700,55),Vector2i(850,82),Vector2i(850,307)],11,DIRT)
		_road_strip([Vector2i(700,0),Vector2i(700,32)],15)
	_road_strip([Vector2i(540, 307), Vector2i(557, 278), Vector2i(586, 244), Vector2i(586, 202)], 13)
	_road_strip([Vector2i(886, 302), Vector2i(899, 254), Vector2i(901, 215)], 11)
	_road_strip([Vector2i(787, 307), Vector2i(793, 364), Vector2i(837, 397), Vector2i(839, 448)], 9)
	_oak_center()
	_cottage(Vector2i(758, 186), Color("#ad644a"), Color("#d18d68"))
	_cottage(Vector2i(760, 380), Color("#a76849"), Color("#c99162"))
	_cottage(Vector2i(864, 168), Color("#925b48"), Color("#c0805b"))
	_cottage(Vector2i(925, 378), Color("#53827a"), Color("#8fab97"))
	_cottage(Vector2i(1022, 192), Color("#8f604e"), Color("#c08568"))
	_crop_plot(Vector2i(988, 459), Vector2i(151, 70), Color("#c29958"))
	_forge(Vector2i(959, 222))
	_store_yard(Vector2i(1098, 238))
	_fill_grove([Vector2i(59, 122), Vector2i(115, 105), Vector2i(169, 139), Vector2i(230, 125),
		Vector2i(339, 101), Vector2i(758, 145), Vector2i(978, 157), Vector2i(1110, 187),
		Vector2i(1212, 184), Vector2i(1279, 236), Vector2i(1414, 239), Vector2i(1471, 196),
		Vector2i(46, 457), Vector2i(315, 504), Vector2i(464, 502), Vector2i(621, 470),
		Vector2i(727, 457), Vector2i(872, 476), Vector2i(1175, 443), Vector2i(1270, 400),
		Vector2i(1428, 374)], false)
	_fence(735, 226, 48)
	_fence(1141, 265, 74)
	_fence(997, 353, 91)
	_lantern(852, 273)
	_lantern(1010, 333)
	_sign(1352, 326)
	_edges(Vector2i(700 if wind_connection else -1, -1), Vector2i(-1, 306))


func paint_forest() -> void:
	_groundwork(64068, Color("#485d43"), Color("#4a6048"), Color("#405740"))
	_poly([Vector2i(423, 389), Vector2i(460, 361), Vector2i(563, 366), Vector2i(587, 405),
		Vector2i(562, 476), Vector2i(484, 498), Vector2i(434, 463)], Color("#5e6c4e"))
	_poly([Vector2i(1057, 134), Vector2i(1151, 91), Vector2i(1237, 110), Vector2i(1275, 193),
		Vector2i(1222, 223), Vector2i(1078, 232), Vector2i(1038, 190)], Color("#627350"))
	_road_strip([Vector2i(500, 306), Vector2i(500, 576)], 15)
	_road_strip([Vector2i(900, 306), Vector2i(900, 0)], 15)
	_road_strip([Vector2i(1130, 306), Vector2i(1130, 260), Vector2i(1130, 211), Vector2i(1130, 188)], 10)
	_road_strip([Vector2i(188, 306), Vector2i(208, 255), Vector2i(278, 199), Vector2i(321, 196)], 7)
	_road_strip([Vector2i(1249, 306), Vector2i(1284, 352), Vector2i(1320, 408), Vector2i(1315, 445)], 7)

	var west_bank: Array[Vector2i] = [Vector2i(657, 0), Vector2i(690, 61), Vector2i(728, 131),
		Vector2i(688, 197), Vector2i(705, 245), Vector2i(720, 285),
		Vector2i(755, 327), Vector2i(747, 381), Vector2i(705, 434),
		Vector2i(713, 499), Vector2i(753, 576)]
	var east_bank: Array[Vector2i] = [Vector2i(755, 0), Vector2i(786, 61), Vector2i(817, 131),
		Vector2i(782, 197), Vector2i(798, 245), Vector2i(816, 285),
		Vector2i(851, 327), Vector2i(838, 381), Vector2i(797, 434),
		Vector2i(807, 499), Vector2i(854, 576)]
	_waterway(west_bank, east_bank)
	_bridge(672, 880)
	_ruins(Vector2i(500, 430))
	_spring(Vector2i(1167, 149))

	_fill_grove([Vector2i(74, 202), Vector2i(126, 170), Vector2i(146, 234),
		Vector2i(219, 154), Vector2i(272, 133), Vector2i(326, 157), Vector2i(355, 205),
		Vector2i(401, 235), Vector2i(424, 164), Vector2i(463, 198), Vector2i(496, 118),
		Vector2i(536, 226), Vector2i(568, 173), Vector2i(625, 250), Vector2i(647, 128),
		Vector2i(877, 182), Vector2i(920, 231), Vector2i(949, 142), Vector2i(987, 204),
		Vector2i(1025, 167), Vector2i(1046, 125), Vector2i(1242, 105), Vector2i(1277, 172),
		Vector2i(1329, 233), Vector2i(1359, 186), Vector2i(1405, 222), Vector2i(1474, 171),
		Vector2i(77, 399), Vector2i(127, 432), Vector2i(173, 376), Vector2i(210, 424),
		Vector2i(274, 392), Vector2i(318, 453), Vector2i(379, 394), Vector2i(414, 465),
		Vector2i(554, 507), Vector2i(610, 454), Vector2i(655, 368), Vector2i(675, 508),
		Vector2i(891, 428), Vector2i(896, 372), Vector2i(930, 468), Vector2i(956, 397),
		Vector2i(999, 425), Vector2i(1036, 374), Vector2i(1092, 442), Vector2i(1169, 406),
		Vector2i(1217, 469), Vector2i(1246, 392), Vector2i(1368, 392),
		Vector2i(1413, 428), Vector2i(1478, 379)], true)
	for x in range(71, 1490, 42):
		if x < 610 or x > 900:
			if absi(x - 900) > 30:
				_tree(Vector2i(x, _rng.randi_range(48, 87)), true)
			if absi(x + 7 - 500) > 30:
				_tree(Vector2i(x + 7, _rng.randi_range(509, 551)), true)

	for position in [Vector2i(358, 267), Vector2i(419, 356), Vector2i(551, 260),
		Vector2i(953, 345), Vector2i(998, 269), Vector2i(1168, 352), Vector2i(1371, 262)]:
		_boulder(position, 26)
	_deadfall(Vector2i(243, 230))
	_deadfall(Vector2i(1283, 451))
	_sign(480, 326)
	_sign(1107, 280)
	_lantern(672, 274)
	_lantern(876, 337)
	_edges(Vector2i(900, 500), Vector2i(306, -1))


func paint_willow(wind_connection:=false) -> void:
	_groundwork(82842, Color("#748457"), Color("#6b805a"), Color("#788355"))
	_paths_to_center()
	_road_strip([Vector2i(540, 307), Vector2i(557, 278), Vector2i(586, 244), Vector2i(586, 204)], 13)
	_road_strip([Vector2i(900, 307), Vector2i(900, 355), Vector2i(900, 403), Vector2i(900, 576)], 15)
	_road_strip([Vector2i(1086, 307), Vector2i(1104, 361), Vector2i(1123, 411), Vector2i(1123, 477)], 11)
	_road_strip([Vector2i(760, 306), Vector2i(761, 252), Vector2i(773, 214)], 9)
	_road_strip([Vector2i(1325, 306), Vector2i(1325, 525)], 8)
	_cottage(Vector2i(118, 376), PALE_BLUE, BLUE_LIGHT)
	_cottage(Vector2i(225, 378), Color("#7e9695"), BLUE_LIGHT)
	_cottage(Vector2i(420, 379), PALE_BLUE, BLUE_LIGHT)
	_cottage(Vector2i(94, 181), Color("#7e9695"), BLUE_LIGHT)
	_cottage(Vector2i(396, 156), Color("#719394"), BLUE_LIGHT)
	_cottage(Vector2i(733, 166), PALE_BLUE, BLUE_LIGHT)
	_cottage(Vector2i(777, 385), Color("#778d87"), BLUE_LIGHT)
	_cottage(Vector2i(886, 180), Color("#75939b"), BLUE_LIGHT)
	_cottage(Vector2i(1005, 169), Color("#94aba0"), BLUE_LIGHT)
	_cottage(Vector2i(1186, 185), PALE_BLUE, BLUE_LIGHT)
	_stall(Vector2i(319, 215), PALE_BLUE, Color("#f0e1b5"), true)
	_stall(Vector2i(420, 235), Color("#839987"), Color("#dfcb86"), false)
	_crop_plot(Vector2i(193, 185), Vector2i(70, 53), WHEAT)
	_crop_plot(Vector2i(933, 381), Vector2i(151, 64), WHEAT)
	_crop_plot(Vector2i(933, 455), Vector2i(151, 66), Color("#b89f66"))
	_crop_plot(Vector2i(1168, 381), Vector2i(144, 64), Color("#c6a864"))
	_crop_plot(Vector2i(1338, 385), Vector2i(124, 79), WHEAT)
	_well(Vector2i(350, 373))
	_lumberyard(Vector2i(585, 195))
	_irrigation(Vector2i(1216, 514), 1325)
	_watermill(Vector2i(1154, 468))
	_watermill(Vector2i(1426, 479))
	_willow(Vector2i(1261, 536))
	_willow(Vector2i(1367, 554))
	_willow(Vector2i(1397, 539))
	_willow(Vector2i(1328, 201))

	_fill_grove([Vector2i(62, 227), Vector2i(269, 156), Vector2i(307, 151), Vector2i(345, 167),
		Vector2i(454, 165), Vector2i(695, 173), Vector2i(823, 215), Vector2i(951, 160),
		Vector2i(1090, 188), Vector2i(1283, 220), Vector2i(1364, 182), Vector2i(1480, 213),
		Vector2i(79, 386), Vector2i(119, 479), Vector2i(290, 487), Vector2i(389, 464),
		Vector2i(568, 418), Vector2i(695, 411), Vector2i(742, 458), Vector2i(832, 503)], false)
	_fence(29, 260, 56)
	_fence(700, 346, 66)
	_fence(805, 263, 71)
	_fence(1011, 252, 75)
	_fence(1348, 347, 93)
	_lantern(285, 252)
	_lantern(372, 325)
	_lantern(635, 258)
	_lantern(1124, 348)
	_sign(902, 327)
	_sign(520, 264)
	_edges(Vector2i(-1, 900), Vector2i(306 if wind_connection else -1, -1))


func paint_hollow() -> void:
	_groundwork(44102, Color("#596451"), Color("#565a4c"), Color("#455949"), false)
	_poly([Vector2i(0, 73), Vector2i(258, 102), Vector2i(385, 60), Vector2i(485, 126),
		Vector2i(412, 290), Vector2i(201, 331), Vector2i(0, 280)], Color("#646957"))
	_poly([Vector2i(543, 400), Vector2i(713, 349), Vector2i(911, 368), Vector2i(1065, 434),
		Vector2i(1039, 561), Vector2i(656, 567)], Color("#5b6b53"))
	_trail([Vector2i(500, 0), Vector2i(500, 108), Vector2i(454, 164), Vector2i(538, 232),
		Vector2i(614, 300), Vector2i(776, 332), Vector2i(930, 306), Vector2i(1120, 306)], 13, Color("#9c9071"))
	# The straight trail segment matches the forest portal on the other side.
	_road_strip([Vector2i(500, 0), Vector2i(500, 38)], 15)
	_trail([Vector2i(454, 164), Vector2i(329, 177), Vector2i(239, 247), Vector2i(210, 255), Vector2i(160, 246)],
		7, Color("#858266"))
	_trail([Vector2i(538, 232), Vector2i(494, 317), Vector2i(409, 346), Vector2i(343, 354), Vector2i(343, 392)],
		7, Color("#8b8265"))
	_trail([Vector2i(776, 332), Vector2i(821, 374)], 7, Color("#87846a"))
	_trail([Vector2i(1120, 306), Vector2i(1198, 361), Vector2i(1330, 411)], 7, Color("#828065"))
	_trail([Vector2i(1120, 306), Vector2i(1120, 260)], 12, Color("#a09379"))
	_lookout(Vector2i(160, 246))
	_ruins(Vector2i(343, 392))
	_hollow_pool(Vector2i(842, 429))
	_cave()
	_fill_grove([Vector2i(66, 175), Vector2i(79, 299), Vector2i(115, 387), Vector2i(168, 305),
		Vector2i(228, 168), Vector2i(256, 351), Vector2i(292, 260), Vector2i(326, 305),
		Vector2i(388, 218), Vector2i(402, 94), Vector2i(431, 281), Vector2i(452, 398),
		Vector2i(477, 471), Vector2i(511, 517), Vector2i(555, 142), Vector2i(566, 369),
		Vector2i(612, 214), Vector2i(640, 336), Vector2i(704, 238), Vector2i(751, 201),
		Vector2i(802, 257), Vector2i(852, 205), Vector2i(866, 270), Vector2i(921, 385),
		Vector2i(957, 421), Vector2i(1028, 360), Vector2i(1082, 438), Vector2i(1161, 450),
		Vector2i(1227, 482), Vector2i(1324, 481), Vector2i(1371, 352), Vector2i(1442, 404),
		Vector2i(1487, 334), Vector2i(1477, 480)], true)
	for pos in [Vector2i(130, 122), Vector2i(292, 126), Vector2i(321, 468), Vector2i(401, 448),
		Vector2i(478, 222), Vector2i(560, 522), Vector2i(688, 384), Vector2i(923, 518),
		Vector2i(1276, 438), Vector2i(1398, 458), Vector2i(1466, 417)]:
		_boulder(pos, 31)
	_deadfall(Vector2i(197, 409))
	_deadfall(Vector2i(1021, 475))
	_sign(1154, 304)
	_edges(Vector2i(500, -1), Vector2i(-1, -1))


func _trail(points: Array[Vector2i], width: int, color: Color) -> void:
	var line := PackedVector2Array(points)
	_stroke_trail(line, width + 2, color.darkened(0.25))
	_stroke_trail(line, width, color)


func _stroke_trail(line: PackedVector2Array, width: int, color: Color) -> void:
	var outlines := Geometry2D.offset_polyline(line, width, Geometry2D.JOIN_ROUND, Geometry2D.END_ROUND)
	for outline in outlines:
		var pixels: Array[Vector2i] = []
		for point in outline:
			pixels.append(Vector2i(point.round()))
		_poly(pixels, color)


func _lookout(point: Vector2i) -> void:
	var x := point.x
	var y := point.y
	_poly([Vector2i(x - 61, y - 28), Vector2i(x - 43, y - 51), Vector2i(x + 30, y - 56),
		Vector2i(x + 62, y - 45), Vector2i(x + 60, y - 17), Vector2i(x - 41, y - 12)], STONE_DARK)
	_poly([Vector2i(x - 53, y - 31), Vector2i(x - 40, y - 48), Vector2i(x + 28, y - 53),
		Vector2i(x + 54, y - 43), Vector2i(x + 50, y - 24), Vector2i(x - 40, y - 19)], STONE)
	_stone_wall(x - 43, y - 49, 87)
	_stone_wall(x - 56, y - 19, 35)
	_stone_wall(x + 23, y - 19, 35)
	_boulder(point + Vector2i(-40, -9), 20)
	_boulder(point + Vector2i(45, -7), 20)


func _hollow_pool(point: Vector2i) -> void:
	var x := point.x
	var y := point.y
	var shore: Array[Vector2i] = [
		Vector2i(x - 87, y - 14), Vector2i(x - 62, y - 38), Vector2i(x - 18, y - 42),
		Vector2i(x + 38, y - 34), Vector2i(x + 73, y - 6), Vector2i(x + 70, y + 28),
		Vector2i(x + 28, y + 48), Vector2i(x - 31, y + 46), Vector2i(x - 73, y + 24),
	]
	_poly(shore, RIVER)
	polygon_solids.append(PackedVector2Array(shore))
	_poly([Vector2i(x - 73, y - 11), Vector2i(x - 57, y - 31), Vector2i(x - 17, y - 35),
		Vector2i(x + 33, y - 26), Vector2i(x + 64, y - 2), Vector2i(x + 58, y + 24),
		Vector2i(x + 26, y + 38), Vector2i(x - 29, y + 39), Vector2i(x - 62, y + 19)],
		Color("#3d6d70"))
	for index in range(54):
		var ripple_x := x + _rng.randi_range(-74, 62)
		var ripple_y := y + _rng.randi_range(-33, 37)
		if _paint.get_pixel(ripple_x, ripple_y).is_equal_approx(Color("#3d6d70")):
			_rect(ripple_x, ripple_y, _rng.randi_range(3, 10), 1, RIVER_FOAM.darkened(0.17))
	for offset in [Vector2i(-76, -2), Vector2i(-47, 31), Vector2i(38, 39), Vector2i(69, 21)]:
		_boulder(point + offset, 25)


func _cave() -> void:
	var rock: Array[Vector2i] = [
		Vector2i(885, 181), Vector2i(917, 112), Vector2i(953, 80), Vector2i(1018, 53),
		Vector2i(1156, 48), Vector2i(1240, 68), Vector2i(1390, 54), Vector2i(1449, 73),
		Vector2i(1485, 119), Vector2i(1470, 232), Vector2i(1427, 278), Vector2i(1196, 287),
		Vector2i(1090, 285), Vector2i(974, 284), Vector2i(917, 249),
	]
	var hollow: Array[Vector2i] = [
		Vector2i(1005, 184), Vector2i(1024, 155), Vector2i(1062, 120), Vector2i(1201, 106),
		Vector2i(1284, 128), Vector2i(1385, 128), Vector2i(1405, 150), Vector2i(1398, 201),
		Vector2i(1370, 225), Vector2i(1293, 231), Vector2i(1220, 225), Vector2i(1184, 242),
		Vector2i(1142, 258), Vector2i(1142, 289), Vector2i(1098, 289), Vector2i(1098, 257),
		Vector2i(1050, 242), Vector2i(1012, 223),
	]
	_poly(rock, Color("#4c4e4b"))
	_poly([Vector2i(904, 174), Vector2i(954, 88), Vector2i(1025, 60), Vector2i(1155, 56),
		Vector2i(1240, 78), Vector2i(1390, 62), Vector2i(1444, 84), Vector2i(1472, 121),
		Vector2i(1457, 225), Vector2i(1419, 269), Vector2i(1195, 277), Vector2i(1090, 275),
		Vector2i(982, 276), Vector2i(925, 239)], Color("#696760"))
	_poly([Vector2i(965, 95), Vector2i(1029, 65), Vector2i(1153, 58), Vector2i(1229, 78),
		Vector2i(1170, 81), Vector2i(1110, 87), Vector2i(1021, 104), Vector2i(975, 113)],
		Color("#8b8675"))
	_poly([Vector2i(1244, 79), Vector2i(1392, 66), Vector2i(1438, 87), Vector2i(1435, 96),
		Vector2i(1394, 87), Vector2i(1303, 95)], Color("#7b776b"))
	for wall in Geometry2D.clip_polygons(PackedVector2Array(rock), PackedVector2Array(hollow)):
		polygon_solids.append(wall)
	_poly(hollow, Color("#2c3037"))
	_poly([Vector2i(1032, 181), Vector2i(1074, 134), Vector2i(1200, 119), Vector2i(1287, 143),
		Vector2i(1378, 141), Vector2i(1391, 152), Vector2i(1386, 197), Vector2i(1362, 213),
		Vector2i(1285, 218), Vector2i(1215, 212), Vector2i(1179, 231), Vector2i(1127, 251),
		Vector2i(1075, 235), Vector2i(1044, 212)], Color("#3c4346"))
	_trail([Vector2i(1120, 286), Vector2i(1120, 220), Vector2i(1160, 135)],
		9, Color("#515458"))
	for index in range(260):
		var x := _rng.randi_range(904, 1468)
		var y := _rng.randi_range(72, 266)
		var tone := _paint.get_pixel(x, y)
		if tone.is_equal_approx(Color("#696760")) or tone.is_equal_approx(Color("#3c4346")):
			_rect(x, y, _rng.randi_range(2, 8), 1, tone.lightened(0.1))
	for pos in [Vector2i(1061, 176), Vector2i(1212, 175), Vector2i(1304, 154), Vector2i(1352, 199)]:
		_cave_crystal(pos)
	_boulder(Vector2i(1061, 229), 26)
	_boulder(Vector2i(1232, 194), 31)
	_boulder(Vector2i(1340, 145), 26)
	_rect(1093, 264, 5, 17, Color("#908779"))
	_rect(1142, 264, 5, 17, Color("#908779"))
	_lantern(1090, 288)
	_lantern(1150, 288)
	_rock_facade(rock)


func _rock_facade(outline: Array[Vector2i]) -> void:
	# Replace the old exposed recess visually. Keeping its original generation
	# above preserves collider/resource positions and the RNG stream of the grove.
	_poly(outline, STONE_DARK)
	_poly([Vector2i(885,181),Vector2i(917,112),Vector2i(953,80),Vector2i(1018,53),
		Vector2i(1156,48),Vector2i(1125,138),Vector2i(1095,256),Vector2i(1090,285),
		Vector2i(974,284),Vector2i(917,249)],STONE)
	_poly([Vector2i(1156,48),Vector2i(1240,68),Vector2i(1390,54),Vector2i(1449,73),
		Vector2i(1485,119),Vector2i(1470,232),Vector2i(1427,278),Vector2i(1196,287),
		Vector2i(1090,285),Vector2i(1095,256),Vector2i(1125,138)],Color("#62695f"))
	_poly([Vector2i(953,80),Vector2i(1018,53),Vector2i(1156,48),Vector2i(1240,68),
		Vector2i(1390,54),Vector2i(1449,73),Vector2i(1455,89),Vector2i(1395,80),
		Vector2i(1240,90),Vector2i(1155,76),Vector2i(1025,75),Vector2i(970,100)],STONE_LIGHT)
	_poly([Vector2i(1125,138),Vector2i(1155,76),Vector2i(1240,90),Vector2i(1285,220),
		Vector2i(1196,287),Vector2i(1095,285)],Color("#727766"))
	_poly([Vector2i(1240,90),Vector2i(1395,80),Vector2i(1455,100),Vector2i(1458,211),
		Vector2i(1410,260),Vector2i(1285,270),Vector2i(1285,220)],Color("#555f56"))
	# Broad strata and chips rather than another opening or a walkable trail.
	for seam in [[Vector2i(931,164),Vector2i(1014,141),Vector2i(1076,153)],
		[Vector2i(951,224),Vector2i(1028,235),Vector2i(1082,223)],
		[Vector2i(1182,161),Vector2i(1229,181),Vector2i(1255,173)],
		[Vector2i(1317,147),Vector2i(1384,132),Vector2i(1430,143)],
		[Vector2i(1312,229),Vector2i(1382,238),Vector2i(1444,214)]]:
		_poly([seam[0],seam[1],seam[2],seam[2]+Vector2i(-3,3),
			seam[1]+Vector2i(0,3),seam[0]+Vector2i(2,3)],STONE_DARK)
	# Use an isolated seed so these familiar small stone flecks cannot shift
	# the placement/appearance of the grove painted after this formation.
	var chips := RandomNumberGenerator.new()
	chips.seed = 71404
	for i in 700:
		var point := Vector2i(chips.randi_range(904,1468),chips.randi_range(72,266))
		if Geometry2D.is_point_in_polygon(Vector2(point),PackedVector2Array(outline)):
			var color := _paint.get_pixelv(point)
			_rect(point.x,point.y,chips.randi_range(2,5),1,color.lightened(0.06) if i%3 == 0 else color.darkened(0.06))
	# Only the current gate has a shallow dark inset in the otherwise solid face.
	_rect(1098,257,44,32,Color("#62695f"))
	_poly([Vector2i(1098,289),Vector2i(1098,263),Vector2i(1106,254),
		Vector2i(1134,254),Vector2i(1142,263),Vector2i(1142,289)],Color("#252b30"))
	_lantern(1090,288)
	_lantern(1150,288)


func _cave_crystal(point: Vector2i) -> void:
	var x := point.x
	var y := point.y
	_rect(x - 5, y, 18, 3, Color("#273839"))
	_poly([Vector2i(x, y + 1), Vector2i(x - 1, y - 7), Vector2i(x + 3, y - 12),
		Vector2i(x + 6, y - 6), Vector2i(x + 7, y + 1)], Color("#678a86"))
	_poly([Vector2i(x + 5, y), Vector2i(x + 7, y - 8), Vector2i(x + 11, y - 10),
		Vector2i(x + 12, y - 5), Vector2i(x + 10, y + 1)], Color("#a9beb0"))
	_rect(x + 3, y - 8, 2, 5, Color("#a3c3ac"))

func _groundwork(seed_value: int, surface: Color, high: Color, low: Color, trunk_road := true) -> void:
	begin(seed_value, surface)
	_poly([Vector2i(0, 45), Vector2i(241, 62), Vector2i(436, 26), Vector2i(621, 67),
		Vector2i(871, 35), Vector2i(1072, 76), Vector2i(1536, 102), Vector2i(1536, 216),
		Vector2i(1270, 181), Vector2i(1047, 246), Vector2i(821, 191), Vector2i(640, 237),
		Vector2i(339, 176), Vector2i(184, 209), Vector2i(0, 172)], high)
	_poly([Vector2i(0, 439), Vector2i(281, 485), Vector2i(453, 447), Vector2i(648, 499),
		Vector2i(801, 452), Vector2i(1016, 492), Vector2i(1289, 443), Vector2i(1536, 475),
		Vector2i(1536, 576), Vector2i(0, 576)], low)
	for x in range(0, 64, 4):
		var weight := 1.0 - x / 64.0
		for y in range(0, SIZE.y, 8):
			_rect(x, y, 4, 8, _paint.get_pixel(x, y).lerp(FRINGE, weight))
			var east := SIZE.x - x - 4
			_rect(east, y, 4, 8, _paint.get_pixel(east, y).lerp(FRINGE, weight))
	for particle in range(1950):
		var x := _rng.randi_range(16, SIZE.x - 20)
		var y := _rng.randi_range(10, SIZE.y - 11)
		var existing := _paint.get_pixel(x, y)
		var tint := existing.lightened(0.09) if particle % 3 == 0 else existing.darkened(0.1)
		_rect(x, y, _rng.randi_range(2, 7), 1, tint)
		if particle % 4 == 0:
			_rect(x + 2, y - 2, 1, 2, tint)
		if particle % 18 == 0:
			_sprig(x, y, particle)
	if not trunk_road:
		return
	_road_strip([Vector2i(0, 306), Vector2i(64, 306), Vector2i(196, 300), Vector2i(340, 305),
		Vector2i(560, 306), Vector2i(715, 302), Vector2i(994, 312), Vector2i(1216, 302),
		Vector2i(1472, 306), Vector2i(1536, 306)], 31)
	for fleck in range(410):
		var x := _rng.randi_range(33, SIZE.x - 38)
		var y := _rng.randi_range(276, 338)
		if _paint.get_pixel(x, y).is_equal_approx(DIRT_LIGHT):
			var tone := DIRT_LIGHT.lightened(0.06) if fleck % 4 == 0 else DIRT_LIGHT.darkened(0.08)
			_rect(x, y, _rng.randi_range(2, 5), 1, tone)


func _oak_center() -> void:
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


func _market_square() -> void:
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


func _paths_to_center() -> void:
	_market_square()
	_road_strip([Vector2i(177, 306), Vector2i(179, 350), Vector2i(204, 366), Vector2i(207, 448)], 8)
	_road_strip([Vector2i(263, 309), Vector2i(265, 352), Vector2i(313, 368), Vector2i(315, 454)], 8)
	_road_strip([Vector2i(461, 309), Vector2i(460, 351), Vector2i(517, 367), Vector2i(518, 452)], 8)


func _fill_grove(positions: Array[Vector2i], pine: bool) -> void:
	for position in positions:
		_tree(position, pine)


func _crop_plot(start: Vector2i, extent: Vector2i, crop: Color) -> void:
	_rect(start.x, start.y, extent.x, extent.y, Color("#75654b"))
	_rect(start.x + 2, start.y + 2, extent.x - 4, extent.y - 4, Color("#544b3a"))
	for row_y in range(start.y + 6, start.y + extent.y - 6, 9):
		_rect(start.x + 4, row_y, extent.x - 8, 6, Color("#866e4e"))
		for stalk_x in range(start.x + 8, start.x + extent.x - 4, 6):
			var top := row_y - _rng.randi_range(0, 2)
			_rect(stalk_x, top, 1, 5, Color("#98914c"))
			_rect(stalk_x - 1, top, 3, 2, crop)
			_rect(stalk_x, top - 1, 2, 1, crop.lightened(0.2))
	_fence(start.x, start.y + extent.y, extent.x)


func _forge(spot: Vector2i) -> void:
	var x := spot.x
	var y := spot.y
	_rect(x - 15, y + 9, 68, 11, Color("#4c5d44"))
	_rect(x - 12, y - 22, 63, 35, STONE_DARK)
	_rect(x - 10, y - 22, 59, 9, Color("#736150"))
	_rect(x - 5, y - 37, 19, 35, STONE_DARK)
	_rect(x - 3, y - 34, 16, 28, STONE)
	_rect(x - 8, y - 39, 24, 5, STONE_LIGHT)
	_rect(x - 6, y - 14, 25, 18, WOOD_DARK)
	_rect(x - 2, y - 11, 17, 12, Color("#c76c45"))
	_rect(x + 1, y - 8, 11, 8, Color("#f5b266"))
	_rect(x + 25, y + 1, 26, 4, Color("#a1a497"))
	_rect(x + 32, y + 4, 12, 9, Color("#6b716a"))
	_solid(Rect2i(x - 12, y - 22, 63, 35))


func _store_yard(spot: Vector2i) -> void:
	for offset in [Vector2i(0, 0), Vector2i(15, 1), Vector2i(28, 9), Vector2i(-4, 12)]:
		var x: int = spot.x + offset.x
		var y: int = spot.y + offset.y
		_rect(x, y, 14, 13, WOOD_DARK)
		_rect(x + 2, y + 2, 10, 9, WOOD_LIGHT)
		_rect(x + 2, y + 6, 10, 1, WOOD)
	_solid(Rect2i(spot.x - 4, spot.y, 44, 25))


func _lumberyard(position: Vector2i) -> void:
	_cottage(position + Vector2i(-38, -51), PALE_BLUE, BLUE_LIGHT)
	_rect(position.x - 34, position.y + 10, 76, 8, STONE_DARK)
	_rect(position.x - 33, position.y + 10, 74, 4, STONE_LIGHT)
	_store_yard(position + Vector2i(58, 5))
	for item in range(3):
		_deadfall(position + Vector2i(48 + item * 4, -52 + item * 12))
	_lantern(position.x - 45, position.y + 13)


func _waterway(west: Array[Vector2i], east: Array[Vector2i]) -> void:
	var outline := _span(west, east)
	_poly(outline, RIVER)
	var inner_west: Array[Vector2i] = []
	var inner_east: Array[Vector2i] = []
	for index in range(west.size()):
		inner_west.append(west[index] + Vector2i(12, 0))
		inner_east.append(east[index] - Vector2i(10, 0))
	_poly(_span(inner_west, inner_east), RIVER_DEEP)
	for index in range(440):
		var x := _rng.randi_range(650, 855)
		var y := _rng.randi_range(10, SIZE.y - 13)
		var beneath := _paint.get_pixel(x, y)
		if beneath.is_equal_approx(RIVER) or beneath.is_equal_approx(RIVER_DEEP):
			var tint := RIVER_FOAM if index % 5 == 0 else Color("#56898a")
			_rect(x, y, _rng.randi_range(2, 8), 1, tint)
			if index % 7 == 0:
				_rect(x + 2, y + 2, 5, 1, tint)
	polygon_solids.append(PackedVector2Array(_span(west.slice(0, 6), east.slice(0, 6))))
	polygon_solids.append(PackedVector2Array(_span(west.slice(6), east.slice(6))))


func _span(west: Array[Vector2i], east: Array[Vector2i]) -> Array[Vector2i]:
	var outline := west.duplicate()
	for index in range(east.size() - 1, -1, -1):
		outline.append(east[index])
	return outline


func _bridge(left: int, right: int) -> void:
	var width := right - left
	_rect(left - 4, 273, width + 8, 68, Color("#5d594a"))
	_rect(left, 279, width, 54, WOOD)
	for x in range(left, right, 9):
		_rect(x + 1, 284, mini(7, right - x - 1), 44, WOOD_LIGHT)
		_rect(x + 3, 289, 3, 2, Color("#bb9166"))
		_rect(x + 2, 320, 5, 2, Color("#90684c"))
	for y in [278, 327]:
		_rect(left, y, width, 6, WOOD_DARK)
		_rect(left, y, width, 2, Color("#bb9166"))
		_solid(Rect2i(left, y, width, 6))
		for x in range(left + 5, right - 1, 24):
			_rect(x - 1, y - 5, 6, 13, WOOD_DARK)
			_rect(x, y - 6, 4, 4, STONE_LIGHT)
	_stone_wall(left - 13, 273, 14)
	_stone_wall(right - 1, 327, 14)


func _ruins(center: Vector2i) -> void:
	var x := center.x
	var y := center.y
	_poly([Vector2i(x - 52, y - 11), Vector2i(x - 32, y - 24), Vector2i(x + 34, y - 22),
		Vector2i(x + 55, y - 2), Vector2i(x + 43, y + 25), Vector2i(x - 33, y + 23)], STONE_DARK)
	_poly([Vector2i(x - 47, y - 8), Vector2i(x - 30, y - 20), Vector2i(x + 32, y - 19),
		Vector2i(x + 49, y - 1), Vector2i(x + 39, y + 20), Vector2i(x - 28, y + 19)], STONE)
	for dx in range(-27, 29, 9):
		_rect(x + dx, y + 4, 6, 5, STONE_LIGHT)
		_rect(x + dx, y - 8, 6, 5, STONE_LIGHT)
	_stone_wall(x - 53, y - 24, 25)
	_stone_wall(x + 27, y - 22, 26)
	_boulder(Vector2i(x - 42, y + 15), 19)
	_boulder(Vector2i(x + 45, y + 14), 21)


func _spring(origin: Vector2i) -> void:
	var x := origin.x
	var y := origin.y
	var outline: Array[Vector2i] = [Vector2i(x - 53, y - 16), Vector2i(x - 39, y - 33),
		Vector2i(x + 29, y - 33), Vector2i(x + 51, y - 17), Vector2i(x + 52, y + 12),
		Vector2i(x + 23, y + 24), Vector2i(x - 32, y + 25), Vector2i(x - 54, y + 8)]
	_poly(outline, RIVER)
	polygon_solids.append(PackedVector2Array(outline))
	_rect(x - 33, y - 22, 62, 25, RIVER_DEEP)
	for row in range(-17, 17, 6):
		_rect(x - 31 + _rng.randi_range(0, 10), y + row, 18, 1, RIVER_FOAM)
		_rect(x + 10 + _rng.randi_range(0, 8), y + row + 1, 15, 1, RIVER_FOAM)
	_boulder(Vector2i(x - 44, y - 15), 18)
	_boulder(Vector2i(x + 42, y + 12), 21)
	_boulder(Vector2i(x + 49, y - 10), 17)
	_stone_wall(x - 17, y + 21, 35)


func _irrigation(origin: Vector2i, bridge_center: int) -> void:
	var inlet_north := origin + Vector2i(0, 9)
	var bend_north := origin + Vector2i(49, -23)
	var outlet_north := Vector2i(SIZE.x, origin.y - 26)
	var outlet_south := Vector2i(SIZE.x, origin.y - 8)
	var bend_south := origin + Vector2i(61, -6)
	var inlet_south := origin + Vector2i(5, 25)
	var outline: Array[Vector2i] = [
		inlet_north, bend_north, outlet_north, outlet_south, bend_south, inlet_south,
	]
	_poly(outline, RIVER)
	_rect(origin.x + 78, origin.y - 19, SIZE.x - origin.x - 78, 2, RIVER_FOAM)

	var left := bridge_center - 12
	var right := bridge_center + 12
	# Clip each bank at the edge of the deck so the path stays open over the canal.
	polygon_solids.append(PackedVector2Array([
		inlet_north, bend_north, _bank_at(left, bend_north, outlet_north),
		_bank_at(left, bend_south, outlet_south), bend_south, inlet_south,
	]))
	polygon_solids.append(PackedVector2Array([
		_bank_at(right, bend_north, outlet_north), outlet_north,
		outlet_south, _bank_at(right, bend_south, outlet_south),
	]))
	_canal_bridge(left, right, origin.y - 33)


func _bank_at(x: int, start: Vector2i, end: Vector2i) -> Vector2:
	var fraction := float(x - start.x) / (end.x - start.x)
	return Vector2(x, lerpf(start.y, end.y, fraction))


func _canal_bridge(left: int, right: int, top: int) -> void:
	var length := 39
	_rect(left - 2, top - 1, right - left + 4, length + 2, WOOD_DARK)
	_rect(left, top, right - left, length, WOOD)
	for y in range(top + 1, top + length, 5):
		_rect(left + 2, y, right - left - 4, 4, WOOD_LIGHT)
		_rect(left + 5, y + 1, 6, 1, Color("#bc936b"))
	for rail_x in [left - 1, right - 2]:
		_rect(rail_x, top, 3, length, WOOD_DARK)
		_rect(rail_x, top, 1, length, WOOD_LIGHT)
		_solid(Rect2i(rail_x, top, 3, length))
		for post_y in [top, top + length - 4]:
			_rect(rail_x - 1, post_y, 5, 4, STONE_LIGHT)


func _willow(base: Vector2i) -> void:
	var x := base.x
	var y := base.y
	_rect(x - 21, y - 2, 44, 7, Color("#566b50"))
	_rect(x - 4, y - 35, 8, 39, WOOD_DARK)
	_rect(x - 3, y - 26, 3, 28, WOOD_LIGHT)
	_poly([Vector2i(x - 27, y - 11), Vector2i(x - 25, y - 33), Vector2i(x - 14, y - 47),
		Vector2i(x + 11, y - 49), Vector2i(x + 25, y - 38), Vector2i(x + 31, y - 16),
		Vector2i(x + 19, y - 19), Vector2i(x + 12, y - 24), Vector2i(x - 9, y - 23),
		Vector2i(x - 17, y - 15)], Color("#4a6554"))
	_poly([Vector2i(x - 22, y - 26), Vector2i(x - 13, y - 43), Vector2i(x + 7, y - 46),
		Vector2i(x + 21, y - 34), Vector2i(x + 23, y - 26), Vector2i(x + 8, y - 31),
		Vector2i(x - 12, y - 29)], Color("#789273"))
	for branch in range(-19, 22, 5):
		var drop := 7 + absi(branch) / 3.0
		_rect(x + branch, y - 32, 1, roundi(drop), Color("#91a179"))
	_solid(Rect2i(x - 4, y - 11, 8, 16))


func _watermill(spot: Vector2i) -> void:
	var x := spot.x
	var y := spot.y
	_cottage(spot + Vector2i(-25, -34), PALE_BLUE, BLUE_LIGHT)
	_poly([Vector2i(x + 42, y + 9), Vector2i(x + 50, y + 2), Vector2i(x + 68, y + 2),
		Vector2i(x + 76, y + 10), Vector2i(x + 76, y + 25), Vector2i(x + 68, y + 33),
		Vector2i(x + 50, y + 33), Vector2i(x + 42, y + 25)], WOOD_DARK)
	_rect(x + 48, y + 7, 22, 22, WOOD)
	_rect(x + 55, y + 6, 6, 25, WOOD_LIGHT)
	_rect(x + 46, y + 15, 26, 5, WOOD_LIGHT)
	_rect(x + 56, y + 14, 5, 6, STONE_LIGHT)
	_solid(Rect2i(x + 42, y + 4, 33, 26))


func _edges(vertical_ports: Vector2i, horizontal_ports: Vector2i) -> void:
	_horizontal_edge(0, 8, vertical_ports.x)
	_horizontal_edge(SIZE.y - 8, SIZE.y - 10, vertical_ports.y)
	_vertical_edge(0, 8, horizontal_ports.x)
	_vertical_edge(SIZE.x - 8, SIZE.x - 10, horizontal_ports.y)


func _horizontal_edge(y: int, highlight_y: int, portal: int) -> void:
	if portal < 0:
		_horizontal_wall(0, SIZE.x, y, highlight_y)
		return
	_horizontal_wall(0, portal - 18, y, highlight_y)
	_horizontal_wall(portal + 18, SIZE.x, y, highlight_y)


func _horizontal_wall(start: int, end: int, y: int, highlight_y: int) -> void:
	_rect(start, y, end - start, 8, VERGE)
	_rect(start, highlight_y, end - start, 2, VERGE_LIGHT)
	_solid(Rect2i(start, y, end - start, 8))


func _vertical_edge(x: int, highlight_x: int, portal: int) -> void:
	if portal < 0:
		_vertical_wall(8, SIZE.y - 8, x, highlight_x)
		return
	_vertical_wall(8, portal - 34, x, highlight_x)
	_vertical_wall(portal + 34, SIZE.y - 8, x, highlight_x)


func _vertical_wall(start: int, end: int, x: int, highlight_x: int) -> void:
	_rect(x, start, 8, end - start, VERGE)
	_rect(highlight_x, start, 2, end - start, VERGE_LIGHT)
	_solid(Rect2i(x, start, 8, end - start))
