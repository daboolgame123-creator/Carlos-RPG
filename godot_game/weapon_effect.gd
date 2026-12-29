extends Node2D

const GOLD := Color("#ffdc89")
const STEEL := Color("#d9dfdb")
const WOOD := Color("#9c643d")
const OUTLINE := Color("#232929")

var time_left := 0.0
var _weapon: StringName = &"sword"
var _facing := Vector2.DOWN
var _attack: StringName = &""
var _direction := Vector2.DOWN
var _tell := 0.0
var _duration := 0.0
var _reach := 0.0
var idle_reach := 39.0
var view_body_scale := 1.0
var view_ground_depth := 1.0

func _ready() -> void:
	name = "HeldWeapon"
	var actor := get_parent()
	if actor != null and actor.has_method("uses_classic_player_art"):
		actor.held_weapon_view = self

func set_reach(reach: float) -> void:
	if not is_equal_approx(idle_reach, reach):
		idle_reach = reach
		queue_redraw()

func sword_length() -> float:
	return maxf(10.0, idle_reach - 29.0)


func begin(id: StringName, aim: Vector2, duration: float, tell: float, reach: float) -> void:
	_attack = id
	_direction = aim
	_duration = duration
	time_left = duration
	_tell = tell
	_reach = reach
	queue_redraw()


func advance(delta: float, weapon: StringName, facing: Vector2) -> void:
	var redraw := _weapon != weapon or not _facing.is_equal_approx(facing) or time_left > 0.0
	_weapon = weapon
	_facing = facing
	time_left = maxf(0.0, time_left - delta)
	if redraw:
		queue_redraw()


func held_transform(pose: Dictionary) -> Transform2D:
	var direction := _direction if time_left > 0.0 else _facing
	var hand := Vector2(0,-11)+direction*9.0
	var angle := direction.angle()
	var actor := get_parent()
	if not pose.is_empty():
		if pose.action != &"idle" or pose.has("dagger_pair"):
			hand = pose.hand
			angle = pose.weapon_angle
		else:
			hand += actor.hit_feedback.offset()
	elif time_left > 0.0 and _attack == &"sword":
		angle += 1.1*sin(PI*(1.0-time_left/maxf(0.001,_duration)))
	if not pose.has("axe_heavy") and time_left > 0.0 and _attack == &"axe" and (actor == null or not actor.has_method("combat_pose") or actor.special_family == &""):
		var progress := 1.0-time_left/maxf(0.001,_duration)
		angle += lerpf(-1.3,1.1,progress)*(1.0-progress)
		hand = Vector2(0,-11)+Vector2.from_angle(angle)*9.0
		if actor != null and actor.has_method("render_combat_pose"): hand += actor.hit_feedback.offset()
	return Transform2D(angle, hand.round())

func _draw() -> void:
	var actor := get_parent()
	var pose: Dictionary = {}
	var bow_pose: Dictionary={}
	var axe_pose: Dictionary={}
	var spear_pose: Dictionary={}
	var dagger_pose: Dictionary={}
	var special_prepare:=false
	if actor!=null and actor.has_method("combat_pose"):
		pose=actor.render_combat_pose()
		if pose.roll: return
		special_prepare=actor.special_family!=&"" or (pose.has("sweep_phase") and pose.sweep_phase<pose.sweep_contact)
		if pose.has("bow_pull"): bow_pose=pose
		if pose.has("axe_heavy"): axe_pose=pose
		draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, view_ground_depth))
		if pose.has("hammer_landing"): _draw_hammer_impact(float(pose.hammer_landing))
		if pose.has("spear_focused"): spear_pose=pose
		if pose.has("dagger_focused"): dagger_pose=pose
		if pose.has("sweep_aim") and _weapon==&"sword":
			_draw_sword_sweep(pose)
	var view := Transform2D(Vector2(view_body_scale, 0), Vector2(0, view_body_scale), Vector2.ZERO)
	var grip := view * held_transform(pose)
	draw_set_transform_matrix(grip)
	match _weapon:
		&"spear":
			draw_line(Vector2(-13,0),Vector2(35,0),OUTLINE,4.0)
			draw_line(Vector2(-12,0),Vector2(34,0),WOOD,2.0)
			draw_colored_polygon(PackedVector2Array([Vector2(44,0),Vector2(32,-4),Vector2(32,4)]),OUTLINE)
			draw_colored_polygon(PackedVector2Array([Vector2(42,0),Vector2(33,-2.5),Vector2(33,2.5)]),GOLD if spear_pose.get("spear_focused",false) else STEEL)
			draw_rect(Rect2(29,-2,4,4),GOLD)
		&"dagger":
			var blade_length:=clampf(idle_reach-14.0,11.0,17.0)
			var tint: Color=GOLD if dagger_pose.get("dagger_focused",false) else STEEL
			if dagger_pose.get("dagger_pair",false):
				draw_set_transform_matrix(view * Transform2D(dagger_pose.offhand_angle, dagger_pose.support_hand.round()))
				_draw_dagger_blade(blade_length,tint)
				draw_set_transform_matrix(grip)
			_draw_dagger_blade(blade_length,tint)
		&"sword":
			draw_rect(Rect2(-2, -2, sword_length() + 4.0, 4), OUTLINE)
			draw_rect(Rect2(2, -1, sword_length(), 2), STEEL)
			draw_rect(Rect2(0, -3, 2, 6), GOLD)
		&"axe":
			draw_rect(Rect2(-7,-2,25,4),OUTLINE)
			draw_rect(Rect2(-6,-1,23,2),WOOD)
			# Broad double-faced hammer, not the former single-edged axe.
			draw_rect(Rect2(10,-8,12,16),OUTLINE)
			draw_rect(Rect2(11,-7,10,14),Color("#84949d"))
			draw_rect(Rect2(12,-7,8,3),STEEL)
			draw_rect(Rect2(12,4,8,3),Color("#596a72"))
			draw_rect(Rect2(14,-6,4,12),GOLD if axe_pose.get("axe_heavy",false) else Color("#a9b5b8"))
			draw_rect(Rect2(-5,-2,3,4),STEEL)
		&"bow":
			if bow_pose.is_empty():
				draw_arc(Vector2.ZERO,8.0,-1.15,1.15,10,WOOD,3.0)
				draw_line(Vector2(3,-7),Vector2(3,7),STEEL,1.0)
			else:
				var limbs:=PackedVector2Array([Vector2(-4,-10),Vector2(1,-7),Vector2(2,0),Vector2(1,7),Vector2(-4,10)])
				var third: bool=bow_pose.action in [&"bow_third_draw",&"bow_third_release"]
				var accent:=Color("#d96c60") if third else (GOLD if bow_pose.red else WOOD)
				draw_polyline(limbs,OUTLINE,5.0)
				draw_polyline(limbs,accent,3.0)
				var string:=Vector2(-float(bow_pose.bow_pull),0)
				draw_polyline(PackedVector2Array([limbs[0],string,limbs[4]]),STEEL,1.0)
				if bow_pose.nocked:
					var tip:=Vector2(10 if bow_pose.red else 6,0)
					var arrow_ink:=accent if bow_pose.red else STEEL
					draw_line(string,tip,arrow_ink,2.0)
					draw_colored_polygon(PackedVector2Array([tip+Vector2(3,0),tip+Vector2(-2,-2),tip+Vector2(-2,2)]),arrow_ink)
	if special_prepare:
		draw_polyline(PackedVector2Array([Vector2(-3,-7),Vector2(1,-10),Vector2(5,-7)]),OUTLINE,4.0)
		draw_polyline(PackedVector2Array([Vector2(-3,-7),Vector2(1,-10),Vector2(5,-7)]),GOLD,2.0)
	draw_set_transform(Vector2.ZERO)


