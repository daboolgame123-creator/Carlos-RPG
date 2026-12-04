extends Node2D
var facing := Vector2.RIGHT
var stride := 0.0
var collision_layer := 0
var _parked: StaticBody2D

func collision_rid() -> RID:
	return _parked.get_rid() if is_instance_valid(_parked) else RID()

func set_blocking(value: bool) -> void:
	if value == (collision_layer != 0): return
	collision_layer = 4 if value else 0
	if not value:
		remove_child(_parked)
		_parked.queue_free()
		_parked = null
		return
	_parked = StaticBody2D.new()
	_parked.collision_layer = 4
	_parked.collision_mask = 0
	var collider := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = 10.0
	collider.shape = circle
	_parked.add_child(collider)
	add_child(_parked)

static func paint(canvas: CanvasItem, facing: Vector2, stride := 0.0) -> void:
	var side := -1.0 if facing.x < 0.0 else 1.0
	canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2(side, 1.0))
	var step := 2.0 if stride > 12.0 else -2.0
	canvas.draw_rect(Rect2(-17, -17, 32, 14), Color("#382d27"))
	canvas.draw_rect(Rect2(-15, -16, 28, 11), Color("#956a45"))
	canvas.draw_rect(Rect2(8, -27, 7, 19), Color("#956a45"))
	canvas.draw_rect(Rect2(10, -28, 12, 8), Color("#795337"))
	canvas.draw_rect(Rect2(11, -31, 3, 5), Color("#382d27"))
	canvas.draw_rect(Rect2(19, -25, 2, 2), Color("#ead6a2"))
	canvas.draw_rect(Rect2(-14, -7, 4, 7 + step), Color("#382d27"))
	canvas.draw_rect(Rect2(9, -7, 4, 7 - step), Color("#382d27"))
	canvas.draw_rect(Rect2(-21, -17, 6, 3), Color("#382d27"))
	canvas.draw_rect(Rect2(-6, -19, 13, 6), Color("#51463a"))
	canvas.draw_set_transform(Vector2.ZERO)

func _ready() -> void:
	set_blocking(true)

func _draw() -> void:
	paint(self, facing, stride)
