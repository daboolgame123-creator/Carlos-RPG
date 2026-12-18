extends Node2D
## Draw-only planning shapes cover the camera beyond the collision window.
## One canvas item is redrawn when its data changes. No terrain bodies or
## textures are instantiated for the distant world.

const Plan = preload("res://world_blockout/surface_plan.gd")

var plan: RefCounted
var gate_open := false
var shape_count := 0

func _ready() -> void:
	z_index = -4

func _draw() -> void:
	shape_count = 0
	for feature in plan.features:
		if feature.color.a == 0 or (feature.gate and gate_open):
			continue
		# Large silhouettes and water joins remain. Small cliff faces,
		# bridge planks and building pieces belong to the resident tiles.
		if feature.bounds.get_area() < 24000.0 and feature.color != Plan.WATER and not feature.gate:
			continue
		draw_colored_polygon(feature.poly, feature.color)
		shape_count += 1
