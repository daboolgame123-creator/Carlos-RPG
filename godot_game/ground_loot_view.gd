extends Node2D
## The authoritative corpse/cache owns the reward. This node only draws it.

const TEXTURES := {
	&"gel": preload("res://assets/hud/gel.png"),
	&"hide": preload("res://assets/hud/hide.png"),
	&"iron_ore": preload("res://assets/hud/iron.png"),
	&"wayfarer_blade": preload("res://assets/equipment/sword.png"),
}
const STEP := 12.0
var items: Array[StringName] = []
var selected := false
var _projection_offset := Vector2.ZERO

func set_projection_offset(value: Vector2) -> void:
	if _projection_offset.is_equal_approx(value): return
	_projection_offset = value
	queue_redraw()

func configure(contents: Array[StringName]) -> void:
	if items == contents: return
	items.assign(contents)
	queue_redraw()

func highlight(value: bool) -> void:
	if value == selected: return
	selected = value
	queue_redraw()

func _ready() -> void:
	z_index = 3
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

func _draw() -> void:
	draw_set_transform(_projection_offset)
	for index in items.size():
		var id := items[index]
		var at := Vector2((float(index) - float(items.size() - 1) * 0.5) * STEP, -3)
		var color := Color("#b3d2c5")
		if id == &"spring_pearl": color = Color("#dfc7ed")
		if id == &"wayfarer_blade": color = Color("#e5c57f")
		var tile := Rect2(at - Vector2(6, 7), Vector2(12, 12))
		draw_rect(Rect2(tile.position + Vector2(1, 2), tile.size), Color("#0b1519b8"))
		draw_rect(tile, Color("#162329e8"))
		draw_rect(tile, Color("#f9e7ab") if selected else Color(color, 0.62), false)
		if TEXTURES.has(id):
			draw_texture_rect(TEXTURES[id], Rect2(tile.position + Vector2.ONE, Vector2(10, 10)), false)
		elif id == &"spring_pearl":
			draw_circle(at + Vector2(0, -1), 3.1, Color("#dfc7ed"))
			draw_rect(Rect2(at + Vector2(-2, -3), Vector2(2, 2)), Color("#fff4ff"))
		elif id == &"wolf_fang":
			draw_colored_polygon(PackedVector2Array([at + Vector2(-3, -4), at + Vector2(3, -4),
				at + Vector2(1, 1), at + Vector2(-2, 3)]), Color("#eee2ba"))
			draw_line(at + Vector2(-2, -2), at + Vector2(-2, 2), Color("#a98568"))
