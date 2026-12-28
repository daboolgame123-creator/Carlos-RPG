extends "res://monster_actor.gd"
## Reuse the existing temporary art. This sample is supplied by the same
## combat clock that moves the body and resolves the hit, including whiffs.
const Attack = preload("res://attack_contract.gd")

var tower_role: StringName
var attack_phase: StringName = Attack.IDLE
var attack_progress := 0.0
var attack_area := false
var attack_aim := Vector2.RIGHT


func show_tower_attack(phase: StringName, progress: float, area: bool, aim: Vector2, remaining: float, duration: float) -> void:
	var next_progress := clampf(progress, 0.0, 1.0)
	if attack_phase == phase and is_equal_approx(attack_progress, next_progress) and attack_area == area and attack_aim == aim:
		return
	attack_phase = phase
	attack_progress = next_progress
	attack_area = area
	attack_aim = aim
	show_warning(remaining if phase == Attack.WINDUP else 0.0, duration, aim)
	queue_redraw()


func wolf_cue_pose() -> Dictionary:
	var cue := super.wolf_cue_pose()
	if attack_phase == Attack.WINDUP:
		return cue
	if attack_phase not in [Attack.EXECUTION, Attack.RECOVERY]:
		return cue
	var d := attack_aim
	var weight := lerpf(0.65, 1.0, attack_progress) if attack_phase == Attack.EXECUTION else 0.65 * (1.0 - attack_progress)
	var side := -1.0 if d.x < 0.0 else 1.0
	return {
		"phase": &"strike" if attack_phase == Attack.EXECUTION else &"recover",
		"aim": d,
		"amount": weight,
		"origin": d * 5.0 * weight + Vector2(0.0, -2.0 * weight),
		"scale": Vector2(side * (1.0 + 0.17 * weight), 1.0 - 0.12 * weight),
		"head_drop": -weight
	}


func goblin_pose() -> Dictionary:
	if guarding or stagger_remaining > 0.0 or attack_phase not in [Attack.EXECUTION, Attack.RECOVERY] or (attack_phase == Attack.RECOVERY and attack_progress > 0.58):
		return super.goblin_pose()
	var progress := 0.48 + 0.20 * attack_progress if attack_phase == Attack.EXECUTION else 0.68 + 0.32 * attack_progress
	return Pose.sample(Pose.SWORD, attack_aim, progress)


func ordinary_body_cue() -> Dictionary:
	var cue := super.ordinary_body_cue()
	if tower_role != &"heavy":
		return cue
	if attack_phase == Attack.EXECUTION:
		cue = {"phase": &"strike", "amount": lerpf(1.0, 0.64, attack_progress), "aim": attack_aim}
	elif attack_phase == Attack.RECOVERY:
		cue = {"phase": &"strike", "amount": 0.64 * (1.0 - attack_progress), "aim": attack_aim}
	return cue


func bear_cue_pose() -> Dictionary:
	var cue := super.bear_cue_pose()
	if attack_area and attack_phase == Attack.WINDUP:
		var amount: float = cue.amount
		cue.body = Vector2(0.0, -5.0 * amount)
		cue.paw = Vector2(19.0, -15.0 - 18.0 * amount)
	return cue


func guardian_pose() -> Dictionary:
	var phase: StringName
	match attack_phase:
		Attack.WINDUP: phase = &"prepare"
		Attack.EXECUTION: phase = &"charge" if guardian_mode == GuardianTactics.CHARGE else &"impact"
		Attack.RECOVERY: phase = &"recover"
		_: phase = &"idle"
	return Pose.guardian_attack(guardian_mode, phase, attack_aim if phase != &"idle" else facing, attack_progress)


func _draw() -> void:
	super._draw()
	if hp <= 0 or not attack_area:
		return
	# Raised shoulders/amber embers announce a radial strike on the body.
	# A short footprint appears only at the actual contact, as feedback.
	draw_set_transform(Vector2.ZERO)
	if attack_phase == Attack.WINDUP:
		var height := -26.0 - 6.0 * attack_progress
		var amber := Color("#ffc465").lerp(Color("#ff8455"), attack_progress)
		for side in [-1.0, 1.0]:
			var start := Vector2(float(side) * 12.0, height)
			var end := start + Vector2(float(side) * (5.0 + 3.0 * attack_progress), -6.0)
			draw_line(start, end, OUTLINE, 5.0, true)
			draw_line(start, end, amber, 2.5, true)
	elif attack_phase == Attack.RECOVERY and attack_progress < 0.22:
		var amount := attack_progress / 0.22
		for i in 12:
			var dir := Vector2.from_angle(TAU * float(i) / 12.0)
			var end := dir * warning_range * lerpf(0.35, 1.0, amount)
			draw_line(end - dir * 6.0, end, Color(0.97, 0.66, 0.34, (1.0 - amount) * 0.76), 2.0)
