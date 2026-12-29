extends CharacterBody2D

signal motion_changed
signal damaged(amount: int)
signal combat_pose_changed

const P8B2Art = preload("res://presentation/p8b2_actor_art.gd")
const ClassicHero = preload("res://presentation/classic_hero_art.gd")
const DamageNumbers = preload("res://damage_numbers.gd")
const HorseView = preload("res://horse_view.gd")
const Pose = preload("res://combat_pose.gd")
const SwordCombo = preload("res://sword_combo.gd")
const HitFeedback = preload("res://hit_feedback.gd")
var hit_feedback := HitFeedback.new()
var _hit_spark_view: Node2D
var held_weapon_view: Node2D
var body_ink_mesh: ArrayMesh
var damage_numbers: Node2D
var strike_reach := 26.0
var mounted := false
var _bridge_figure := false
var _p8b3_visibility_tint := Color.WHITE
var _hero_cycle := 0.0
var _hero_motion := 0.0
var _hero_sprint := 0.0
var _hero_heading := Vector2.DOWN
var _hero_breath := 0
var _hero_breath_time := 0.0

# A rendering-only midtone lift on the player's material. Keep local/global
# night lighting intact; no silhouette stroke or shader light is introduced.
func use_p8b3_visibility(night: float, canopy: float) -> void:
	var tint_value := P8B2Art.visibility_tint(night,canopy)
	if tint_value==_p8b3_visibility_tint: return
	_p8b3_visibility_tint=tint_value
	if _bridge_figure or role==ROLE_PLAYER: queue_redraw()

func use_bridge_figure(value: bool) -> void:
	if _bridge_figure==value: return
	_bridge_figure=value
	queue_redraw()
# Developer flags are runtime-only and never part of snapshots.
var test_no_death:=false
var test_freeze_movement:=false

func set_mounted(value: bool) -> void:
	if mounted == value: return
	mounted = value
	var feet := get_child(0) as CollisionShape2D
	(feet.shape as CircleShape2D).radius = 10.0 if mounted else 7.0
	queue_redraw()

const ROLE_PLAYER := &"player"
const ROLE_WOLF := &"wolf"
const WALK := 108.0
const RUN := 180.0

var role: StringName
var tint := Color("#417d9b")
var light := Color("#77c2c3")
var facing := Vector2.DOWN
var moving := false
var running := false
var dodging := false
var sidestep_direction:=Vector2.ZERO
var sword_guard_direction := Vector2.ZERO
var _guard_progress:=0.0
var special_family: StringName=&""
var special_direction:=Vector2.ZERO
var special_reach:=0.0
var special_cone:=0.0
var special_progress:=0.0
var roll_progress:=0.0
var sword_time:=0.0
var sword_duration:=0.24
var sword_aim:=Vector2.DOWN
var equipped_view: StringName=&"sword"
var _combo_move:=0
var _combo_version:=1
var _combo_progress:=0.0
var _combo_aim:=Vector2.ZERO
# Presentation-only contact hold; never part of a saved or gameplay clock.
const SWORD_CONTACT_SETTLE:=0.075
var _sword_contact_move:=0
var _sword_contact_age:=0.0
var _sword_contact_hold:=0.0
var _bow_action: StringName=&""
var _bow_aim:=Vector2.ZERO
var _bow_progress:=0.0
var _axe_action: StringName=&""
var _axe_aim:=Vector2.ZERO
var _axe_progress:=0.0
var _spear_action: StringName=&""
var _spear_aim:=Vector2.ZERO
var _spear_progress:=0.0
var _dagger_action: StringName=&""
var _dagger_aim:=Vector2.ZERO
var _dagger_progress:=0.0

func set_combat_presentation(weapon: StringName,attack_time: float,duration: float,aim: Vector2,special_t: float,roll_t: float) -> void:
	if weapon==equipped_view and attack_time==sword_time and duration==sword_duration and aim==sword_aim and special_t==special_progress and roll_t==roll_progress: return
	if weapon!=equipped_view: hit_feedback.spear_intercept_aim=Vector2.ZERO
	equipped_view=weapon
	sword_time=attack_time
	sword_duration=duration
	sword_aim=aim
	special_progress=special_t
	roll_progress=roll_t
	queue_redraw()
	combat_pose_changed.emit()

