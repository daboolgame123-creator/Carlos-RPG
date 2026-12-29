extends Node2D
## Disposable test geometry, kept outside the region grid and all save data.

const RestCampfire = preload("res://rest_campfire.gd")
const FLAGSTONE = preload("res://assets/p8_bridge/stone.png")
const FLOOR = preload("res://assets/p9_nature/terrain/forest_floor.png")
const ARCH = preload("res://assets/p8_bridge/ruins_arch.png")
const ORIGIN := Vector2(16384, 16384)
const ARRIVAL := Vector2(284, 366)
const EXIT := Vector2(234, 374)
const FIRE := Vector2(332, 365)
const STAIRS := Vector2(284, 48)
const AREA := Rect2(16, 16, 536, 388)
const TITLES := ["ساحة المبارزة", "ممرات المجموعة", "قاعة الحارس"]
const COLORS := [Color("#53877e"), Color("#8584b4"), Color("#b87959")]
const WALLS := [
	[Rect2(116, 158, 38, 76), Rect2(414, 158, 38, 76)],
	[Rect2(88, 110, 173, 30), Rect2(307, 110, 173, 30),
		Rect2(192, 215, 42, 107), Rect2(334, 215, 42, 107)],
	[Rect2(80, 119, 55, 48), Rect2(433, 119, 55, 48),
		Rect2(80, 236, 55, 48), Rect2(433, 236, 55, 48)],
]
const ROSTERS := [
	[[&"fast", Vector2(284, 151)]],
	[[&"warrior", Vector2(284, 167)], [&"fast", Vector2(126, 194)],
		[&"heavy", Vector2(444, 192)]],
	[[&"boss", Vector2(284, 118)]],
]

var floor_index := -1
const DUELS := [&"fast", &"warrior", &"heavy"]
var cleared := false
var blockers: Array[Rect2] = []


func build(index: int) -> void:
	floor_index = index
	position = ORIGIN
	z_index = -2
	var boundary := StaticBody2D.new()
	boundary.collision_layer = 1
	boundary.collision_mask = 0
	add_child(boundary)
	for wall: Rect2 in [Rect2(0, 0, 568, 16), Rect2(0, 404, 568, 16),
			Rect2(0, 16, 16, 388), Rect2(552, 16, 16, 388)]:
		_add_collision(boundary, wall)
	for wall: Rect2 in WALLS[index]:
		_add_collision(boundary, wall)
		blockers.append(Rect2(ORIGIN + wall.position, wall.size))
	var fire := RestCampfire.new()
	fire.position = FIRE
	fire.z_index = 2
	add_child(fire)
	queue_redraw()


func set_cleared(value: bool) -> void:
	if cleared == value:
		return
	cleared = value
	queue_redraw()


func _add_collision(body: StaticBody2D, wall: Rect2) -> void:
	var shape := RectangleShape2D.new()
	shape.size = wall.size
	var collider := CollisionShape2D.new()
	collider.position = wall.get_center()
	collider.shape = shape
	body.add_child(collider)


func _draw() -> void:
	if floor_index < 0:
		draw_texture_rect(ARCH, Rect2(-25, -42, 50, 44), false)
		return
	var tint: Color = COLORS[floor_index]
	draw_rect(Rect2(0, 0, 568, 420), Color("#1a2028"))
	draw_texture_rect(FLOOR, AREA, true, tint.lerp(Color("#7d8c9d"), 0.75))
	draw_rect(AREA, tint.darkened(0.28), false, 2)
	draw_rect(Rect2(170, 341, 228, 56), tint.darkened(0.56))
	draw_rect(Rect2(170, 341, 228, 56), tint.darkened(0.22), false)
	for entry: Array in ROSTERS[floor_index]:
		draw_arc(entry[1], 15, 0.0, TAU, 24, tint.darkened(0.22))
	for wall: Rect2 in WALLS[floor_index]:
		draw_rect(Rect2(wall.position + Vector2(3, 5), wall.size), Color("#1b222a"))
		draw_texture_rect(FLAGSTONE, wall, true, tint.lightened(0.24))
		draw_rect(Rect2(wall.position, Vector2(wall.size.x, 5)), tint)
		draw_rect(wall, Color("#161d25"), false, 2)
	_draw_gate(EXIT, tint, true)
	_draw_gate(STAIRS, Color("#89cda9") if cleared else Color("#aa685f"), cleared)


func _draw_gate(point: Vector2, tint: Color, opened: bool) -> void:
	draw_texture_rect(ARCH, Rect2(point + Vector2(-24, -38), Vector2(48, 42)), false, tint.lightened(0.38))
	if not opened:
		for offset in [-7, 0, 7]:
			draw_line(point + Vector2(offset, -17), point + Vector2(offset, 2), tint, 2)
