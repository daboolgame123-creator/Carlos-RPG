extends Node2D
## The old lookout and the threshold stones were two dead ends of the same fork.
## Mark the already-walkable ground between them. These are local coordinates
## in the Hollow terrain, not save positions, atlas roads or encounter spawns.
const CENTERLINE := [
	Vector2(239, 247), Vector2(276, 269), Vector2(291, 296),
	Vector2(301, 331), Vector2(343, 354)
]


func _draw() -> void:
	# A short weathered track rather than a third paved road. The uneven
	# patches leave ground visible between the two established branches.
	for leg in range(CENTERLINE.size() - 1):
		var a: Vector2 = CENTERLINE[leg]
		var b: Vector2 = CENTERLINE[leg + 1]
		var edge := (b - a).normalized().orthogonal()
		var steps := ceili(a.distance_to(b) / 5.0)
		for step in steps:
			var index := leg * 17 + step
			var p := a.lerp(b, float(step) / steps)
			var drift := float(index % 5 - 2)
			var ground := (p + edge * drift).round()
			draw_rect(Rect2(ground - Vector2(4, 3), Vector2(8, 6)), Color("#6d6f57"))
			if index % 3 != 1:
				draw_rect(Rect2((p - edge * 2).round(), Vector2(3, 2)), Color("#818067"))
			if index % 7 == 4:
				draw_rect(Rect2((p + edge * 5).round(), Vector2(2, 1)), Color("#929075"))
