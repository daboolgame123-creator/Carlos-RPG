extends Node2D
## Small original pixel-art clue. Geometry stays unchanged: low loose
## stones and an inset box do not block traversal. The save owns state.
const ID:=&"wind_cache"
const POINT:=Vector2(330,-271)
var revealed:=false
var opened:=false

func set_cache_state(known: bool,empty: bool) -> void:
	if revealed==known and opened==empty: return
	revealed=known
	opened=empty
	queue_redraw()

func _draw() -> void:
	# Ground contact shadow and fallen irregular stonework.
	draw_colored_polygon(PackedVector2Array([Vector2(-17,4),Vector2(-10,-3),Vector2(14,-1),Vector2(19,6),Vector2(9,10),Vector2(-13,8)]),Color("#405b48"))
	for piece in [Vector2(-12,1),Vector2(10,3),Vector2(-5,-6)]:
		draw_colored_polygon(PackedVector2Array([piece+Vector2(-5,2),piece+Vector2(-3,-4),piece+Vector2(3,-5),piece+Vector2(6,0),piece+Vector2(4,4)]),Color("#53665b"))
		draw_colored_polygon(PackedVector2Array([piece+Vector2(-3,-4),piece+Vector2(3,-5),piece+Vector2(5,-1),piece+Vector2(-4,0)]),Color("#a0a58b"))
		draw_rect(Rect2(piece+Vector2(-3,-2),Vector2(4,1)),Color("#7a9367"))
	if not revealed:
		# Uneven capstone with one readable dark fissure, no glowing arrow.
		draw_colored_polygon(PackedVector2Array([Vector2(-10,1),Vector2(-9,-6),Vector2(-2,-10),Vector2(9,-7),Vector2(12,-1),Vector2(7,4),Vector2(-6,4)]),Color("#68786a"))
		draw_colored_polygon(PackedVector2Array([Vector2(-9,-6),Vector2(-2,-10),Vector2(9,-7),Vector2(6,-3),Vector2(-7,-2)]),Color("#a8ad94"))
		draw_polyline(PackedVector2Array([Vector2(-1,-8),Vector2(-3,-5),Vector2(1,-4),Vector2(0,0),Vector2(4,3)]),Color("#35473e"),1.0)
		draw_rect(Rect2(-8,-4,3,2),Color("#789260"))
		return
	# A little recessed wooden chest. Open/closed is visually distinct.
	draw_rect(Rect2(-9,-5,18,12),Color("#3c4238"))
	draw_rect(Rect2(-7,-3,14,8),Color("#94734d"))
	for x in [-6,4]: draw_rect(Rect2(x,-5,2,11),Color("#777b70"))
	if opened:
		draw_rect(Rect2(-8,-12,16,7),Color("#654f3b"))
		draw_rect(Rect2(-8,-12,16,2),Color("#9b805e"))
		draw_rect(Rect2(-6,-4,12,4),Color("#2b3630"))
	else:
		draw_rect(Rect2(-8,-8,16,6),Color("#b09666"))
		draw_rect(Rect2(-8,-8,16,1),Color("#d0b684"))
		draw_rect(Rect2(-2,-4,4,4),Color("#d3bb77"))
