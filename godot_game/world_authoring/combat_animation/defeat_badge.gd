extends Control
const View = preload("view.gd")
const HOLD := 0.90
var left := 0.0
var direction := 0

func show_fall(row: int) -> void:
	direction = row
	left = HOLD
	queue_redraw()

func advance(delta: float) -> void:
	if left <= 0.0:
		return
	left = maxf(0.0,left-delta)
	queue_redraw()

func _draw() -> void:
	if left <= 0.0:
		return
	var t := smoothstep(0.0,0.33,HOLD-left)
	draw_rect(Rect2(0,0,176,72),Color("#18232bea"))
	draw_rect(Rect2(0,0,176,72),Color("#a47c54"),false,1)
	var font := ThemeDB.fallback_font
	draw_string(font,Vector2(10,17),"سقوط عند وصول الصحة إلى صفر",HORIZONTAL_ALIGNMENT_LEFT,-1,10,Color("#f0e1c1"))
	draw_set_transform(Vector2(88,53),lerpf(0.0,1.53,t),Vector2.ONE*0.5)
	draw_texture_rect_region(View.CELLS,Rect2(-32,-54,64,96),View.region(View.FALL,direction))
	draw_set_transform(Vector2.ZERO)
