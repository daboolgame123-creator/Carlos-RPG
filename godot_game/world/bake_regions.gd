extends SceneTree

# Legacy closed-world painter and shared deterministic scene writer.
# For the open-world product use tools/bake-open-world.ps1. Direct legacy
# baking is explicit, to avoid accidentally restoring the old walls.
const Design = preload("res://world/region_design.gd")
const Wind = preload("res://world/wind_plateau_design.gd")


func _initialize() -> void:
	if not "--legacy-closed-world" in OS.get_cmdline_user_args():
		push_error("Closed-world bake is legacy only; use tools/bake-open-world.ps1 for the current world")
		quit(2)
		return
	var design := Design.new()
	var only_connections: bool="--wind-connections" in OS.get_cmdline_user_args()
	# A full rebake must retain the new live portals.
	design.paint_oak(true)
	var oak: Image=design.image().duplicate()
	if not _write_region("Oak", design):
		quit(1)
		return
	if not only_connections:
		design.paint_forest()
		if not _write_region("Forest", design):
			quit(1)
			return
	design.paint_willow(true)
	if not _write_region("Willow", design):
		quit(1)
		return
	var wind:=Wind.new()
	wind.paint_connected(oak,design.image())
	if not _write_region("Wind",wind):
		quit(1)
		return
	if not only_connections:
		design.paint_hollow()
		if not _write_region("Hollow", design):
			quit(1)
			return
	quit()


func _write_region(name: String, design, recovery_polygon_index: int = -1) -> bool:
	var key := name.to_lower()
	var png_path := "res://assets/regions/%s.png" % key
	var png_result: Error = design.image().save_png(png_path)
	if png_result != OK:
		push_error("Could not write %s: %s" % [png_path, error_string(png_result)])
		return false

	var shapes: Dictionary[Vector2i, String] = {}
	for rect in design.solids:
		if not shapes.has(rect.size):
			shapes[rect.size] = "Rect_%dx%d" % [rect.size.x, rect.size.y]

	var cave := key == "hollow"
	var lines := PackedStringArray([
		'[gd_scene load_steps=%d format=3]' % (shapes.size() + 2 + 3*int(cave)),
		"",
		'[ext_resource type="Texture2D" path="%s" id="1_map"]' % png_path,
		"",
	])
	if cave:
		lines.append('[ext_resource type="Script" path="res://cave_environment.gd" id="2_cave"]')
		lines.append('[ext_resource type="Script" path="res://world/hollow_waytrail.gd" id="3_trail"]')
		lines.append("")
		lines.append('[sub_resource type="RectangleShape2D" id="CaveGate"]')
		lines.append('size = Vector2(44, 10)')
		lines.append("")
	for dimensions in shapes:
		lines.append('[sub_resource type="RectangleShape2D" id="%s"]' % shapes[dimensions])
		lines.append('size = Vector2(%d, %d)' % [dimensions.x, dimensions.y])
		lines.append("")

	lines.append_array(PackedStringArray([
		'[node name="%s" type="Node2D"]' % name,
		'z_index = -1',
		"",
		'[node name="Map" type="Sprite2D" parent="."]',
		'texture_filter = 1',
		'texture = ExtResource("1_map")',
		'centered = false',
		"",
	]))
	if cave:
		lines.append_array(PackedStringArray([
			'[node name="Waytrail" type="Node2D" parent="."]',
			'script = ExtResource("3_trail")',
			"",
			'[node name="CaveEnvironment" type="Node2D" parent="."]',
			'script = ExtResource("2_cave")',
			"",
		]))
	lines.append_array(PackedStringArray([
		'[node name="TerrainColliders" type="StaticBody2D" parent="."]',
		'collision_layer = 1',
		'collision_mask = 0',
		"",
	]))
	if cave:
		lines.append_array(PackedStringArray([
			'[node name="CaveGate" type="CollisionShape2D" parent="TerrainColliders"]',
			'position = Vector2(1120, 288)',
			'shape = SubResource("CaveGate")',
			"",
		]))
	for index in range(design.solids.size()):
		var rect: Rect2i = design.solids[index]
		var center := Vector2(rect.position) + Vector2(rect.size) * 0.5
		lines.append('[node name="Rect%d" type="CollisionShape2D" parent="TerrainColliders"]' % index)
		lines.append('position = Vector2(%s, %s)' % [center.x, center.y])
		lines.append('shape = SubResource("%s")' % shapes[rect.size])
		lines.append("")

	for index in range(design.polygon_solids.size()):
		var coords := PackedStringArray()
		for point in design.polygon_solids[index]:
			coords.append(str(point.x))
			coords.append(str(point.y))
		var polygon_name: String = "RecoveryWater%d" % index if index == recovery_polygon_index else "Polygon%d" % index
		lines.append('[node name="%s" type="CollisionPolygon2D" parent="TerrainColliders"]' % polygon_name)
		lines.append('polygon = PackedVector2Array(%s)' % ", ".join(coords))
		lines.append("")

	var scene_path := "res://world/regions/%s.tscn" % key
	var scene := FileAccess.open(scene_path, FileAccess.WRITE)
	if scene == null:
		push_error("Could not write scene %s: %s" % [scene_path, error_string(FileAccess.get_open_error())])
		return false
	scene.store_string("\n".join(lines))
	scene.close()
	print("Baked %s with %d rectangles and %d polygon colliders." % [
		name, design.solids.size(), design.polygon_solids.size()])
	return true