func set_sword_combo_presentation(move: int, progress_value: float, aim: Vector2,version:=1) -> void:
	if move!=_combo_move and move!=_sword_contact_move: clear_sword_contact()
	if move==_combo_move and progress_value==_combo_progress and aim==_combo_aim and version==_combo_version: return
	_combo_version=version
	_combo_move=move
	_combo_progress=progress_value
	_combo_aim=aim
	queue_redraw()
	combat_pose_changed.emit()

func set_bow_presentation(action: StringName,aim: Vector2,progress_value: float) -> void:
	var t:=clampf(progress_value,0.0,1.0)
	if action==_bow_action and aim==_bow_aim and t==_bow_progress: return
	_bow_action=action
	_bow_aim=aim
	_bow_progress=t
	queue_redraw()
	combat_pose_changed.emit()

func set_axe_presentation(action: StringName,aim: Vector2,progress_value: float) -> void:
	var t:=clampf(progress_value,0.0,1.0)
	if action==_axe_action and aim==_axe_aim and t==_axe_progress: return
	_axe_action=action
	_axe_aim=aim
	_axe_progress=t
	queue_redraw()
	combat_pose_changed.emit()

func set_spear_presentation(action: StringName,aim: Vector2,progress_value: float) -> void:
	var t:=clampf(progress_value,0.0,1.0)
	if action==_spear_action and aim==_spear_aim and t==_spear_progress: return
	_spear_action=action
	_spear_aim=aim
	_spear_progress=t
	queue_redraw()
	combat_pose_changed.emit()

func set_dagger_presentation(action: StringName,aim: Vector2,progress_value: float) -> void:
	var t:=clampf(progress_value,0.0,1.0)
	if action==_dagger_action and aim==_dagger_aim and t==_dagger_progress: return
	_dagger_action=action
	_dagger_aim=aim
	_dagger_progress=t
	queue_redraw()
	combat_pose_changed.emit()

# Observable normal-sword follow-through pointed away from this enemy.
# Never expose input, buffered commands, future contacts or hidden resources.
func visible_sword_opening(toward_enemy: Vector2) -> bool:
	if equipped_view!=&"sword" or _combo_move<1 or _combo_move>=SwordCombo.FOCUS or dodging or not sword_guard_direction.is_zero_approx(): return false
	var contact: float=SwordCombo.MOVES[_combo_move-1].contact
	return _combo_progress>=contact+0.08 and _combo_aim.dot(toward_enemy.normalized())<0.20

func combat_pose() -> Dictionary:
	if sidestepping(): return Pose.dagger_sidestep(facing,sidestep_direction,roll_progress)
	if dodging: return Pose.sample(Pose.ROLL,facing,roll_progress)
	if not sword_guard_direction.is_zero_approx():
		if equipped_view==&"axe": return Pose.hammer_brace(sword_guard_direction)
		if equipped_view==&"spear": return Pose.spear_intercept(sword_guard_direction,_guard_progress)
		return Pose.sample(Pose.GUARD,sword_guard_direction,0.0)
	if equipped_view==&"bow" and _bow_action!=&"":
		var pose:=Pose.archer(_bow_action,_bow_aim,_bow_progress)
		pose.hand=pose.bow
		pose.support_hand=pose.string if pose.nocked else Vector2(0,-12)+pose.body-pose.aim*lerpf(7.0,2.0,pose.progress)
		if _bow_action==Pose.BOW_RELOAD:
			var reach:=sin(PI*float(pose.progress))
			pose.support_hand=Vector2(0,-12)-Vector2(pose.aim)*lerpf(2.0,12.0,reach)+Vector2(0,-6.0*reach)
		pose.weapon_angle=pose.aim.angle()
		pose.roll=false
		pose.bow_pull=(pose.bow-pose.string).length()
		return pose
	if equipped_view==&"axe" and _axe_action!=&"": return Pose.axe(_axe_action,_axe_aim,_axe_progress)
	if equipped_view==&"spear" and _spear_action!=&"": return Pose.spear(_spear_action,_spear_aim,_spear_progress)
	if equipped_view==&"spear" and hit_feedback.active() and not hit_feedback.spear_intercept_aim.is_zero_approx() and hit_feedback.elapsed<Pose.SPEAR_INTERCEPT_CONTACT_TIME:
		return Pose.spear_intercept_contact(hit_feedback.spear_intercept_aim,hit_feedback.elapsed/Pose.SPEAR_INTERCEPT_CONTACT_TIME)
	if equipped_view==&"dagger" and _dagger_action!=&"": return Pose.dagger(_dagger_action,_dagger_aim,_dagger_progress)
	if special_family!=&"": return Pose.sample(Pose.SPECIAL,special_direction,special_progress)
	if equipped_view==&"sword" and _combo_move>0: return SwordCombo.sample_pose(_combo_move,_combo_aim,_combo_progress,_combo_version)
	if equipped_view==&"sword" and sword_time>0.0: return Pose.sample(Pose.SWORD,sword_aim,1.0-sword_time/maxf(0.001,sword_duration))
	if swing>0.0 and equipped_view in [&"sword",&"axe",&"spear"]: return Pose.sample(Pose.SWORD,attack_facing,1.0-swing/0.24)
	if equipped_view==&"dagger": return Pose.dagger(Pose.IDLE,facing,0.0)
	return Pose.sample(Pose.IDLE,facing,0.0)

