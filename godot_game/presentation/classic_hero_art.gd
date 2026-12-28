extends RefCounted
## The P7R headband, tunic and boots rebuilt around the live weapon grips.
const SwordCombo = preload("res://sword_combo.gd")
const BodyInk = preload("res://presentation/actor_ink.gd")
const INK := Color("#222933")
const LINEN := Color("#f0b981")
const TROUSERS := Color("#475762")
const LEATHER := Color("#825940")
const BRASS := Color("#e4b574")
const BAND := Color("#79394c")
const BAND_LIGHT := Color("#bd6262")

static func leave_defeat_pose(hero: Node2D) -> void:
	var view := Node2D.new()
	view.name = "HeroDefeatPose"
	view.position = hero.position
	var cloth: Color = hero.tint
	var face_direction: Vector2 = hero.facing
	var side := -1.0 if face_direction.x < 0.0 else 1.0
	var posture := {"fall": 0.0, "mesh": null}
	view.draw.connect(func() -> void:
		var fall: float = posture.fall
		view.draw_rect(Rect2(-11,-2,22,4), Color("#151a223f"))
		view.draw_set_transform(Vector2(0,lerpf(-5,-1,fall)),side*fall*1.42)
		view.draw_line(Vector2(0,-14),Vector2(-1,1),INK,13.0)
		view.draw_line(Vector2(0,-14),Vector2(-1,1),cloth,9.0)
		view.draw_line(Vector2(-3,-3),Vector2(-6,5),TROUSERS,4.0)
		view.draw_line(Vector2(3,-3),Vector2(4,7),TROUSERS,4.0)
		var ink := BodyInk.new()
		_ink(ink,Vector2(-6,-3),Vector2(11,2),LEATHER)
		_head(ink,Vector2(0,-16),face_direction,LINEN)
		posture.mesh = ink.paint(view)
	)
	hero.get_parent().add_child(view)
	var animation := view.create_tween()
	animation.tween_method(func(weight: float) -> void:
		posture.fall = weight
		view.queue_redraw()
	, 0.0, 1.0, 0.20).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	animation.tween_property(view, "modulate:a", 0.0, 0.32)
	animation.tween_callback(view.queue_free)

static func gait(cycle: float, weight: float, sprint: float, heading: Vector2) -> Dictionary:
	var wave := sin(cycle * TAU)
	var stride := lerpf(4.0, 7.0, sprint) * weight
	var swing := heading * wave * stride
	var step_height := lerpf(2.0, 4.0, sprint) * weight
	var bounce := roundf(absf(wave) * lerpf(1.0, 2.0, sprint) * weight)
	return {
		"left": (Vector2(-4, -1) + swing - Vector2(0, maxf(wave, 0.0) * step_height)).round(),
		"right": (Vector2(4, -1) - swing - Vector2(0, maxf(-wave, 0.0) * step_height)).round(),
		"lean": roundf(heading.x * lerpf(0.0, 3.0, sprint) * weight),
		"rise": bounce,
		"arms": roundf(wave * lerpf(2.0, 4.0, sprint) * weight),
	}

