extends Node2D
## Reuses world-aligned textures over the authored sample without touching collision.

const Plan = preload("res://world_blockout/surface_plan.gd")
const Soil = preload("res://assets/p9_nature/terrain/used_dirt_road.png")
const Meadow = preload("res://assets/p9_nature/terrain/natural_meadow.png")
const Sward = preload("res://assets/p9_nature/terrain/dense_sward.png")
const Forest = preload("res://assets/p9_nature/terrain/forest_floor.png")
const Terrain = preload("res://world_blockout/nature_review/terrain.gdshader")

func configure(plan: RefCounted) -> void:
	var center: Vector2 = plan.site_position("oak")
	var area := Rect2(center-Vector2(550,335),Vector2(1100,735))
	var frame: PackedVector2Array = plan.rect_poly(area)
	z_index = -2
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var grass := Polygon2D.new()
	grass.polygon = frame
	var material_grass := ShaderMaterial.new()
	material_grass.shader = Terrain
	material_grass.set_shader_parameter("meadow",Meadow)
	material_grass.set_shader_parameter("sward",Sward)
	material_grass.set_shader_parameter("forest",Forest)
	material_grass.set_shader_parameter("center",center)
	grass.material = material_grass
	add_child(grass)
	for feature in plan.features:
		if feature.color != Plan.ROAD or not area.intersects(feature.bounds):
			continue
		for part in Geometry2D.intersect_polygons(feature.poly,frame):
			if Geometry2D.triangulate_polygon(part).is_empty():
				continue
			var road := Polygon2D.new()
			road.polygon = part
			road.uv = part
			road.texture = Soil
			road.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
			add_child(road)
