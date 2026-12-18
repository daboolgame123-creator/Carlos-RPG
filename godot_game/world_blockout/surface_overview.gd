extends Control

var plan: RefCounted
var player: Node2D
const MAP := Rect2(170, 26, 304, 304)

func _ready() -> void:
	var title := Label.new()
	title.position = Vector2(170, 2)
	title.text = "خريطة تشخيص السطح   ·   M / Esc"
	title.add_theme_font_size_override("font_size", 14)
	add_child(title)
	var extent := Label.new()
	extent.position = Vector2(170, 332)
	extent.text = "75,000 × 75,000"
	add_child(extent)
	var legend := Label.new()
	legend.position = Vector2(484, 26)
	legend.add_theme_font_size_override("font_size", 11)
	legend.text = "برج إلزامي\nأبراج اختيارية\nالبوابة الشمالية"
	add_child(legend)

func _draw() -> void:
	draw_rect(Rect2(0, 0, 640, 360), Color("#172522"))
	draw_rect(MAP, Color("#375e6c"))
	var scale_factor: float = MAP.size.x / plan.bounds.size.x
	# Triangulate in world units. Thin deck boards can be sub-pixel on the map.
	draw_set_transform(MAP.position, 0.0, Vector2.ONE * scale_factor)
	for feature in plan.features:
		if feature.color.a > 0.0:
			draw_colored_polygon(feature.poly, feature.color)
	draw_set_transform(Vector2.ZERO)
	draw_rect(Rect2(577, 30, 6, 6), Color("#ec936f"))
	draw_rect(Rect2(577, 46, 6, 6), Color("#f2c789"))
	draw_arc(Vector2(580, 65), 4.5, 0.0, TAU, 16, Color("#ec936f"))
	for site in plan.sites.values():
		var mark: Vector2 = MAP.position + site.access_position * scale_factor
		match site.get("gate_role", ""):
			"mandatory": draw_rect(Rect2(mark - Vector2.ONE * 3.0, Vector2.ONE * 6.0), Color("#ec936f"))
			"optional": draw_rect(Rect2(mark - Vector2.ONE * 2.0, Vector2.ONE * 4.0), Color("#f2c789"))
			_: draw_circle(mark, 1.35, Color("#f5deaa"))
	draw_arc(MAP.position + plan.gate * scale_factor, 4.5, 0.0, TAU, 16, Color("#ec936f"))
	draw_circle(MAP.position + player.position * scale_factor, 3.2, Color("#ffffff"))
