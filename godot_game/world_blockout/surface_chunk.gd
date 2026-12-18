extends Node2D

var _drawing: Array[Dictionary] = []
var _gate_bodies: Array[StaticBody2D] = []
var _gate_open := false

func configure(plan: RefCounted, tile: Vector2i, gate_open: bool) -> void:
	_gate_open = gate_open
	var bounds: Rect2 = plan.tile_bounds(tile)
	var clip: PackedVector2Array = plan.rect_poly(bounds)
	var terrain := StaticBody2D.new()
	terrain.collision_mask = 0
	for index in plan.indices(tile):
		var feature: Dictionary = plan.features[index]
		if not bounds.intersects(feature.bounds):
			continue
		for part in Geometry2D.intersect_polygons(feature.poly, clip):
			if Geometry2D.triangulate_polygon(part).is_empty():
				continue
			for i in part.size():
				part[i] -= bounds.position
			if feature.color.a > 0.0:
				_drawing.append({"polygon": part, "color": feature.color, "gate": feature.gate})
			if feature.solid:
				var collider := CollisionPolygon2D.new()
				collider.polygon = part
				if feature.gate:
					var bar := StaticBody2D.new()
					bar.collision_mask = 0
					bar.collision_layer = 0 if gate_open else 1
					bar.add_child(collider)
					add_child(bar)
					_gate_bodies.append(bar)
				else:
					terrain.add_child(collider)
	if terrain.get_child_count() > 0:
		add_child(terrain)
	else:
		terrain.free()

func set_gate(open: bool) -> void:
	if open == _gate_open or _gate_bodies.is_empty():
		return
	_gate_open = open
	for body in _gate_bodies:
		body.collision_layer = 0 if open else 1
	queue_redraw()

func _draw() -> void:
	for item in _drawing:
		if not item.gate or not _gate_open:
			draw_colored_polygon(item.polygon, item.color)
