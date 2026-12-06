extends CharacterBody2D

signal motion_changed
signal damaged(amount: int)

const DamageNumbers = preload("res://damage_numbers.gd")
const HorseView = preload("res://horse_view.gd")
var damage_numbers: Node2D
var strike_reach := 26.0
var mounted := false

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
var sword_guard_direction := Vector2.ZERO
var special_family: StringName=&""
var special_direction:=Vector2.ZERO
var special_reach:=0.0
var special_cone:=0.0

func show_special(family: StringName,direction: Vector2,reach: float,cone: float) -> void:
	if family==special_family and direction==special_direction and reach==special_reach and cone==special_cone: return
	special_family=family
	special_direction=direction
	special_reach=reach
	special_cone=cone
	queue_redraw()

func show_sword_guard(active: bool, direction: Vector2) -> void:
	var next := direction if active else Vector2.ZERO
	if next==sword_guard_direction: return
	sword_guard_direction=next
	queue_redraw()

func show_dodge(value: bool) -> void:
	if dodging == value: return
	dodging=value
	queue_redraw()
var stride := 0.0
var swing := 0.0
var attack_facing := Vector2.DOWN
var flash := 0.0
var max_hp := 5
var hp := 5
var home := Vector2.ZERO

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

func drive(direction: Vector2, speed: float, delta: float) -> void:
	var before := position
	velocity = direction * speed
	if not direction.is_zero_approx():
		facing = direction.normalized()
	move_and_slide()
	var traveled := position.distance_to(before)
	var was_moving := moving
	moving = traveled > 0.04
	if moving != was_moving:
		motion_changed.emit()
	running = speed >= RUN
	stride = fposmod(stride + traveled, 24.0) if moving else 0.0
	var was_animated := swing > 0.0 or flash > 0.0
	swing = maxf(0.0, swing - delta)
	flash = maxf(0.0, flash - delta)
	if moving or was_moving or was_animated or not direction.is_zero_approx():
		queue_redraw()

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

func hurt(amount: int) -> void:
	var actual := mini(hp, maxi(0, amount))
	if actual <= 0: return
	hp -= actual
	show_damage(actual)
	damaged.emit(actual)
	flash = 0.20
	queue_redraw()

func show_damage(actual: int) -> void:
	if actual <= 0: return
	if not is_instance_valid(damage_numbers):
		damage_numbers = DamageNumbers.new()
		damage_numbers.incoming = role == ROLE_PLAYER
		add_child(damage_numbers)
	damage_numbers.add_damage(actual)

func _draw() -> void:
	if role==ROLE_PLAYER and special_family!=&"":
		var half:=acos(clampf(special_cone,-1.0,1.0))
		var angle:=special_direction.angle()
		draw_arc(Vector2.ZERO,special_reach,angle-half,angle+half,28,Color("#e4cd86"),2.0)
		if special_cone>-1.0:
			for edge in [-half,half]: draw_line(Vector2.ZERO,Vector2.from_angle(angle+float(edge))*special_reach,Color("#e4cd8680"),1.0)
	if role==ROLE_PLAYER and not sword_guard_direction.is_zero_approx():
		var heading := sword_guard_direction.angle()
		draw_arc(Vector2(0,-8),20.0,heading-1.0472,heading+1.0472,12,Color("#e9cf8e"),3.0)
	if dodging and role==ROLE_PLAYER:
		var tail := -facing
		for i in [-5.0,0.0,5.0]:
			var offset: Vector2 = facing.orthogonal()*float(i)+Vector2(0,-8)
			draw_line(offset+tail*8.0,offset+tail*22.0,Color(0.71,0.85,0.80,0.65),2.0)
	draw_rect(Rect2(-10, -2, 20, 5), Color(0.05, 0.09, 0.1, 0.38))
	if role == ROLE_WOLF:
		_draw_wolf()
	else:
		if mounted:
			HorseView.paint(self, facing, stride)
			draw_set_transform(Vector2(0, -12))
		_draw_person()
		draw_set_transform(Vector2.ZERO)
	if swing > 0.0:
		_draw_swing()

func _draw_person() -> void:
	var phase := 0 if not moving else (1 if stride < 12.0 else -1)
	var lift := absi(phase)
	var cloth := Color("#ffd7bb") if flash > 0.0 else tint
	var face := Color("#efbc89")
	var outline := Color("#222933")
	_pix(-7, -24 - lift, 14, 20, outline)
	_pix(-8, -16 - lift, 16, 7, outline)
	_pix(-5, -30 - lift, 10, 13, outline)
	_pix(-4, -29 - lift, 8, 4, Color("#493233"))
	_pix(-4, -25 - lift, 8, 7, face)
	_pix(-4, -17 - lift, 8, 10, cloth)
	_pix(-7, -15 - lift, 3, 7, cloth.darkened(0.17))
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
	var fur := Color("#b7aeb6") if flash <= 0.0 else Color("#ffe3d4")
	_pix(-15, -13, 27, 11, Color("#383141"))
	_pix(-13, -16, 23, 11, fur.darkened(0.22))
	_pix(-11, -15, 20, 5, fur)
	_pix(-10, -6, 4, 6 + step, Color("#736879"))
	_pix(5, -6, 4, 6 - step, Color("#736879"))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(side, 1))
	_pix(-19, -16, 7, 4, fur.darkened(0.25))
	_pix(7, -18, 10, 11, Color("#4a414f"))
	_pix(8, -21, 3, 5, fur)
	_pix(14, -21, 3, 5, fur)
	_pix(9, -17, 8, 6, fur)
	_pix(14, -14, 7, 4, Color("#d0bdaf"))
	_pix(19, -14, 2, 2, Color("#473747"))
	_pix(14, -16, 2, 2, Color("#c35342"))
	draw_set_transform(Vector2.ZERO)
	if hp < max_hp:
		_pix(-13, -29, 26, 4, Color("#33252c"))
		_pix(-12, -28, 24.0 * hp / max_hp, 2, Color("#da7759"))

func _draw_swing() -> void:
	var progress := 1.0 - swing / 0.24
	var center := Vector2(0, -9)
	var angle := attack_facing.angle() + lerpf(-1.0, 1.0, progress)
	var radius := strike_reach if role == ROLE_PLAYER else 19.0
	var glow := Color("#ffd983") if role == ROLE_PLAYER else Color("#e68975")
	draw_arc(center, radius, angle - 0.65, angle + 0.25, 8, glow, 3.0)
	draw_arc(center, radius - 4.0, angle - 0.42, angle + 0.29, 7, Color("#fff4d5"), 2.0)
	if role == ROLE_PLAYER:
		draw_line(center + Vector2.from_angle(angle) * 5.0,
			center + Vector2.from_angle(angle) * (radius - 4.0), Color("#e5eced"), 2.0)

func _pix(x: float, y: float, width: float, height: float, color: Color) -> void:
	draw_rect(Rect2(x, y, width, height), color)
