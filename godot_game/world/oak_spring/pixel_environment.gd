@tool
extends RefCounted

const HOUSES := [
	preload("res://world_authoring/houses/slate.png"),
	preload("res://world_authoring/houses/gallery.png"),
	preload("res://world_authoring/houses/reed.png"),
]
const TREES := [
	preload("res://assets/p9_nature/trees/oak_mature.png"),
	preload("res://assets/p9_nature/trees/oak_spreading.png"),
	preload("res://assets/p9_nature/trees/oak_hollow.png"),
]
const ROCKS := [
	preload("res://assets/p9_nature/rocks/moss_boulder.png"),
	preload("res://assets/p9_nature/rocks/split_boulder.png"),
	preload("res://assets/p9_nature/rocks/pale_ledge.png"),
]
const GRASSES := [
	preload("res://assets/p9_nature/grassland/meadow_fescue.png"),
	preload("res://assets/p9_nature/grassland/wild_barley.png"),
	preload("res://assets/p9_nature/grassland/creeping_bent.png"),
	preload("res://assets/p9_nature/grassland/blue_chicory.png"),
]
const LIGHT := [Color.WHITE, Color("#dec2a4"), Color("#8d9ab8")]


static func texture_for(source_id: String) -> Texture2D:
	var id := source_id.get_slice(":", source_id.get_slice_count(":") - 1)
	if id.begins_with("Grass_"):
		return GRASSES[posmod(id.get_slice("_", 1).to_int(), GRASSES.size())]
	if id.begins_with("Limestone_"):
		return ROCKS[posmod(id.get_slice("_", 1).to_int(), ROCKS.size())]
	if id.begins_with("Oak_"):
		return TREES[posmod(id.hash(), TREES.size())]
	match id:
		"H01", "H06": return HOUSES[0]
		"H02", "H08": return HOUSES[1]
		"H05": return HOUSES[2]
	return null
