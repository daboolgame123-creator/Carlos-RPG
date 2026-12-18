extends Node2D
## The atlas is replaceable. All action progression belongs to the actor/combat.
const Gait = preload("res://world_authoring/character_animation/view.gd")
const Pose = preload("res://combat_pose.gd")
const Combo = preload("res://sword_combo.gd")
const HIT = preload("res://hit_feedback.gd")
const CELLS = preload("sword_poses.png")
const READY := 0
const LOAD := 1
const STRIKE := 2
const RECOVER := 3
const GUARD := 4
const HURT := 5
const ROLL := 6
const FALL := 7

var gait: Gait
var body: Sprite2D
var grip := Transform2D.IDENTITY
var shoulder := Vector2.ZERO
var support := Vector2.ZERO
var blade_length := 10.0
var hand_ink := Color("#d08753")
var cell := READY
var row := 0
var label: StringName = &"ready"
var has_blade := true

static func region(column: int, direction: int) -> Rect2:
	return Rect2(Vector2(column, direction) * Vector2(Gait.CELL), Vector2(Gait.CELL))

func _ready() -> void:
	gait = Gait.new()
	gait.show_behind_parent = true
	add_child(gait)
	body = Sprite2D.new()
	body.texture = CELLS
	body.centered = false
	body.offset = -Gait.ORIGIN
	body.scale = Vector2.ONE * Gait.SOURCE_SCALE
	body.region_enabled = true
	body.region_filter_clip_enabled = true
	body.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	body.show_behind_parent = true
	add_child(body)

func sample(actor, combo, contact: Dictionary, travel: Vector2, delta: float) -> void:
	var pose: Dictionary = actor.render_combat_pose()
	var heading: Vector2 = actor.facing
	var motion: Vector2 = travel if not actor.dodging else Vector2.ZERO
	var flip_row: Vector2 = heading if motion.length() <= 0.04 else motion.normalized()
	gait.animate(motion, flip_row, delta, 0, 0.0)
	row = Gait.direction_row(heading, row)
	has_blade = true
	cell = READY
	label = &"ready"
	gait.hide()
	body.show()
	if actor.hp == 0:
		cell = FALL
		label = &"death"
		has_blade = false
	elif pose.action == Pose.ROLL:
		cell = ROLL
		label = &"roll"
		has_blade = false
	elif not contact.is_empty():
		# Sample the exact resolver boundary even when a 60 Hz step jumps past it.
		var move: int = contact.move
		var fraction: float = Combo.MOVES[move - 1].contact
		pose = Combo.sample_pose(move, contact.aim, fraction, contact.version)
		row = Gait.direction_row(contact.aim, row)
		cell = STRIKE
		label = &"impact"
	elif pose.action == Pose.GUARD:
		cell = GUARD
		label = &"guard"
	elif combo.active():
		cell = LOAD if combo.phase() == &"windup" else RECOVER
		label = combo.phase()
	elif actor.hit_feedback.active() and actor.hit_feedback.kind != HIT.ARMOR:
		cell = HURT
		label = &"hurt"
	elif gait.walking:
		gait.show()
		body.hide()
		label = &"walk"

	body.region_rect = region(cell, row)
	body.position = Vector2(pose.body).round()
	body.rotation = pose.angle
	body.scale = Vector2(pose.scale) * Gait.SOURCE_SCALE
	if cell == ROLL:
		# The roll cel is tucked around the centre of the somersault.
		body.offset = -Vector2(32, 57)
	else:
		body.offset = -Gait.ORIGIN
	var paint: Color = actor.hit_color(Color.WHITE * actor._p8b3_visibility_tint)
	body.self_modulate = paint
	gait.sprite.self_modulate = paint
	hand_ink = actor.hit_color(Color("#d08753") * actor._p8b3_visibility_tint)
	blade_length = actor.held_weapon_view.sword_length()
	grip = actor.held_weapon_view.held_transform(pose)
	if label in [&"ready", &"walk", &"hurt"]:
		var side := heading.orthogonal()
		grip = Transform2D(heading.angle() + 0.74, (Vector2(0,-17)+heading*7.0+side*5.0+Vector2(pose.body)).round())
	shoulder = (Vector2(4 if row in [0,2] else -3, -23).rotated(body.rotation) + body.position).round()
	support = (Vector2(-5 if row in [0,2] else 5, -16) + body.position).round()
	queue_redraw()

func _draw() -> void:
	draw_rect(Rect2(-9,-2,18,5),Color(0.04,0.07,0.08,0.34))
	if not is_instance_valid(body) or not has_blade:
		return
	if body.visible:
		var wrist := grip.origin
		var elbow := (shoulder.lerp(wrist, 0.48) + Vector2(0, 3)).round()
		draw_polyline(PackedVector2Array([shoulder,elbow,wrist]), Color("#30202a"), 5.0)
		draw_line(shoulder, elbow, Color("#d2ad84"), 3.0)
		draw_line(elbow, wrist, hand_ink, 2.5)
		draw_rect(Rect2(wrist-Vector2(1,1),Vector2(3,3)),hand_ink)
		draw_rect(Rect2(support-Vector2(1,2),Vector2(3,4)),Color("#79412e"))
	draw_set_transform_matrix(grip)
	draw_rect(Rect2(-3,-2,blade_length+7,4),Color("#232929"))
	draw_rect(Rect2(1,-1,blade_length+1,2),Color("#e1e3db"))
	draw_rect(Rect2(0,-3,2,6),Color("#cd9f5f"))
	draw_set_transform(Vector2.ZERO)
