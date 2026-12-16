extends SceneTree

func _initialize() -> void:
	root.add_child(preload("res://p8_cave_probe.gd").new())
