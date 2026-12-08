extends RefCounted
## The new hammer Q keeps historical axe identifiers and one committed clock.
const VERSION:=2
const LOAD:=0.42
const LEAP:=0.28
const WINDUP:=LOAD+LEAP
const SPEED:=100.0
const DISTANCE:=SPEED*LEAP
const RADIUS:=44.0
const RECOVERY:=0.45
const PLANTED:=0.12
const SMALL_STUN:=1.50
const HEAVY_STUN:=0.60
const EPS:=0.000001

static func leap_time(previous: float,current: float) -> float:
	return maxf(0.0,minf(previous,LEAP)-maxf(0.0,current))

static func stun_duration(kind: StringName) -> float:
	match kind:
		&"wolf",&"slime",&"goblin",&"archer": return SMALL_STUN
		&"bear",&"armored": return HEAVY_STUN
	return 0.0

static func valid_stuns(data: Variant,threats: Array) -> bool:
	if not data is Dictionary or data.is_empty() or data.size()>threats.size(): return false
	for id in data:
		if not id is StringName: return false
		var t: Dictionary={}
		for candidate in threats:
			if candidate.id==id:
				t=candidate
				break
		if t.is_empty() or t.hp<=0 or t.pose.is_empty(): return false
		var left: Variant=data[id]
		if typeof(left) not in [TYPE_INT,TYPE_FLOAT] or not is_finite(float(left)) or left<=0.0 or left>stun_duration(t.kind): return false
		if t.windup!=0.0 or t.cooldown!=0.0 or t.lunge!=0.0 or t.step_clock!=0.0 or not t.engaged or t.pose.warning.time!=0.0 or t.pose.swing!=0.0 or not t.pose.velocity.is_zero_approx(): return false
	return true
