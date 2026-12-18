extends RefCounted

const REGION := &"central_west"
const ORIGIN := Vector2(-960, 0)
const WOLF := &"west_meadow_wolf"
const TALLY := &"west_water_tally"
const TALLY_NAME := "لوح السقيا"
const TALLY_DESCRIPTION := "لوح طيني مثقوب حُزّت على حافته علامات متساوية. قربه جرار ومجرى صغير تركه سيل قديم."
const SIZE := Vector2i(960, 576)
const ROAD := [Vector2(60, 322), Vector2(166, 329), Vector2(300, 310), Vector2(440, 292),
	Vector2(592, 300), Vector2(750, 306), Vector2(960, 306)]
const MILL_PATH := [Vector2(440, 292), Vector2(452, 344), Vector2(440, 378)]
const GLADE_PATH := [Vector2(300, 310), Vector2(269, 246), Vector2(222, 211), Vector2(232, 172)]
const MEADOW_PATH := [Vector2(269, 246), Vector2(338, 260), Vector2(401, 242),
	Vector2(465, 222), Vector2(521, 219), Vector2(574, 235), Vector2(622, 301)]
const FIELD_PATH := [Vector2(866, 306), Vector2(890, 263), Vector2(885, 221),
	Vector2(866, 199), Vector2(842, 167), Vector2(791, 146)]
const STREAM := [Vector2(0, 428), Vector2(92, 408), Vector2(218, 424), Vector2(337, 455),
	Vector2(440, 430), Vector2(518, 448), Vector2(595, 518), Vector2(667, 576)]
const SPRING := Vector2(185, 144)
const FIELDS := [Rect2(652, 180, 163, 61), Rect2(737, 387, 127, 63)]

static func authored_point(path: NodePath) -> Vector2:
	var scene: PackedScene = load("res://world/owner/central_west_meadows.tscn")
	# Read the editor position without instantiating terrain or its props.
	var state := scene.get_state()
	for index in state.get_node_count():
		if state.get_node_path(index) != path: continue
		for property in state.get_node_property_count(index):
			if state.get_node_property_name(index, property) == &"position":
				var point: Vector2 = state.get_node_property_value(index, property)
				return ORIGIN + point
	return Vector2.INF

static func tally_place() -> Dictionary:
	return {"id": TALLY, "name": TALLY_NAME,
		"position": authored_point(^"./Props/WaterTally") + Vector2(0, 12),
		"description": TALLY_DESCRIPTION}
