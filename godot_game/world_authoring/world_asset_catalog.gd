@tool
extends Resource

@export_file("*.json") var manifest_path: String
@export_dir var scenes_directory: String
@export_dir var textures_directory: String
@export var pixel_scale := 1.0
@export var planar_yaw_prefixes: PackedStringArray = []
@export var extra_scenes: Dictionary = {}

func allows_yaw(source_id: String) -> bool:
	var id := source_id.get_slice(":", source_id.get_slice_count(":") - 1)
	for prefix in planar_yaw_prefixes:
		if not prefix.is_empty() and id.begins_with(prefix):
			return true
	return false

func owns_asset(prop: Node2D) -> bool:
	var source: String = prop.get("source_id")
	var id := source.get_slice(":", source.get_slice_count(":") - 1)
	return not id.is_empty() and prop.scene_file_path == extra_scenes.get(id, scenes_directory.path_join(id + ".tscn"))


func entries() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	if not FileAccess.file_exists(manifest_path):
		return rows
	var manifest: Variant = JSON.parse_string(FileAccess.get_file_as_string(manifest_path))
	if not manifest is Dictionary or not manifest.get("assets") is Array:
		return rows
	for asset in manifest.assets:
		var id: String = asset.id
		var scene := scenes_directory.path_join(id + ".tscn")
		var row := {"id": id, "name": id, "category": "houses" if id.begins_with("H") else "nature",
			"scene": scene, "png": textures_directory.path_join(id + "_day.png"), "yaw": allows_yaw(id)}
		if not asset.atlas.is_empty():
			row.png = textures_directory.path_join("props_%d_day.png" % int(asset.atlas[0]))
			row.crop = Rect2i(int(asset.atlas[1]), int(asset.atlas[2]), int(asset.atlas[3]), int(asset.atlas[4]))
		rows.append(row)
	for id in extra_scenes:
		rows.append({"id": id, "name": id, "category": "landmarks", "scene": extra_scenes[id], "png": "", "yaw": false})
	return rows
