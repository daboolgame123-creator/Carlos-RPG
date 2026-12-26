@tool
extends Node2D

const Quality = preload("res://presentation/p8d_slice_quality.gd")

@export var detail := Quality.FULL:
	set(value):
		detail = Quality.normalize(value)
		queue_redraw()

@export var grass_surfaces: Array[Polygon2D]


func _draw() -> void:
	if detail == Quality.LOW:
		return
	var random := RandomNumberGenerator.new()
	random.seed = 7167
	var light := PackedVector2Array()
	var dark := PackedVector2Array()
	for surface in grass_surfaces:
		if not is_instance_valid(surface):
			continue
		var polygon := surface.polygon
		for i in range(135):
			var point := Vector2(random.randf_range(21, 619), random.randf_range(55, 333))
			var width := random.randf_range(1.1, 3.2)
			if not Geometry2D.is_point_in_polygon(surface.to_local(to_global(point)), polygon):
				continue
			var stroke := PackedVector2Array([point, point + Vector2(width, -width)])
			if detail == Quality.FULL:
				var fleck := point + Vector2(width * 2.0, width)
				stroke.append_array([point, point + Vector2(-width, -width * 0.6), fleck, fleck + Vector2.ONE])
			if i % 3 == 0:
				light.append_array(stroke)
			else:
				dark.append_array(stroke)
	if not light.is_empty():
		draw_multiline(light, Color("#b9c18238"))
	if not dark.is_empty():
		draw_multiline(dark, Color("#263d324a"))
