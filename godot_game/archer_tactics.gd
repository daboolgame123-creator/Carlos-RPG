extends RefCounted
## Cave ranged identity: visible committed bow shot, then a punishable
## release and short spatial repositioning. No player input, resources,
## prediction, new cooldown, invulnerability or persistent state.
const REST_TIME:=0.24
const REPOSITION_END:=0.80
const NEAR_DISTANCE:=90.0
const PREFERRED_FAR:=145.0
const SIDE_SPEED:=36.0
const EPS:=0.000001

static func intent(cooldown: float, distance: float, profile: Dictionary) -> StringName:
	var age:=float(profile.cooldown)-cooldown
	if cooldown>0.0 and age<REST_TIME-EPS: return &"rest"
	if distance> PREFERRED_FAR: return &"approach"
	# Once the next shot is ready, the archer stands and shoots rather
	# than running indefinitely from a melee player.
	if cooldown<=0.0 or age>=REPOSITION_END: return &"rest"
	return &"retreat" if distance<NEAR_DISTANCE else &"side"

static func directions(motion: StringName,facing: Vector2) -> Array[Vector2]:
	var side:=facing.orthogonal()
	match motion:
		&"retreat":
			# Prefer a diagonal retreat, try the other flank and then
			# purely lateral clearance when the back is against a wall.
			return [(-facing+side*0.60).normalized(),(-facing-side*0.60).normalized(),-facing,side,-side]
		&"side":
			return [side,-side]
		&"approach":
			return [facing,(facing+side*0.60).normalized(),(facing-side*0.60).normalized()]
	return []

static func speed(motion: StringName,base: float) -> float:
	if motion==&"side": return SIDE_SPEED
	return base if motion in [&"retreat",&"approach"] else 0.0
