extends Node2D
## Pure presentation: no ownership of charge, clocks, costs or save data.
const Actor=preload("res://actor.gd")
const WIDTH:=20
const HEIGHT:=4
const INNER_WIDTH:=18
const OUTLINE:=Color("#142126")
const TRACK:=Color("#4a5957")
const CHARGE:=Color("#8eb8ad")
const READY:=Color("#f1d18a")
var displayed_points:=0

func _ready() -> void:
	z_index=17
	var ink:=CanvasItemMaterial.new()
	ink.light_mode=CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material=ink
	hide()

static func anchor_for(pose: Dictionary,moving: bool) -> Vector2:
	# Bound the actual head/cap under the same body transform used by
	# Actor._draw. Keep a steady idle height and lift only when necessary.
	var pose_scale: Vector2=pose.scale
	var head_box:=Rect2(-6,-32.0-(1.0 if moving else 0.0),12,15)
	if pose.roll:
		pose_scale.x*=float(pose.roll_side)
		var head: Vector2=pose.joints.head
		head_box=Rect2(head+Vector2(-6,-8),Vector2(12,14))
	var head_transform:=Transform2D(float(pose.angle),pose_scale,0.0,pose.body)
	var top:=INF
	for corner: Vector2 in [head_box.position,Vector2(head_box.end.x,head_box.position.y),head_box.end,Vector2(head_box.position.x,head_box.end.y)]:
		top=minf(top,(head_transform*corner).y)
	return Vector2(0.0,minf(-38.0,floorf(top-6.0)))

func fill_width() -> int:
	return floori(float(displayed_points)*float(INNER_WIDTH)/100.0)

func fill_color() -> Color:
	return READY if displayed_points==100 else CHARGE

func sync_charge(points: int,actor: Actor) -> void:
	var next:=clampi(points,0,100)
	if next!=displayed_points:
		displayed_points=next
		queue_redraw()
	var anchor:=anchor_for(actor.render_combat_pose(),actor.moving)
	if position!=anchor: position=anchor
	show()

func _draw() -> void:
	draw_rect(Rect2(-10,-2,WIDTH,HEIGHT),OUTLINE)
	draw_rect(Rect2(-9,-1,INNER_WIDTH,2),TRACK)
	var fill:=fill_width()
	if fill>0: draw_rect(Rect2(-9,-1,fill,2),fill_color())
