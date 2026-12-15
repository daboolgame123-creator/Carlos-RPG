extends Node2D

const GAME := preload("res://game.tscn")
const SAVE_DIRECTORY := "user://saves/tests/world-authoring/forest-bridge-east"
const CONTROLLER_SETTINGS := "user://world-authoring-controller.cfg"

func _ready() -> void:
	var game := GAME.instantiate()
	game.boot_mode = &"fresh"
	game.character_id = "forest-bridge-authoring-test"
	game.save_directory = SAVE_DIRECTORY
	game.controller_settings_path = CONTROLLER_SETTINGS
	game.authoring_start = $Start.global_position
	add_child(game)
