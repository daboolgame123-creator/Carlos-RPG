extends "res://presentation/depth_cover.gd"

const FOLIAGE := preload("res://presentation/p8_bridge_foliage.gdshader")
const CANOPY := Rect2(-42, -90, 84, 70)

func _ready() -> void:
	configure_sprite($Art, CANOPY, true)
	ink.shader = FOLIAGE
	ink.set_shader_parameter("fade_area", Vector4(-42, -90, 42, -20))
	ink.set_shader_parameter("wind_shape", Vector3(27, 70, 1.8))
	idle_ink = ShaderMaterial.new()
	idle_ink.shader = FOLIAGE
	idle_ink.set_shader_parameter("wind_shape", Vector3(27, 70, 1.8))
	set_idle_static(false)
