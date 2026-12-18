extends Node2D

const GAME := preload("res://game.tscn")

func _ready() -> void:
	var game := GAME.instantiate()
	game.boot_mode = &"fresh"
	if "--continue" in OS.get_cmdline_user_args():
		var saved: Dictionary = preload("res://save_store.gd").new(game._snapshot.validate,
			"user://saves/tests/world-authoring/central-west").read()
		if saved.ok:
			game.incoming_snapshot = saved.state
			game.boot_mode = &"resume"
	game.character_id = "central-west-authoring-test"
	game.save_directory = "user://saves/tests/world-authoring/central-west"
	game.controller_settings_path = "user://central-west-controller.cfg"
	game.slice_quality_path = "user://central-west-graphics.cfg"
	game.authoring_start = $Start.global_position
	add_child(game)
