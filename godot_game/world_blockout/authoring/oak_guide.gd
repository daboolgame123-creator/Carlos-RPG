@tool
extends Node2D

const Plan = preload("res://world_blockout/surface_plan.gd")

@export var whole_surface := false

var _plan: RefCounted

func _ready() -> void:
	if Engine.is_editor_hint():
		_plan = Plan.new(null, not whole_surface)
		queue_redraw()

func _draw() -> void:
	if not is_instance_valid(_plan):
		return
	var origin := Vector2.ZERO
	var patch: Rect2 = _plan.bounds
	if not whole_surface:
		origin = get_parent().world_origin
		patch = get_parent().editable_bounds
	if not patch.has_area():
		return
	var context := Rect2(patch.position + origin, patch.size)
	if not whole_surface:
		context = context.grow(420.0).intersection(_plan.bounds)
	var clip := Plan.rect_poly(context)
	draw_set_transform(-origin)
	for feature in _plan.features:
		if feature.color.a <= 0.0 or not feature.bounds.intersects(context):
			continue
		if whole_surface:
			if feature.bounds.get_area() > 20000:
				draw_colored_polygon(feature.poly, feature.color.darkened(0.17))
		else:
			for part in Geometry2D.intersect_polygons(feature.poly, clip):
				if not Geometry2D.triangulate_polygon(part).is_empty():
					draw_colored_polygon(part, feature.color.darkened(0.12))
	for id in _plan.sites:
		var at: Vector2 = _plan.sites[id].access_position
		if context.has_point(at):
			draw_circle(at, 40.0 if whole_surface else 15.0, Color("#f0daaa"))
			if not whole_surface:
				draw_string(ThemeDB.fallback_font, at + Vector2(18, -16), id, HORIZONTAL_ALIGNMENT_LEFT, -1, 30, Color("#f0daaa"))
	draw_set_transform(Vector2.ZERO)
	if not whole_surface:
		draw_rect(patch, Color("#86e1e4"), false, 6.0)
