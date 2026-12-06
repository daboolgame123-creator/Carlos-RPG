extends RefCounted
## Player-facing goblin decisions use only spatial observations and its own
## committed attack/recovery. No Input, player resource, action or future aim.
## step_clock is a species-specific saved attack mode, not another timer.
const LEGACY:=0.0
const QUICK:=1.0
const HEAVY:=2.0
const HEAVY_TELL:=0.64
const RECOVERY_REST:=0.24
const HEAVY_DISTANCE:=34.0
const RETREAT_DISTANCE:=34.0
const ORBIT_DISTANCE:=51.0
const GROUP_DISTANCE:=104.0
const CHASE_SPEED:=86.0
const RETREAT_SPEED:=82.0
const ORBIT_SPEED:=42.0
# A brief stance after the heavy recovery/retreat. No access to the
# player's inputs, stamina, attack clock or future direction.
const GUARD_START:=0.68
const GUARD_END:=0.38
const GUARD_CONE:=0.65

static func guard_window(threat: Dictionary) -> bool:
	return threat.kind==&"goblin" and threat.hp>0 and threat.engaged and threat.step_clock==HEAVY and threat.windup<=0.0 and threat.cooldown<=GUARD_START and threat.cooldown>GUARD_END

static func mitigates(threat: Dictionary,toward_source: Vector2,heavy: bool) -> bool:
	return not heavy and guard_window(threat) and toward_source.is_finite() and not toward_source.is_zero_approx() and threat.aim.dot(toward_source.normalized())>=GUARD_CONE

static func profile(base: Dictionary, mode: float) -> Dictionary:
	var result:=base.duplicate()
	if mode==HEAVY:
		result.merge({"reach":38.0,"cone":0.40,"tell":HEAVY_TELL,"cooldown":1.24,"damage":2},true)
	return result

static func next_mode(previous: float, distance: float) -> float:
	# Teach the quick strike first. The longer, stronger sweep is only
	# chosen in close range following a quick strike, never back-to-back.
	return HEAVY if previous==QUICK and distance<=HEAVY_DISTANCE else QUICK

static func in_recovery(mode: float, cooldown: float, attack: Dictionary) -> bool:
	return mode!=LEGACY and cooldown>float(attack.cooldown)-RECOVERY_REST

static func motion(mode: float, cooldown: float, distance: float, group_busy: bool, attack: Dictionary) -> StringName:
	if in_recovery(mode,cooldown,attack): return &"rest"
	if cooldown<=0.0 and not group_busy: return &"chase"
	if distance<RETREAT_DISTANCE and (cooldown>0.28 or group_busy): return &"retreat"
	if distance<ORBIT_DISTANCE: return &"orbit"
	if distance>58.0: return &"chase"
	return &"rest"

static func directions(intent: StringName, facing: Vector2, mode: float) -> Array[Vector2]:
	var side:=facing.orthogonal() * (-1.0 if mode==HEAVY else 1.0)
	match intent:
		&"retreat": return [-facing,(-facing+side*0.65).normalized(),(-facing-side*0.65).normalized(),side,-side]
		&"orbit": return [side,-side]
		&"chase": return [facing,(facing+side*0.65).normalized(),(facing-side*0.65).normalized()]
	return []

static func speed(intent: StringName, distance: float, walk: float) -> float:
	match intent:
		&"retreat": return RETREAT_SPEED
		&"orbit": return ORBIT_SPEED
		&"chase": return CHASE_SPEED if distance>60.0 else walk
	return 0.0