# Begin only on a confirmed ordinary sword contact. Multiple targets in
# the same sweep cannot extend the effect beyond the strongest cue.
func begin_sword_contact(move: int,style: StringName) -> void:
	if move<1 or move>=SwordCombo.FOCUS: return
	var hold:=0.025 if style==HitFeedback.ARMOR else (0.05 if move==3 else 2.0/60.0)
	_sword_contact_hold=maxf(_sword_contact_hold,hold) if _sword_contact_move==move and _sword_contact_age==0.0 else hold
	_sword_contact_move=move
	_sword_contact_age=0.0
	queue_redraw()
	combat_pose_changed.emit()

func clear_sword_contact() -> void:
	if _sword_contact_move==0: return
	_sword_contact_move=0
	_sword_contact_age=0.0
	_sword_contact_hold=0.0
	queue_redraw()
	combat_pose_changed.emit()

func sword_contact_visible() -> bool:
	return _sword_contact_move>0 and _combo_move==_sword_contact_move and equipped_view==&"sword" and not dodging and sword_guard_direction.is_zero_approx() and hp>0

func sword_visual_progress() -> float:
	if not sword_contact_visible(): return _combo_progress
	var contact: float=SwordCombo.MOVES[_combo_move-1].contact
	var blend:=smoothstep(0.0,SWORD_CONTACT_SETTLE,maxf(0.0,_sword_contact_age-_sword_contact_hold))
	return lerpf(contact,maxf(contact,_combo_progress),blend)

# Add visual recoil without changing the authoritative combat pose or actor position.
func render_combat_pose() -> Dictionary:
	var pose:=combat_pose()
	if sword_contact_visible():
		pose= SwordCombo.sample_pose(_combo_move,_combo_aim,sword_visual_progress())
	var recoil:=hit_feedback.offset()
	pose.body+=recoil
	pose.hand+=recoil
	if pose.has("support_hand"): pose.support_hand+=recoil
	return pose

func hit_color(base: Color) -> Color:
	return hit_feedback.color(base,flash)

func advance_hit_feedback(delta: float) -> void:
	if _sword_contact_move>0:
		_sword_contact_age+=delta
		if _sword_contact_age>=_sword_contact_hold+SWORD_CONTACT_SETTLE: clear_sword_contact()
		else:
			queue_redraw()
			combat_pose_changed.emit()
	if hit_feedback.advance(delta):
		_sync_hit_sparks()
		queue_redraw()
		if role==ROLE_PLAYER: combat_pose_changed.emit()

func clear_hit_feedback() -> void:
	clear_sword_contact()
	hit_feedback.clear()
	_sync_hit_sparks()
	queue_redraw()
	if role==ROLE_PLAYER: combat_pose_changed.emit()

var _projected_pixel_view := false
var _projected_pixel_offset := Vector2.ZERO
var _projected_pixel_scale := 1.0


func set_projected_pixel_view(offset: Vector2, size: float, color: Color) -> void:
	_projected_pixel_view = true
	_projected_pixel_offset = offset
	_projected_pixel_scale = size
	_p8b3_visibility_tint = color
	queue_redraw()


func set_projected_feedback(offset: Vector2) -> void:
	if is_instance_valid(damage_numbers):
		damage_numbers.position = offset
	if is_instance_valid(_hit_spark_view):
		_hit_spark_view.position = offset


