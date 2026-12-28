@tool
extends Resource

const AssetCatalog = preload("res://world_authoring/world_asset_catalog.gd")
const AUTHORING_SETTING := "carlos_authoring/world_definition"

@export var id: StringName
@export var display_name: String
@export var interface_theme: Theme
@export var compact_gameplay_hud := false
@export var regions: Array[Resource] = []
@export var entry_region: StringName
@export var entry_position: Vector2
@export var starting_rest: StringName
@export var rest_points: Dictionary = {}
@export var terrain_script: Script
@export var asset_catalog: AssetCatalog

static func editor_world() -> Resource:
	var path: String = ProjectSettings.get_setting(AUTHORING_SETTING, "")
	return load(path) if not path.is_empty() and ResourceLoader.exists(path) else null

func authored_region_for(scene_path: String) -> Resource:
	if scene_path.is_empty():
		return null
	for definition in regions:
		if definition.authored_scene != null and definition.authored_scene.resource_path == scene_path:
			return definition
	return null

func region(id_to_find: StringName) -> Resource:
	for definition in regions:
		if definition.id == id_to_find:
			return definition
	return null

func valid() -> bool:
	if not String(id).is_valid_identifier() or terrain_script == null:
		return false
	var seen := {}
	for definition in regions:
		if definition == null or definition.id == &"" or seen.has(definition.id) or not definition.bounds.has_area():
			return false
		seen[definition.id] = true
	var start := region(entry_region)
	if start == null or start.authored_scene == null or not start.bounds.has_point(entry_position) or not rest_points.has(starting_rest):
		return false
	for point in rest_points.values():
		var destination := region(point.region)
		if destination == null or not destination.bounds.has_point(point.position):
			return false
	return true