func _draw_dagger_blade(blade_length: float,tint: Color) -> void:
	draw_rect(Rect2(-4,-2,6,4),OUTLINE)
	draw_rect(Rect2(-3,-1,4,2),WOOD)
	draw_rect(Rect2(0,-3,2,6),GOLD)
	draw_colored_polygon(PackedVector2Array([Vector2(1,-2.5),Vector2(blade_length-3,-2.5),Vector2(blade_length,0),Vector2(blade_length-3,2.5),Vector2(1,2.5)]),OUTLINE)
	draw_colored_polygon(PackedVector2Array([Vector2(2,-1.5),Vector2(blade_length-3,-1.5),Vector2(blade_length-1,0),Vector2(blade_length-3,1.5),Vector2(2,1.5)]),tint)

# The preview and fading contact arc use the actual equipped reach, not an
# independent damage timer. No full circle and no new dynamic cave lights.
func _draw_sword_sweep(pose: Dictionary) -> void:
	var aim: Vector2=pose.sweep_aim
	var phase: float=pose.sweep_phase
	var contact: float=pose.sweep_contact
	var radius:=idle_reach
	var start:=aim.angle()-PI*0.5
	var finish:=aim.angle()+PI*0.5
	var alpha:=0.25+0.30*smoothstep(0.0,contact,phase) if phase<contact else 0.85*(1.0-smoothstep(contact,0.92,phase))
	var edge:=Color(0.18,0.15,0.12,alpha*0.9)
	var light:=Color(1.0,0.88,0.55,alpha)
	var width:=1.5 if phase<contact else 4.0
	draw_arc(Vector2.ZERO,radius,start,finish,32,edge,width+2.0)
	draw_arc(Vector2.ZERO,radius,start,finish,32,light,width)
	if phase<contact:
		for angle in [start,finish]:
			var dir:=Vector2.from_angle(angle)
			draw_line(dir*(radius-5.0),dir*radius,light,2.0)
	else:
		draw_arc(Vector2.ZERO,maxf(1.0,radius-5.0),start,finish,32,Color(1.0,0.96,0.82,alpha*0.45),2.0)

# The landing ring appears only during the planted interval, so its center
# is the real impact point. No lingering player-following damage circle.
func _draw_hammer_impact(t: float) -> void:
	if t>=0.26: return
	var radius:=_reach
	var alpha:=0.90*(1.0-t/0.26)
	draw_arc(Vector2.ZERO,radius,0.0,TAU,40,Color(0.15,0.12,0.10,alpha),5.0)
	draw_arc(Vector2.ZERO,radius,0.0,TAU,40,Color(1.0,0.77,0.39,alpha),2.0)
	draw_arc(Vector2.ZERO,radius*lerpf(0.42,0.96,t/0.26),0.0,TAU,32,Color(1.0,0.9,0.62,alpha*0.6),2.0)
	for i in range(8):
		var d:=Vector2.from_angle(float(i)*TAU/8.0)
		draw_line(d*radius*0.18,d*radius*0.65,Color(0.26,0.18,0.13,alpha),2.0)
