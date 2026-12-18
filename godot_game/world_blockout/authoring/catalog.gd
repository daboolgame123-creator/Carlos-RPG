@tool
extends RefCounted

const PATCHES := "res://world_blockout/authoring/chunks/"
const OAK := "res://world_blockout/authoring/oak_patch.tscn"
const TERRAIN := "res://world_blockout/authoring/terrain_edits.tscn"
const LIBRARY := "res://world_blockout/authoring/library/"
const AuthorScene = preload("res://world_blockout/authoring/author_scene.gd")
const Guide = preload("res://world_blockout/authoring/oak_guide.gd")

static func path_for(tile: Vector2i) -> String:
	return PATCHES + "chunk_%02d_%02d.tscn" % [tile.x, tile.y]

static func tile_paths() -> Dictionary:
	var out := {}
	for file in ResourceLoader.list_directory(PATCHES):
		if not file.begins_with("chunk_") or not file.ends_with(".tscn"):
			continue
		var pair := file.get_basename().trim_prefix("chunk_").split("_")
		if pair.size() != 2 or not pair[0].is_valid_int() or not pair[1].is_valid_int():
			continue
		var tile := Vector2i(int(pair[0]), int(pair[1]))
		if path_for(tile) == PATCHES + file:
			out[tile] = PATCHES + file
	return out

static func create_tile(path: String, bounds: Rect2) -> Error:
	if FileAccess.file_exists(path):
		return ERR_ALREADY_EXISTS
	var root := AuthorScene.new()
	root.name = "SurfaceChunk"
	root.y_sort_enabled = true
	root.world_origin = bounds.position
	root.editable_bounds = Rect2(Vector2.ZERO, bounds.size)
	root.preview_at = bounds.size * 0.5
	root.allow_surface_decorations = true
	var guide := Guide.new()
	guide.name = "EditorReference"
	guide.z_index = -4
	root.add_child(guide)
	guide.owner = root
	var anchor := Marker2D.new()
	anchor.name = "Centre"
	anchor.position = root.preview_at
	root.add_child(anchor)
	anchor.owner = root
	var props := Node2D.new()
	props.name = "Props"
	props.y_sort_enabled = true
	root.add_child(props)
	props.owner = root
	var packed := PackedScene.new()
	var err := packed.pack(root)
	root.free()
	return ResourceSaver.save(packed, path) if err == OK else err
