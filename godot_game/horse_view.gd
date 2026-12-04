extends StaticBody2D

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
	collision_layer = 4
	collision_mask = 0
	var collider := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = 10.0
	collider.shape = circle
	add_child(collider)

func _draw() -> void:
	paint(self, Vector2.RIGHT)
