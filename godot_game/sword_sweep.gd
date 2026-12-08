extends RefCounted
## Sword Q geometry is independent of ordinary sword contacts and legacy Q.
## Half-circle, physical reach, one contact, bounded mass-sensitive shove.
const VERSION:=2
const PUSH_DISTANCE:=24.0
const HEAVY_PUSH:=10.0
const STEP:=2.0
const CONE_EPS:=0.000001

static func contains(offset: Vector2,aim: Vector2,reach: float) -> bool:
	return offset.is_finite() and aim.is_finite() and not aim.is_zero_approx() and is_finite(reach) and reach>0.0 and offset.length_squared()<=reach*reach and aim.normalized().dot(offset.normalized())>=-CONE_EPS

static func push_distance(kind: StringName) -> float:
	match kind:
		&"guardian": return 0.0
		&"bear",&"armored": return HEAVY_PUSH
		&"goblin",&"archer",&"wolf",&"slime": return PUSH_DISTANCE
	return 0.0

static func sample(aim: Vector2,t: float,contact: float) -> Dictionary:
	var d:=aim.normalized() if aim.is_finite() and not aim.is_zero_approx() else Vector2.DOWN
	var side:=d.orthogonal()
	var arc:=0.0
	var load:=0.0
	var extension:=0.0
	if t<=contact:
		var u:=t/contact
		load=smoothstep(0.0,0.42,u)*(1.0-smoothstep(0.82,1.0,u))
		arc=-PI*0.5*load
		extension=9.0*smoothstep(0.78,1.0,u)
	else:
		var u: float=(t-contact)/(1.0-contact)
		arc=PI*0.5*smoothstep(0.0,0.28,u)*(1.0-smoothstep(0.42,1.0,u))
		extension=9.0*(1.0-smoothstep(0.0,1.0,u))
	return {"action":&"sword_combo_4","body":d*(extension*0.35-3.0*load)+side*(arc*1.6),"scale":Vector2.ONE,"angle":arc*0.16,"hand":Vector2(0,-11)+Vector2.from_angle(d.angle()+arc)*(9.0+extension),"weapon_angle":d.angle()+arc,"roll":false,"sweep_aim":d,"sweep_phase":t,"sweep_contact":contact}
