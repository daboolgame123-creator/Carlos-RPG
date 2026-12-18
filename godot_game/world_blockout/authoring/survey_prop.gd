@tool
extends Node2D

enum Kind { TREE, ROCK, BUILDING }
@export var kind: Kind:
	set(value):
		kind = value
		queue_redraw()

func _draw() -> void:
	match kind:
		Kind.TREE:
			draw_circle(Vector2(9, 3), 22, Color("#394638"))
			draw_rect(Rect2(-4, -22, 8, 28), Color("#745d49"))
			draw_circle(Vector2(0, -27), 24, Color("#4d6e50"))
			draw_circle(Vector2(-7, -34), 14, Color("#66875b"))
		Kind.ROCK:
			var shape := PackedVector2Array([Vector2(-21, 2), Vector2(-13, -18),
				Vector2(9, -18), Vector2(23, 0), Vector2(12, 11), Vector2(-14, 13)])
			draw_colored_polygon(shape, Color("#585d62"))
			draw_colored_polygon(PackedVector2Array([shape[0], shape[1], shape[2], shape[3]]), Color("#82878a"))
		Kind.BUILDING:
			draw_rect(Rect2(-38, -34, 76, 56), Color("#55514a"))
			draw_rect(Rect2(-34, -52, 68, 62), Color("#b78e6b"))
			draw_line(Vector2(-34, -22), Vector2(34, -22), Color("#785d49"), 4)
			draw_rect(Rect2(-9, 3, 18, 19), Color("#383832"))
