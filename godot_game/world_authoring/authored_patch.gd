extends Node2D
## The scene owns placement. Routes read the very same bodies before the region streams in.

@export var editable_bounds: Rect2

func _ready() -> void:
	get_node("EditorReference").hide()

func footprints() -> Array[PackedVector2Array]:
	var result: Array[PackedVector2Array] = []
	var props := get_node("Props") as Node2D
	if transform != Transform2D.IDENTITY or props.transform != Transform2D.IDENTITY:
		return result
	for child in props.get_children():
		var prop := child as Node2D
		if prop == null or not prop.scale.is_equal_approx(Vector2.ONE):
			result.clear()
			return result
		var body := prop.get_node_or_null("Solid") as StaticBody2D
		var collision := prop.get_node_or_null("Solid/Footprint") as CollisionShape2D
		if body == null or body.collision_layer != 1 or body.collision_mask != 0 \
				or collision == null or collision.disabled or not collision.shape is RectangleShape2D:
			result.clear()
			return result
		var half: Vector2 = collision.shape.size * 0.5
		var placement := prop.transform * body.transform * collision.transform
		var polygon := PackedVector2Array()
		for corner: Vector2 in [Vector2(-half.x, -half.y), Vector2(half.x, -half.y),
				Vector2(half.x, half.y), Vector2(-half.x, half.y)]:
			var point := placement * corner
			if not editable_bounds.has_point(point):
				result.clear()
				return result
			polygon.append(point)
		result.append(polygon)
	return result

func is_valid() -> bool:
	return editable_bounds.has_area() and footprints().size() == get_node("Props").get_child_count()

func set_quality(tier: int) -> void:
	for prop in get_node("Props").get_children():
		if prop.has_method("set_idle_static"):
			prop.set_idle_static(tier == 0)

func update_cover(observer: Node2D, subjects: Array[Dictionary], delta: float) -> float:
	var amount := 0.0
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
