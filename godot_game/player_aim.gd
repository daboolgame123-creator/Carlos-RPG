extends Node2D
## Transient pointer adapter. Viewport coordinates are converted at the
## current camera transform. No target lookup or persisted input state.
const MARKER_DISTANCE:=33.0
const DEADZONE:=3.0
var active:=false
var screen_position:=Vector2.ZERO
var directional:=false
var stick_heading:=Vector2.ZERO
var committed:=false
var assisted:=false

func _ready() -> void:
	z_index=16
	var ink:=CanvasItemMaterial.new()
	ink.light_mode=CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material=ink
	hide()

func observe(point: Vector2) -> void:
	if not point.is_finite(): return
	screen_position=point
	directional=false
	stick_heading=Vector2.ZERO
	active=true

func observe_direction(value: Vector2) -> void:
	if not value.is_finite() or value.is_zero_approx(): return
	directional=true
	stick_heading=value.normalized()
	active=true

func clear() -> void:
	active=false
	directional=false
	stick_heading=Vector2.ZERO
	screen_position=Vector2.ZERO
	if committed or assisted:
		committed=false
		assisted=false
		queue_redraw()
	hide()

func heading(canvas: Transform2D,origin: Vector2,fallback: Vector2) -> Vector2:
	if not active: return fallback
	if directional: return stick_heading
	var offset:=canvas.affine_inverse()*screen_position-origin
	if not offset.is_finite() or offset.length_squared()<DEADZONE*DEADZONE: return fallback
	return offset.normalized()

func sync_marker(origin: Vector2,desired: Vector2,locked: bool,candidate:=false) -> void:
	if not active or desired.is_zero_approx() or not desired.is_finite():
		hide()
		return
	global_position=origin+desired.normalized()*MARKER_DISTANCE
	rotation=desired.angle()
	var hint:=candidate and not locked
	if committed!=locked or assisted!=hint:
		committed=locked
		assisted=hint
		queue_redraw()
	show()

func _draw() -> void:
	# Gold: committed. Pale green: free. Blue with a filled pixel tip:
	# a presently eligible bow candidate (not an automatic hit).
	var points:=PackedVector2Array([Vector2(-4,-4),Vector2(1,0),Vector2(-4,4)])
	draw_polyline(points,Color("#20292f"),3.0)
	var ink:=Color("#edcf83") if committed else (Color("#8fe0ff") if assisted else Color("#cde6db"))
	draw_polyline(points,ink,1.0)
	if assisted:
		draw_rect(Rect2(2,-2,4,4),Color("#20292f"))
		draw_rect(Rect2(3,-1,2,2),ink)