func paint_transform(origin := Vector2.ZERO, angle := 0.0, scale_value := Vector2.ONE) -> void:
	draw_set_transform(_projected_pixel_offset + origin * _projected_pixel_scale,
		angle, scale_value * _projected_pixel_scale)


func body_transform(origin:=Vector2.ZERO,angle:=0.0,scale_value:=Vector2.ONE) -> void:
	paint_transform(origin+hit_feedback.offset(),angle,scale_value)

# Lazily create one small local canvas per struck actor. The particles
# alone are unshaded; neither the actor nor the cave lighting is changed.
# Dark outlines and bright cores remain readable on both light and dark stone.
func _sync_hit_sparks() -> void:
	var visible_sparks: bool=hit_feedback.active() and not hit_feedback.direction.is_zero_approx()
	if not visible_sparks:
		if is_instance_valid(_hit_spark_view):
			_hit_spark_view.hide()
		return
	if not is_instance_valid(_hit_spark_view):
		_hit_spark_view=Node2D.new()
		_hit_spark_view.name="HitSparks"
		_hit_spark_view.z_index=1
		var ink:=CanvasItemMaterial.new()
		ink.light_mode=CanvasItemMaterial.LIGHT_MODE_UNSHADED
		_hit_spark_view.material=ink
		add_child(_hit_spark_view)
		_hit_spark_view.draw.connect(_paint_hit_sparks)
	_hit_spark_view.show()
	_hit_spark_view.queue_redraw()

func _paint_hit_sparks() -> void:
	for spark in hit_feedback.sparks():
		var rect:=Rect2(spark.position,Vector2.ONE*float(spark.size))
		var edge:=Color("#25252c")
		edge.a=float(spark.color.a)*0.85
		_hit_spark_view.draw_rect(rect.grow(1.0),edge)
		_hit_spark_view.draw_rect(rect,spark.color)

func show_special(family: StringName,direction: Vector2,reach: float,cone: float) -> void:
	if family==special_family and direction==special_direction and reach==special_reach and cone==special_cone: return
	special_family=family
	special_direction=direction
	special_reach=reach
	special_cone=cone
	queue_redraw()
	combat_pose_changed.emit()

func show_sword_guard(active: bool, direction: Vector2,progress:=0.0) -> void:
	var next := direction if active else Vector2.ZERO
	var t:=clampf(progress,0.0,1.0) if active and equipped_view==&"spear" else 0.0
	if active: hit_feedback.spear_intercept_aim=Vector2.ZERO
	if next==sword_guard_direction and t==_guard_progress: return
	sword_guard_direction=next
	_guard_progress=t
	queue_redraw()
	combat_pose_changed.emit()

func sidestepping() -> bool:
	return dodging and not sidestep_direction.is_zero_approx()

func show_dodge(value: bool,lateral:=Vector2.ZERO) -> void:
	var next: Vector2=lateral if value else Vector2.ZERO
	if dodging==value and sidestep_direction==next: return
	dodging=value
	if value: hit_feedback.spear_intercept_aim=Vector2.ZERO
	sidestep_direction=next
	queue_redraw()
	combat_pose_changed.emit()
var stride := 0.0
var swing := 0.0
var attack_facing := Vector2.DOWN
var flash := 0.0
var max_hp := 5
var hp := 5
var home := Vector2.ZERO
# Optional movement policy for an isolated authored scene.
var ground_motion: Callable
var authored_figure := false

func _ready() -> void:
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING
	collision_layer = 4 if role == ROLE_WOLF else 2
	collision_mask = 1 if role != ROLE_PLAYER else 5
	var feet := CollisionShape2D.new()
	var shape := CircleShape2D.new()
	shape.radius = 8.0 if role == ROLE_WOLF else 7.0
	feet.shape = shape
	add_child(feet)
	home = position
	queue_redraw()

func face_aim(heading: Vector2) -> void:
	if not heading.is_finite() or heading.is_zero_approx(): return
	var next:=heading.normalized()
	if facing.is_equal_approx(next): return
	facing=next
	queue_redraw()
	if role==ROLE_PLAYER: combat_pose_changed.emit()

