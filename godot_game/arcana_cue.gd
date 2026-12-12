extends Node2D
## Temporary presentation only, no physics contacts or imported assets.
var _t:=0.0
var _from:=Vector2.ZERO
var _to:=Vector2.ZERO
var _color:=Color.WHITE
var enhance_color:=Color.TRANSPARENT
var caster: Node2D

func flash(from: Vector2,to: Vector2,color: Color) -> void:
	_from=from
	_to=to
	_color=color
	_t=0.23
	queue_redraw()

func advance(delta: float,color: Color) -> void:
	if _t<=0.0 and enhance_color==color and color.a==0.0: return
	_t=maxf(0.0,_t-delta)
	enhance_color=color
	queue_redraw()

func _draw() -> void:
	if enhance_color.a>0.0 and is_instance_valid(caster):
		var center:=to_local(caster.global_position)+Vector2(0,-2)
		draw_arc(center,10.0,0.4,2.9,10,enhance_color,1.0)
	if _t<=0.0: return
	var tint:=Color(_color,clampf(_t/0.23,0.0,1.0))
	var point:=to_local(_from)
	var target:=to_local(_to)
	if point.distance_squared_to(target)>1.0:
		draw_line(point,target,Color(0.12,0.10,0.16,tint.a),5.0)
		draw_line(point,target,tint,2.0)
		draw_circle(target,4.0,tint)
		draw_circle(target,2.0,Color(1.0,1.0,0.92,tint.a))
	else:
		var radius:=8.0+20.0*(0.23-_t)
		draw_arc(point,radius,0.0,TAU,20,Color(0.12,0.10,0.16,tint.a),4.0)
		draw_arc(point,radius,0.0,TAU,20,tint,2.0)
