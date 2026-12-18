@tool
extends Node2D
## A visual-only rectangle. All rectangles covering one field share its origin.

@export var patch_size := Vector2(512, 512)
@export var field_origin := Vector2.ZERO

func _ready() -> void:
	var appearance := ShaderMaterial.new()
	appearance.shader = load("res://world_authoring/hybrid_lab/hybrid_ground.gdshader")
	appearance.set_shader_parameter("materials", load("res://world_authoring/hybrid_lab/materials.png"))
	appearance.set_shader_parameter("blend_mask", load("res://world_authoring/hybrid_lab/blend_mask.png"))
	appearance.set_shader_parameter("field_origin", field_origin)
	material = appearance

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, patch_size), Color.WHITE)