func drive(direction: Vector2, speed: float, delta: float, sprinting:=false, travel_scale := 1.0) -> void:
	if test_freeze_movement:
		direction=Vector2.ZERO
		speed=0.0
	var before := position
	velocity = direction * speed * travel_scale
	if not direction.is_zero_approx():
		facing = direction.normalized()
	if ground_motion.is_valid():
		ground_motion.call(self, delta)
	else:
		move_and_slide()
	var traveled := position.distance_to(before)
	var was_moving := moving
	moving = traveled > 0.04
	if moving != was_moving:
		motion_changed.emit()
	running = sprinting or speed >= RUN
	stride = fposmod(stride + traveled / travel_scale, 24.0) if moving else 0.0
	if role == ROLE_PLAYER and not mounted and not _bridge_figure:
		_advance_hero_art((position - before) / travel_scale, delta)
	var was_animated := swing > 0.0 or flash > 0.0
	swing = maxf(0.0, swing - delta)
	flash = maxf(0.0, flash - delta)
	if moving or was_moving or was_animated or not direction.is_zero_approx():
		queue_redraw()
	if role==ROLE_PLAYER and was_animated: combat_pose_changed.emit()

func _advance_hero_art(travel: Vector2, delta: float) -> void:
	var was_blending := _hero_motion > 0.0
	_hero_motion = move_toward(_hero_motion, 1.0 if moving and not dodging else 0.0, delta * 9.0)
	_hero_sprint = move_toward(_hero_sprint, 1.0 if running and not dodging else 0.0, delta * 9.0)
	if moving and not dodging:
		_hero_heading = travel.normalized()
		_hero_cycle = fposmod(_hero_cycle + travel.length() / lerpf(30.0, 40.0, _hero_sprint), 1.0)
	_hero_breath_time = fposmod(_hero_breath_time + delta, 2.6)
	var breath := 1 if sin(_hero_breath_time * TAU / 2.6) > 0.35 else 0
	if was_blending or breath != _hero_breath: queue_redraw()
	_hero_breath = breath

func uses_classic_player_art() -> bool:
	return role == ROLE_PLAYER and not _bridge_figure

func show_defeat_pose() -> void:
	if uses_classic_player_art(): ClassicHero.leave_defeat_pose(self)

func add_nameplate(display_name: String, font: Font) -> Label:
	var label := Label.new()
	label.name = "Nameplate"
	# World coordinates must not mirror with the UI locale; Arabic text still
	# uses its own writing direction and shaping.
	label.layout_direction = Control.LAYOUT_DIRECTION_LTR
	label.text_direction = Control.TEXT_DIRECTION_RTL
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_override("font", font)
	label.add_theme_font_size_override("font_size", 9)
	label.text = display_name
	add_child(label)
	label.resized.connect(func() -> void:
		label.position = Vector2(-label.size.x * 0.5, -34.0 - label.size.y))
	label.reset_size()
	label.position = Vector2(-label.size.x * 0.5, -34.0 - label.size.y)
	return label

func strike(reach := 26.0) -> void:
	swing = 0.24
	strike_reach = reach
	attack_facing = facing
	queue_redraw()
	if role==ROLE_PLAYER: combat_pose_changed.emit()

# A successful full brace is a real contact with zero HP loss, not a
# fabricated damage event. Reuse the short impact feedback only.
func show_brace_contact(away: Vector2,spear_aim:=Vector2.ZERO) -> void:
	hit_feedback.begin(away,HitFeedback.ARMOR,0.45)
	if spear_aim.is_finite() and not spear_aim.is_zero_approx():
		hit_feedback.spear_intercept_aim=spear_aim.normalized()
	_sync_hit_sparks()
	queue_redraw()
	combat_pose_changed.emit()

func hurt(amount: int, away:=Vector2.ZERO, style: StringName=HitFeedback.NORMAL, mass:=1.0,test_survive:=false) -> void:
	var protected:=test_survive or test_no_death
	var actual:=mini(maxi(0,hp-(1 if protected else 0)),maxi(0,amount))
	if actual<=0 and (not protected or hp<=0 or amount<=0): return
	hp-=actual
	# At the training floor still show the strength of the attempted
	# contact and ordinary hit feedback; no fictitious HP loss or XP.
	show_damage(actual if actual>0 else amount)
	damaged.emit(actual)
	flash = 0.20
	hit_feedback.begin(away,style,mass)
	_sync_hit_sparks()
	queue_redraw()
	if role==ROLE_PLAYER: combat_pose_changed.emit()

func show_damage(actual: int) -> void:
	if actual <= 0: return
	if not is_instance_valid(damage_numbers):
		damage_numbers = DamageNumbers.new()
		damage_numbers.incoming = role == ROLE_PLAYER
		add_child(damage_numbers)
	damage_numbers.add_damage(actual)

