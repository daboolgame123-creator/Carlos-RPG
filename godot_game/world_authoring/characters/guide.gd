extends Control
## Screen-space captions remain legible at either zoom and after cycling slots.
const TITLES = ["الحالي", "A", "B", "C"]
const PAPER := Color("#f6e7c4")
const GOLD := Color("#f8bf70")
const INK := Color("#192029ed")

func caption(value: String, x: float, y: float, color: Color, px := 10) -> void:
	var font := ThemeDB.fallback_font
	var width := font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	draw_string(font, Vector2(roundf(x-width/2),y), value, HORIZONTAL_ALIGNMENT_LEFT, -1, px, color)

func _draw() -> void:
	var lab = get_node("../..")
	if lab.lineup.is_empty(): return
	for i in lab.lineup.size():
		var foot: Vector2 = lab.lineup[i].get_global_transform_with_canvas().origin
		var width := 32 if i == 0 else 18
		var badge := Rect2(foot.x - width/2.0, foot.y + (21 if lab.detail else 8), width, 16)
		draw_rect(badge, INK)
		caption(TITLES[i], foot.x, badge.position.y+11, PAPER if i == 0 else GOLD)
	draw_rect(Rect2(0,332,640,28), INK)
	var values := ["22:00" if lab.stage.night else "12:00", "4×" if lab.detail else "1×",
		["الطريق", "البيت A", "البيت B", "البيت C"][lab.place], "تبديل", "الحدود", "إخفاء"]
	for i in values.size():
		var x := 11 + i * 105
		caption(["N","Z","0–3","Space","S","H"][i],x+17,350,GOLD)
		caption(values[i],x+64,350,PAPER)
