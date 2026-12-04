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


func _draw() -> void:
	var direction := _direction if time_left > 0.0 else _facing
	var hand := Vector2(0, -11) + direction * 9.0
	var angle := direction.angle()
	if time_left > 0.0 and _attack == &"axe":
		_draw_axe_swing(direction, angle)
	if time_left > 0.0 and _attack == &"bow" and _duration - time_left <= _tell:
		var tip := hand + direction * 25.0
		draw_dashed_line(hand, tip, GOLD, 1.5, 4.0)
	draw_set_transform(hand.round(), angle)
	match _weapon:
		&"spear":
			draw_line(Vector2(-8, 0), Vector2(25, 0), WOOD, 2.0)
			draw_colored_polygon(PackedVector2Array([Vector2(31, 0), Vector2(23, -3), Vector2(23, 3)]), STEEL)
		&"dagger":
			draw_rect(Rect2(-2, -2, 9, 4), OUTLINE)
			draw_rect(Rect2(1, -1, 6, 2), STEEL)
		&"sword":
			draw_rect(Rect2(-2, -2, sword_length() + 4.0, 4), OUTLINE)
			draw_rect(Rect2(2, -1, sword_length(), 2), STEEL)
			draw_rect(Rect2(0, -3, 2, 6), GOLD)
		&"axe":
			draw_rect(Rect2(-4, -1, 14, 2), WOOD)
			draw_rect(Rect2(6, -5, 6, 10), OUTLINE)
			draw_rect(Rect2(7, -5, 5, 8), STEEL)
			draw_rect(Rect2(10, -4, 2, 6), GOLD)
		&"bow":
			draw_arc(Vector2.ZERO, 8.0, -1.15, 1.15, 10, WOOD, 3.0)
			draw_line(Vector2(3, -7), Vector2(3, 7), STEEL, 1.0)
	draw_set_transform(Vector2.ZERO)


func _draw_axe_swing(direction: Vector2, angle: float) -> void:
	var elapsed := _duration - time_left
	var center := Vector2(0, -7)
	if elapsed < _tell:
		draw_arc(center, _reach - 1.0, angle - 1.5, angle + 1.5, 16, Color("#d8875377"), 2.0)
	else:
		var sweep := clampf((elapsed - _tell) / (_duration - _tell), 0.0, 1.0)
		var blade_angle := lerpf(-1.45, 1.45, sweep) + angle
		draw_arc(center, _reach - 3.0, blade_angle - 0.75, blade_angle + 0.35, 12, GOLD, 4.0)
		draw_arc(center, _reach - 10.0, blade_angle - 0.52, blade_angle + 0.2, 8, STEEL, 2.0)
		draw_line(center + direction * 4.0, center + Vector2.from_angle(blade_angle) * (_reach - 12.0), WOOD, 3.0)
