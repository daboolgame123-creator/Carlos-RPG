@tool
extends Node2D
## The scene owns placement. Routes read the very same bodies before the region streams in.

const WorldDefinition = preload("res://world/world_definition.gd")
const ArtTerrain = preload("res://world/art_identity/terrain.gd")
const AssetCatalog = preload("res://world_authoring/world_asset_catalog.gd")

@export var editable_bounds: Rect2
@export var allow_surface_decorations := false
@export var allow_circular_footprints := false
@export var projected_depth_cover := false

var _editor_time := 0.0
var _shown_warnings := PackedStringArray()
var _shown_bounds := Rect2()
var _shown_outside: Array[PackedVector2Array] = []
var _projection: ArtTerrain
var _catalog: AssetCatalog
var _area := Rect2()
var _projected_covers: Array[Node2D] = []

func _ready() -> void:
	if Engine.is_editor_hint():
		var world := WorldDefinition.editor_world() as WorldDefinition
		if world != null and world.terrain_script != null and world.asset_catalog != null:
			var region := world.authored_region_for(scene_file_path)
			if region != null:
				var terrain := world.terrain_script.new(region) as ArtTerrain
				if terrain != null and terrain.has_samples():
					configure_projection(terrain, world.asset_catalog, region)
		_refresh_editor_preview()
	else:
		set_process(false)
		get_node("EditorReference").hide()

func authoring_area() -> Rect2:
	return _area if _projection != null else editable_bounds


func configure_projection(terrain: ArtTerrain, catalog: AssetCatalog, region: Resource) -> void:
	_projection = terrain
	_catalog = catalog
	_area = region.authoring_bounds if region.authoring_bounds.has_area() else Rect2(Vector2.ZERO, region.bounds.size)
	var props := get_node_or_null("Props")
	if props == null:
		return
	if not props.child_entered_tree.is_connected(_bind_prop):
		props.child_entered_tree.connect(_bind_prop)
	for prop in props.get_children():
		_bind_prop(prop)


func _bind_prop(prop: Node) -> void:
	if prop.has_method("configure_projection"):
		prop.configure_projection(_projection, _catalog)
		if projected_depth_cover and not Engine.is_editor_hint() and prop.has_method("has_projected_cover") \
				and prop.has_projected_cover() and not _projected_covers.has(prop):
			_projected_covers.append(prop)


func _process(delta: float) -> void:
	if not Engine.is_editor_hint():
		return
	_editor_time += delta
	if _editor_time >= 0.15:
		_editor_time = 0.0
		_refresh_editor_preview()

func _draw() -> void:
	if not Engine.is_editor_hint():
		return
	if _shown_bounds.has_area():
		draw_rect(_shown_bounds, Color("#54dbef"), false, 2.0)
	for footprint in _shown_outside:
		draw_colored_polygon(footprint, Color(1.0, 0.20, 0.18, 0.30))
		var outline := footprint.duplicate()
		outline.append(outline[0])
		draw_polyline(outline, Color("#ff5048"), 2.0)

func _refresh_editor_preview() -> void:
	var geometry := _inspect_geometry()
	var warnings := _editor_warnings(geometry.warnings)
	if warnings != _shown_warnings:
		_shown_warnings = warnings
		update_configuration_warnings()
	var area := authoring_area()
	if area != _shown_bounds or geometry.outside != _shown_outside:
		_shown_bounds = area
		_shown_outside = geometry.outside
		queue_redraw()

func _get_configuration_warnings() -> PackedStringArray:
	return _editor_warnings(_inspect_geometry().warnings)

func _editor_warnings(warnings: PackedStringArray) -> PackedStringArray:
	var result := warnings.duplicate()
	var reference := get_node_or_null("EditorReference") as Node2D
	var ground := get_node_or_null("EditorReference/BakedGround") as Sprite2D
	if reference != null and ground != null:
		var offset := ground.region_rect.position - reference.transform * ground.position
		if not offset.is_zero_approx():
			result.append("مرجع الأرض مزاح عن إحداثيات العالم. أعده بمقدار (%d، %d)." % [roundi(offset.x), roundi(offset.y)])
	return result

