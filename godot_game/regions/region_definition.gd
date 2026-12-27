extends Resource

@export var id: StringName
@export var title: String
@export var atlas_short_title: String
@export var bounds: Rect2
@export_file("*.tscn") var terrain_scene: String
@export var authored_scene: PackedScene
@export var places: Array[Dictionary] = []
@export var roads: Array[PackedVector2Array] = []
@export var authoring_bounds: Rect2
@export_file("*.json") var elevation_layout: String
@export_file("*.bin") var elevation_samples: String
@export_dir var ground_textures: String
