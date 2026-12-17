extends Node2D

const GAME := preload("res://game.tscn")

func _ready() -> void:
	var game := GAME.instantiate()
	game.boot_mode = &"fresh"
	game.character_id = "central-west-authoring-test"
	game.save_directory = "user://saves/tests/world-authoring/central-west"
	game.controller_settings_path = "user://central-west-controller.cfg"
	game.slice_quality_path = "user://central-west-graphics.cfg"
	game.authoring_start = $Start.global_position
	add_child(game)