func _draw() -> void:
	if authored_figure:
		return
	paint_transform()
	draw_rect(Rect2(-10,-2,20,5),Color(0.05,0.09,0.1,0.38))
	if role==ROLE_WOLF:
		_draw_wolf()
		paint_transform(Vector2.ZERO)
		return
	if mounted:
		HorseView.paint(self,facing,stride)
		body_transform(Vector2(0,-12))
		_draw_person()
	elif role==ROLE_PLAYER:
		var pose:=render_combat_pose()
		if pose.roll:
			if _bridge_figure:
				P8B2Art.draw_roll(self,pose)
			else:
				_draw_roll(pose)
		else:
			paint_transform(pose.body,pose.angle,pose.scale)
			if uses_classic_player_art(): ClassicHero.draw(self, pose)
			else: _draw_person(pose)
	else:
		body_transform()
		_draw_person()
	paint_transform(Vector2.ZERO)

func _roll_limb(a: Vector2,b: Vector2,c: Vector2,shade: Color,width: float) -> void:
	var outline:=Color("#222933")
	draw_line(a,b,outline,width+2.0)
	draw_line(b,c,outline,width+2.0)
	draw_line(a,b,shade,width)
	draw_line(b,c,shade,width)

func _draw_roll(pose: Dictionary) -> void:
	var j: Dictionary=pose.joints
	var outline:=Color("#222933")
	var cloth:=hit_color(tint * _p8b3_visibility_tint)
	var face:=hit_color(Color("#efbc89"))
	var trousers:=hit_color(Color("#3c474f"))
	paint_transform(pose.body,pose.angle,Vector2(pose.scale.x*pose.roll_side,pose.scale.y))
	# Separate silhouette of boots, bent knees, torso, arms and head.
	_roll_limb(j.hip,j.back_knee,j.back_foot,trousers.darkened(0.15),3.0)
	draw_rect(Rect2(j.back_foot+Vector2(-3,-1),Vector2(5,3)),outline)
	_roll_limb(j.shoulder,j.back_elbow,j.back_hand,cloth.darkened(0.22),3.0)
	draw_line(j.shoulder,j.hip,outline,12.0)
	draw_line(j.shoulder,j.hip,cloth,9.0)
	draw_line(j.shoulder+Vector2(-3,1),j.shoulder+Vector2(3,1),light,2.0)
	draw_line(j.hip+Vector2(-4,-1),j.hip+Vector2(4,-1),Color("#805a41"),2.0)
	_roll_limb(j.hip,j.front_knee,j.front_foot,trousers,4.0)
	draw_rect(Rect2(j.front_foot+Vector2(-2,-1),Vector2(6,3)),outline)
	_roll_limb(j.shoulder,j.front_elbow,j.front_hand,cloth.darkened(0.08),3.0)
	draw_rect(Rect2(j.front_hand-Vector2(2,2),Vector2(4,4)),face)
	draw_rect(Rect2(j.head-Vector2(5,5),Vector2(11,11)),outline)
	draw_rect(Rect2(j.head-Vector2(4,4),Vector2(9,8)),face)
	draw_rect(Rect2(j.head-Vector2(6,6),Vector2(12,3)),Color("#5c3042"))
	draw_rect(Rect2(j.head-Vector2(4,8),Vector2(8,2)),ClassicHero.BAND_LIGHT)
	draw_rect(Rect2(j.head+Vector2(2,0),Vector2(1,2)),Color("#513540"))
	paint_transform(Vector2.ZERO)

