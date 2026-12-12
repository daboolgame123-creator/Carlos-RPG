extends Node2D
## Two optional surface observations. Atlas notes are revealed by interaction,
## never by proximity alone. These props have no physics or saved node state.
const RUINS_ID := &"p8c_watchstone"
const POOL_ID := &"p8c_river_votive"
const RUINS := {
	"id": RUINS_ID, "name": "شاهدة المراقب", "position": Vector2(2036, 527),
	"description": "نقش المراقب: من الطريق الحجري في الوهدة يصل درب خافت حجارة العتبة بالمطلّ. وعند غدير السدر ترك الرحّال أثرًا."
}
const POOL := {
	"id": POOL_ID, "name": "أثر الرحّال عند الغدير", "position": Vector2(2357, 950),
	"description": "تأمّلت أثرًا عند غدير السدر ووجدت وشاح الرحّال المنسوج. تعلّم منه الرحّالة فن الشرارة والترميم وتعزيز اللهب."
}
const BY_REGION := {&"forest": RUINS, &"hollow": POOL}
const REACH := 28.0
var is_shore := false

func _draw() -> void:
	# Restrained motifs, visible in the terrain without a quest marker.
	var dark := Color("#444844")
	var light := Color("#a49d83")
	draw_line(Vector2(-9, 2), Vector2(9, 2), Color("#292e29"), 2)
	if is_shore:
		draw_rect(Rect2(-7, -5, 14, 6), dark)
		draw_line(Vector2(-7, -6), Vector2(6, -6), light, 2)
		draw_line(Vector2(-4, -5), Vector2(-4, 0), Color("#af8455"), 2)
		draw_line(Vector2(2, -5), Vector2(2, 0), Color("#af8455"), 2)
	else:
		draw_colored_polygon(PackedVector2Array([Vector2(-6, 1), Vector2(-5, -12),
			Vector2(4, -13), Vector2(7, 1)]), dark)
		draw_line(Vector2(-5, -12), Vector2(4, -13), light, 2)
		draw_line(Vector2(-2, -8), Vector2(2, -8), light, 1)
		draw_line(Vector2(-2, -5), Vector2(2, -5), light, 1)