static func draw(hero: Node2D, pose: Dictionary) -> void:
	var ink := BodyInk.new()
	var active: bool = pose.action != &"idle" or pose.has("dagger_pair")
	var moving: float = hero._hero_motion
	var gait_weight := moving * (0.42 if active else 1.0)
	var feet := gait(hero._hero_cycle, gait_weight, hero._hero_sprint, hero._hero_heading)
	var head_lift := -float(feet.rise) - float(hero._hero_breath) * (1.0 - moving)
	var lean: float = feet.lean
	var cloth: Color = hero.hit_color(hero.tint * hero._p8b3_visibility_tint)
	var trim: Color = hero.hit_color(hero.light * hero._p8b3_visibility_tint)
	var face: Color = hero.hit_color(LINEN)
	var heading: Vector2 = pose.get("aim", hero.facing)
	var inverse := Transform2D(pose.angle, pose.scale, 0.0, pose.body).affine_inverse()
	var shoulder := Vector2(lean, -16 + head_lift)
	var hip := Vector2(0, -8 + head_lift)
	var left_foot: Vector2 = feet.left
	var right_foot: Vector2 = feet.right
	if hero._combo_move > 0 and hero._combo_move < SwordCombo.FOCUS and str(pose.action).begins_with("sword_combo_"):
		var aim: Vector2 = hero._combo_aim
		var progress: float = hero.sword_visual_progress()
		var contact: float = SwordCombo.MOVES[hero._combo_move - 1].contact
		var load := sin(PI * clampf(progress / contact, 0.0, 1.0))
		var follow := 1.0 - smoothstep(contact, 1.0, progress)
		follow *= smoothstep(contact - 0.08, contact, progress)
		var lead := aim * (2.0 * load + 5.0 * follow)
		var brace := aim * -(3.0 * load + 2.0 * follow)
		left_foot += (lead if aim.x < 0.0 else brace).round()
		right_foot += (brace if aim.x < 0.0 else lead).round()
		shoulder += (-aim * load * 2.0 + aim * follow + Vector2(0.0, load)).round()
	elif pose.has("preparing"):
		# A two-handed attack shifts weight onto the lead leg even in place.
		var weight_shift := clampf(Vector2(pose.body).dot(heading), -4.0, 6.0)
		var lead := (heading * weight_shift).round()
		var rear := (-lead * 0.5).round()
		left_foot += lead if heading.x < 0.0 else rear
		right_foot += rear if heading.x < 0.0 else lead
	var hand: Vector2 = inverse * Vector2(pose.hand) if active else shoulder + Vector2(7, 7 + feet.arms)
	if is_instance_valid(hero.held_weapon_view) and hero.held_weapon_view.visible:
		var grip: Transform2D = hero.held_weapon_view.held_transform(pose)
		hand = inverse * grip.origin
	var front := -1.0 if hand.x < shoulder.x else 1.0
	var back_shoulder := shoulder + Vector2(-4 * front, 0)
	var back_hand := shoulder + Vector2(-7 * front, 7 - feet.arms)
	if pose.has("support_hand"): back_hand = inverse * Vector2(pose.support_hand)
	_leg(ink, hip + Vector2(-3, 0), inverse * left_foot, TROUSERS.darkened(0.16))
	_leg(ink, hip + Vector2(3, 0), inverse * right_foot, TROUSERS)
	_arm(ink, back_shoulder, back_hand, cloth.darkened(0.24), face, -front)
	_ink(ink, shoulder + Vector2(-6, -2), Vector2(13, 10), INK)
	_ink(ink, shoulder + Vector2(-5, -2), Vector2(11, 8), cloth.darkened(0.23))
	_ink(ink, shoulder + Vector2(-4, -1), Vector2(8, 7), cloth)
	_ink(ink, shoulder + Vector2(-4, -1), Vector2(8, 2), trim)
	_ink(ink, shoulder + Vector2(-3, 2), Vector2(2, 4), cloth.lightened(0.12))
	_ink(ink, shoulder + Vector2(2, 4), Vector2(2, 3), cloth.darkened(0.24))
	_ink(ink, hip + Vector2(-6, -2), Vector2(12, 3), LEATHER)
	_ink(ink, hip + Vector2(-1, -2), Vector2(3, 2), BRASS)
	_ink(ink, hip + Vector2(-6, 0), Vector2(4, 3), LEATHER.darkened(0.18))
	_head(ink, Vector2(lean + roundf(heading.x * 2), -24 + head_lift), heading, face)
	_arm(ink, shoulder + Vector2(4 * front, 0), hand, cloth, face, front)
	if not active:
		_ink(ink, hip + Vector2(5 * front, -1), Vector2(4, 2), BRASS)
	hero.body_ink_mesh = ink.paint(hero)

static func _leg(ink: BodyInk, hip: Vector2, foot: Vector2, color: Color) -> void:
	var knee := hip.lerp(foot, 0.56).round()
	_limb(ink,hip.round(),knee,foot,color)
	_ink(ink, foot + Vector2(-2, -1), Vector2(5, 3), INK)
	_ink(ink, foot + Vector2(-1, -1), Vector2(3, 1), LEATHER)
	_ink(ink, foot + Vector2(-2, 1), Vector2(4, 1), LEATHER.darkened(0.28))

static func _arm(ink: BodyInk, shoulder: Vector2, hand: Vector2, cloth: Color, face: Color, side: float) -> void:
	var elbow := shoulder.lerp(hand, 0.48) + Vector2(side * 1.3, 1)
	_limb(ink,shoulder.round(),elbow.round(),hand.round(),cloth)
	_ink(ink, hand - Vector2(2, 2), Vector2(4, 4), INK)
	_ink(ink, hand - Vector2(1, 1), Vector2(3, 2), face)

static func _head(ink: BodyInk, center: Vector2, heading: Vector2, face: Color) -> void:
	var back := heading.y < -0.55
	_ink(ink, center + Vector2(-5, -6), Vector2(10, 12), INK)
	_ink(ink, center + Vector2(-4, -4), Vector2(8, 9), Color("#604049") if back else face)
	_ink(ink, center + Vector2(-4, 4), Vector2(8, 1), Color("#ba774f") if not back else Color("#49323b"))
	_ink(ink, center + Vector2(-6, -6), Vector2(12, 3), BAND)
	_ink(ink, center + Vector2(-4, -7), Vector2(8, 2), BAND_LIGHT)
	if back:
		_ink(ink, center + Vector2(2, -3), Vector2(3, 4), BAND)
	else:
		var eye_x := 2 if heading.x > 0.55 else -3
		_ink(ink, center + Vector2(eye_x, -1), Vector2(1, 2), INK)
		if absf(heading.x) <= 0.55:
			_ink(ink, center + Vector2(2, -1), Vector2(1, 2), INK)
		_ink(ink, center + Vector2(roundf(heading.x), 2), Vector2(2, 1), Color("#ae6b4c"))

static func _ink(ink: BodyInk, point: Vector2, size: Vector2, color: Color) -> void:
	var pixel := point.round()
	ink.rect(pixel.x,pixel.y,size.x,size.y,color)

static func _limb(ink: BodyInk, a: Vector2, b: Vector2, c: Vector2, shade: Color) -> void:
	ink.line(a,b,INK,5.0)
	ink.line(b,c,INK,5.0)
	ink.line(a,b,shade,3.0)
	ink.line(b,c,shade,3.0)