func _draw_person(pose: Dictionary = {}) -> void:
	var phase := 0 if not moving else (1 if stride < 12.0 else -1)
	var lift := absi(phase)
	var cloth := hit_color(tint)
	var face := hit_color(Color("#efbc89"))
	var outline := Color("#222933")
	var bridge_body := role==ROLE_PLAYER and not mounted and _bridge_figure
	if bridge_body:
		P8B2Art.draw_ranger(self,pose)
		return
	else:
		_pix(-7, -24 - lift, 14, 20, outline)
		_pix(-8, -16 - lift, 16, 7, outline)
		_pix(-5, -30 - lift, 10, 13, outline)
		_pix(-4, -29 - lift, 8, 4, Color("#493233"))
		_pix(-4, -25 - lift, 8, 7, face)
		_pix(-4, -17 - lift, 8, 10, cloth)
		_pix(-7, -15 - lift, 3, 7, cloth.darkened(0.17))
		if pose.is_empty() or (pose.action==Pose.IDLE and not pose.has("dagger_pair")):
			_pix(4, -15 - lift, 3, 7, cloth.darkened(0.17))
		_pix(-4, -16 - lift, 8, 2, light)
		_pix(-4, -10 - lift, 8, 2, Color("#805a41"))
		_pix(-5, -7, 4, 6 + phase, Color("#3c474f"))
		_pix(1, -7, 4, 6 - phase, Color("#3c474f"))
		_pix(-5, -2 + phase, 5, 2, outline)
		_pix(1, -2 - phase, 5, 2, outline)
		if facing.y < -0.55:
			_pix(-4, -25 - lift, 8, 7, Color("#604049"))
		else:
			var eye := 2 if facing.x > 0.55 else -3
			_pix(eye, -23 - lift, 1, 2, Color("#513540"))
			if absf(facing.x) < 0.55:
				_pix(2, -23 - lift, 1, 2, Color("#513540"))
		if role == ROLE_PLAYER:
			_pix(-6, -29 - lift, 12, 3, Color("#5c3042"))
			_pix(-4, -31 - lift, 8, 2, Color("#904a51"))
	if role == ROLE_PLAYER:
		if not pose.is_empty() and (pose.action!=Pose.IDLE or pose.has("dagger_pair")):
			# The moving hand is the same anchor used by the held blade.
			var local_hand: Vector2=(Transform2D(pose.angle,pose.scale,0.0,pose.body).affine_inverse()*pose.hand).round()
			var shoulder:=Vector2(3,-15-lift)
			draw_line(shoulder,local_hand,Color("#222933"),6.0)
			draw_line(shoulder,local_hand,cloth.darkened(0.17),4.0)
			draw_rect(Rect2(local_hand-Vector2(2,2),Vector2(4,4)),face)
			if pose.has("support_hand"):
				var second: Vector2=(Transform2D(pose.angle,pose.scale,0.0,pose.body).affine_inverse()*pose.support_hand).round()
				draw_line(Vector2(-3,-15-lift),second,outline,5.0)
				draw_line(Vector2(-3,-15-lift),second,cloth.darkened(0.15),3.0)
				draw_rect(Rect2(second-Vector2(2,2),Vector2(4,4)),face)
		else:
			_pix(4, -10 - lift, 4, 2, Color("#f4c66e"))
			_pix(6, -8 - lift, 2, 5, Color("#929fa5"))
		if running and moving:
			_pix(-11, -3, 3, 1, Color("#b99b74"))

func _draw_wolf() -> void:
	if hp == 0:
		_pix(-14, -6, 28, 8, Color("#555061"))
		_pix(-10, -8, 21, 5, Color("#848288"))
		return
	var side := -1 if facing.x < 0.0 else 1
	var step := 0 if not moving else (2 if stride < 12.0 else -2)
	var fur := hit_color(Color("#b7aeb6"))
	body_transform()
	_pix(-15, -13, 27, 11, Color("#383141"))
	_pix(-13, -16, 23, 11, fur.darkened(0.22))
	_pix(-11, -15, 20, 5, fur)
	_pix(-10, -6, 4, 6 + step, Color("#736879"))
	_pix(5, -6, 4, 6 - step, Color("#736879"))
	body_transform(Vector2.ZERO, 0.0, Vector2(side, 1))
	_pix(-19, -16, 7, 4, fur.darkened(0.25))
	_pix(7, -18, 10, 11, Color("#4a414f"))
	_pix(8, -21, 3, 5, fur)
	_pix(14, -21, 3, 5, fur)
	_pix(9, -17, 8, 6, fur)
	_pix(14, -14, 7, 4, Color("#d0bdaf"))
	_pix(19, -14, 2, 2, Color("#473747"))
	_pix(14, -16, 2, 2, Color("#c35342"))
	paint_transform(Vector2.ZERO)
	if hp < max_hp:
		_pix(-13, -29, 26, 4, Color("#33252c"))
		_pix(-12, -28, 24.0 * hp / max_hp, 2, Color("#da7759"))

func _pix(x: float, y: float, width: float, height: float, color: Color) -> void:
	draw_rect(Rect2(x, y, width, height), color)