func _inspect_geometry() -> Dictionary:
	var valid: Array[PackedVector2Array] = []
	var outside: Array[PackedVector2Array] = []
	var warnings := PackedStringArray()
	var result := {"valid": valid, "outside": outside, "warnings": warnings}
	var props := get_node_or_null("Props") as Node2D
	var area := authoring_area()
	if props == null or not area.has_area() \
			or transform != Transform2D.IDENTITY or props.transform != Transform2D.IDENTITY:
		result.warnings = PackedStringArray(["تحقق من حدود الرقعة واترك تحويل جذري المشهد وProps عند قيمهما الأصلية."])
		return result
	for child in props.get_children():
		var prop := child as Node2D
		if prop == null or not prop.scale.is_equal_approx(Vector2.ONE):
			warnings.append("%s · استخدم قالبًا بمقياس (1، 1)." % child.name)
			continue
		if _projection != null:
			if not prop.has_method("authoring_issue") or not _catalog.owns_asset(prop):
				warnings.append("%s · استخدم أصلًا من كتالوج هذا العالم." % prop.name)
				continue
			var issue: String = prop.authoring_issue()
			if not issue.is_empty():
				warnings.append("%s · %s" % [prop.name, issue])
				continue
		var paths: PackedStringArray = prop.get_meta("authoring_solids", PackedStringArray(["Solid"]))
		if allow_surface_decorations and not prop.has_node("Solid") and prop.is_in_group("surface_decoration"):
			if not area.has_point(prop.position):
				warnings.append("%s · ضع نقطة ارتكاز الزينة داخل حدود الجزء." % prop.name)
			continue
		for path in paths:
			var body := prop.get_node_or_null(path) as StaticBody2D
			var collision := prop.get_node_or_null(path + "/Footprint") as CollisionShape2D
			if body == null or body.collision_layer != 1 or body.collision_mask != 0 \
					or body.get_child_count() != 1 or collision == null or collision.disabled:
				warnings.append("%s · تحقق من المصادم في %s." % [prop.name, path])
				continue
			var placement := prop.transform * body.transform * collision.transform
			var polygon := PackedVector2Array()
			if collision.shape is RectangleShape2D:
				var half: Vector2 = collision.shape.size * 0.5
				polygon = PackedVector2Array([-half, Vector2(half.x, -half.y), half, Vector2(-half.x, half.y)])
			elif allow_circular_footprints and collision.shape is CircleShape2D:
				var radius: float = collision.shape.radius / cos(PI / 32.0)
				for index in range(32):
					polygon.append(Vector2.from_angle(TAU * index / 32.0) * radius)
			else:
				warnings.append("%s · شكل المصادم غير مدعوم في %s." % [prop.name, path])
				continue
			polygon = placement * polygon
			var within_bounds := true
			for corner in polygon:
				if not area.has_point(corner):
					within_bounds = false
			if within_bounds:
				valid.append(polygon)
			else:
				outside.append(polygon)
				warnings.append("%s · المصادم خارج حدود الرقعة. ضع كامل البصمة داخل الإطار السماوي." % prop.name)
	result.warnings = warnings
	return result

func footprints() -> Array[PackedVector2Array]:
	var geometry := _inspect_geometry()
	var result: Array[PackedVector2Array] = geometry.valid
	if not geometry.warnings.is_empty():
		result.clear()
	return result

func is_valid() -> bool:
	return _inspect_geometry().warnings.is_empty()

func solid_shapes(origin: Vector2) -> Array[Dictionary]:
	# Read the actual shapes even when the authored region is not mounted.
	var shapes: Array[Dictionary] = []
	if not is_valid():
		return shapes
	for prop in $Props.get_children():
		for path in prop.get_meta("authoring_solids", PackedStringArray(["Solid"])):
			var collision := prop.get_node_or_null(path + "/Footprint") as CollisionShape2D
			if collision == null:
				continue
			var placement: Transform2D = prop.transform * collision.get_parent().transform * collision.transform
			placement.origin += origin
			shapes.append({"transform": placement, "shape": collision.shape})
	return shapes


func set_quality(tier: int) -> void:
	for prop in get_node("Props").get_children():
		if prop.has_method("set_idle_static"):
			prop.set_idle_static(tier == 0)

func update_cover(observer: Node2D, subjects: Array[Dictionary], delta: float) -> float:
	var amount := 0.0
	if _projection != null and projected_depth_cover:
		if _projected_covers.is_empty():
			return amount
		var projected: Array[Dictionary] = []
		for subject in subjects:
			var point: Vector2 = subject.foot
			var visual := _projection.project(point)
			var sample := subject.duplicate()
			sample.visual_foot = visual
			sample.center = visual + (Vector2(subject.center) - point)
			projected.append(sample)
		var empty: Array[Dictionary] = []
		for prop in _projected_covers:
			if not is_instance_valid(prop):
				continue
			var nearby := observer.global_position.distance_squared_to(prop.global_position) < 390.0 * 390.0
			prop.update_projected_cover(projected if nearby else empty, delta)
		return amount
	var player_key := str(observer.get_instance_id())
	var head := observer.global_position - Vector2(0, 19)
	for prop in get_node("Props").get_children():
		if not prop.has_method("advance_subjects"):
			continue
		var nearby: bool = observer.global_position.distance_squared_to(prop.global_position) < 390.0 * 390.0
		prop.advance_subjects(subjects if nearby else [], delta)
		if prop.slots.has(player_key):
			amount = maxf(amount, 1.0 - prop.alpha_at(prop.to_local(head)))
	return clampf(amount / 0.7, 0.0, 1.0)
