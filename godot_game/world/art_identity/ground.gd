extends Node2D

const Terrain = preload("res://world/art_identity/terrain.gd")
var _profile := -1


func _ready() -> void:
	set_profile(0)


func set_profile(index: int) -> void:
	if _profile == index:
		return
	_profile = index
	$Ground.texture = load(Terrain.ROOT + "rendered/ground_%s.png" % Terrain.PROFILES[index])
