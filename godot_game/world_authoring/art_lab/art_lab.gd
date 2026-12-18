extends Node2D

@onready var player := $Subjects/Carlos
@onready var camera := $Camera2D

func _enter_tree() -> void:
	$Subjects/Carlos.role = &"player"

func _physics_process(delta: float) -> void:
	var direction := Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
	player.drive(direction, player.WALK, delta, false)
	player.position = player.position.clamp(Vector2(8, 8), Vector2(632, 216))
	camera.position = player.position if camera.zoom.x > 1.0 else Vector2(320, 180)

func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	match event.physical_keycode:
		KEY_1: camera.zoom = Vector2.ONE
		KEY_2: camera.zoom = Vector2(2, 2)
		KEY_R:
			player.position = Vector2(200, 177)
			player.reset_physics_interpolation()
