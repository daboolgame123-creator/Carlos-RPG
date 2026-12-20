extends "res://world_authoring/templates/west_building.gd"

func set_daylight(daylight: Color) -> void:
	present(Vector2.ZERO,daylight,0.0)
	$Glow.enabled = $Window.visible
	$Glow.energy = $Window.modulate.a * .46
