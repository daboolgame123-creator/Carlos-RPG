extends Node2D

const Terrain = preload("res://world/art_identity/terrain.gd")
var _profile := -1
var _textures_directory := ""


func configure_profiles(directory: String) -> void:
	_textures_directory = directory
	_profile = -1
	set_profile(0)


func set_profile(index: int) -> void:
	if _textures_directory.is_empty() or _profile == index:
		return
	_profile = index
	$Ground.texture = load(_textures_directory.path_join("ground_%s.png" % Terrain.PROFILES[index]))
