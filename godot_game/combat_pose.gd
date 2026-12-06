extends RefCounted
## Visual poses sampled from authoritative action clocks, never a second hit clock.
## Offsets are in the original small pixel-art scale.
const IDLE := &"idle"
const SWORD := &"sword"
const ROLL := &"roll"
const GUARD := &"guard"
const SPECIAL := &"special"
const GOBLIN := &"goblin"
const GOBLIN_HEAVY := &"goblin_heavy"
const GOBLIN_HEAVY_IMPACT := &"goblin_heavy_impact"

static func sample(action: StringName, aim: Vector2, progress: float) -> Dictionary:
	var t:=clampf(progress,0.0,1.0)
	var d:=aim.normalized() if not aim.is_zero_approx() and aim.is_finite() else Vector2.DOWN
	var side:=d.orthogonal()
	var result:={"action":action,"body":Vector2.ZERO,"scale":Vector2.ONE,"angle":0.0,"hand":Vector2(0,-11)+d*9.0,"weapon_angle":d.angle(),"roll":false}
	match action:
		SWORD:
			# The existing immediate impact is the contact key, followed by a
			# fast follow-through and a slower return to the idle stance.
			var contact:=sin(PI*minf(t*1.6,1.0))
			var sweep:=lerpf(0.0,1.35,smoothstep(0.0,0.38,t))-1.35*smoothstep(0.38,1.0,t)
			result.body=d*(2.0*(1.0-t))+side*(contact*1.5)
			result.angle=sweep*0.13
			result.hand=Vector2(0,-11)+Vector2.from_angle(d.angle()+sweep)*(9.0+3.0*(1.0-t))
			result.weapon_angle=d.angle()+sweep
		GUARD:
			result.body=-d*2.0+Vector2(0,2)
			result.scale=Vector2(1.08,0.90)
			result.hand=Vector2(0,-12)+d*9.0
			result.weapon_angle=d.angle()+PI*0.5
		SPECIAL:
			var load_weight:=smoothstep(0.0,0.75,t)
			result.body=-d*(3.0*load_weight)+Vector2(0,2.0*load_weight)
			result.angle=-0.14*load_weight
			result.hand=Vector2(0,-12)-d*(4.0+6.0*load_weight)
			result.weapon_angle=d.angle()-1.85*load_weight
		ROLL:
			# A compact tucked silhouette rotates through one tumble. It
			# does not rotate or shrink the physics body or create immunity.
			result.roll=true
			result.angle=(TAU*t)*(1.0 if d.x>=0.0 else -1.0)
			# Compress through the tumble, then unfold as the feet return.
			var tuck:=sin(PI*t)
			result.body=Vector2(0,-8.0-2.0*tuck)
			result.scale=Vector2(lerpf(1.0,0.90,tuck),lerpf(0.88,0.68,tuck))
			result.hand=Vector2(0,-8)
		GOBLIN:
			# Preparation pulls the club and shoulder back; contact and
			# follow-through are sampled separately from the actual swing.
			var load_weight:=smoothstep(0.0,0.9,t)
			result.body=-d*(3.0*load_weight)+Vector2(0,2.0*load_weight)
			result.angle=-0.13*load_weight
			result.scale=Vector2(1.0,1.0-0.08*load_weight)
			result.hand=Vector2(0,-12)+d*4.0-side*(5.0+5.0*load_weight)
			result.weapon_angle=d.angle()-1.65*load_weight
		GOBLIN_HEAVY:
			# Raise the club above the shoulder and shift body weight back.
			var load_weight:=smoothstep(0.0,0.75,t)
			result.body=-d*(4.0*load_weight)+Vector2(0,1.5*load_weight)
			result.scale=Vector2(1.0,1.0+0.06*load_weight)
			result.angle=-0.16*load_weight
			result.hand=Vector2(0,-12)-d*(3.0*load_weight)+Vector2(0,-9.0*load_weight)
			result.weapon_angle=d.angle()-2.15*load_weight
		GOBLIN_HEAVY_IMPACT:
			# Contact is forward; unwind without a second impact clock.
			var weight:=1.0-smoothstep(0.0,1.0,t)
			var sweep:=0.9*sin(PI*t)
			result.body=d*4.0*weight+side*sweep*2.0
			result.angle=sweep*0.16
			result.hand=Vector2(0,-11)+Vector2.from_angle(d.angle()+sweep)*(9.0+6.0*weight)
			result.weapon_angle=d.angle()+sweep
	return result
