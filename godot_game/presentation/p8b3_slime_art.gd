extends RefCounted
## Named cel selection from existing gel clocks. No independent timeline.
const Frames = preload("res://presentation/p8b2_actor_art.gd")
const TEXTURE = preload("res://assets/p8b3_slime/spring-gel.png")
const STANDING := 0
const MOVE_FIRST := 1
const LOAD_FIRST := 5
const STRIKE_FIRST := 8
const RECOVER_FIRST := 10
const PUDDLE := 12

static func row(cue: Dictionary, moving: bool, stride: float, defeated: bool) -> int:
	if defeated: return PUDDLE
	var amount := clampf(float(cue.get("amount",0.0)),0.0,1.0)
	match cue.get("phase",&"idle"):
		&"prepare":
			return LOAD_FIRST + (2 if amount >= 0.8 else 1 if amount >= 0.57 else 0)
		&"strike":
			# Early spring launch and later settling share the native swing.
			if amount > 0.67: return STRIKE_FIRST
			if amount > 0.43: return STRIKE_FIRST + 1
			return RECOVER_FIRST + (0 if amount > 0.2 else 1)
	if moving: return MOVE_FIRST + clampi(floori(fposmod(stride, 24.0)*4.0/24.0),0,3)
	return STANDING

static func draw(actor: Node2D, cue: Dictionary, defeated := false) -> void:
	actor.body_transform()
	var color: Color = Color.WHITE if defeated else actor.hit_color(Color.WHITE)
	Frames.frame(actor, TEXTURE, Frames.bearing(cue.aim),
		row(cue,actor.moving,actor.stride,defeated),color)
	actor.draw_set_transform(Vector2.ZERO)
