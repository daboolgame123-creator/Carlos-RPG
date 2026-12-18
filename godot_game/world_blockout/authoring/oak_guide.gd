@tool
extends Node2D

const PlanData = preload("res://world_blockout/plan_data.gd")
const Plan = preload("res://world_blockout/surface_plan.gd")

func _draw() -> void:
	if not Engine.is_editor_hint():
		return
	var patch: Rect2 = get_parent().editable_bounds
	if not patch.has_area():
		return
	var clip := PackedVector2Array([patch.position, Vector2(patch.end.x, patch.position.y),
		patch.end, Vector2(patch.position.x, patch.end.y)])
	draw_rect(patch, Color("#798557"))
	for x in range(ceili(patch.position.x / 200.0) * 200, ceili(patch.end.x), 200):
		draw_line(Vector2(x, patch.position.y), Vector2(x, patch.end.y), Color("#8a9468"), 2)
	for y in range(ceili(patch.position.y / 200.0) * 200, ceili(patch.end.y), 200):
		draw_line(Vector2(patch.position.x, y), Vector2(patch.end.x, y), Color("#8a9468"), 2)
	var data: Dictionary = JSON.parse_string(PlanData.DATA)
	var origin := Vector2.ZERO
	for site in data.settlements.sites:
		if site.id == "oak":
			origin = Vector2(site.x, site.y)
			break
	for route in data.roads.routes:
		for i in range(1, route.points.size()):
			var a := Vector2(route.points[i - 1][0], route.points[i - 1][1]) - origin
			var b := Vector2(route.points[i][0], route.points[i][1]) - origin
			var n := a.direction_to(b).orthogonal() * Plan.ROAD_WIDTH * 0.5
			for piece in Geometry2D.intersect_polygons(PackedVector2Array([a + n, b + n, b - n, a - n]), clip):
				draw_colored_polygon(piece, Plan.ROAD)
	draw_circle(Vector2.ZERO, 14, Color("#e9d8a9"))
	draw_rect(patch, Color("#e9d8a9"), false, 4)
