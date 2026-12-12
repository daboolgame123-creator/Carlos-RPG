extends RefCounted

const OVERLAYS := {
	&"oak": [preload("res://assets/p8r_landscape/oak.png"), Vector2(28,126)],
	&"forest": [preload("res://assets/p8r_landscape/forest.png"), Vector2(350,65)],
	&"wind": [preload("res://assets/p8r_landscape/wind.png"), Vector2(188,102)],
}

static func mount(region: StringName, terrain: Node2D) -> void:
	if not OVERLAYS.has(region): return
	var detail := Sprite2D.new()
	detail.name = "SliceLandscapeDetail"
	detail.texture = OVERLAYS[region][0]
	detail.position = OVERLAYS[region][1]
	detail.centered = false
	detail.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	terrain.add_child(detail)
