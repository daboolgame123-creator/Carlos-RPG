extends RefCounted
## Cave-only ranged combat. Existing step_clock carries a bounded mode,
## existing lunge carries the physical evade. No extra save fields or
## invulnerability. Legacy zero finishes the old committed shot unchanged.
const LEGACY:=0.0
const NORMAL:=1.0
const RED:=2.0
const KICK:=3.0
const NORMAL_EVADE:=4.0
const RED_EVADE:=5.0
const NORMAL_OPEN:=6.0
const RED_OPEN:=7.0
const MODES:=[LEGACY,NORMAL,RED,KICK,NORMAL_EVADE,RED_EVADE,NORMAL_OPEN,RED_OPEN]
const NORMAL_TELL:=0.40
const NORMAL_COOLDOWN:=0.85
const RED_TELL:=0.72
const RED_COOLDOWN:=1.20
const RED_DISTANCE:=155.0
const KICK_TELL:=0.36
const KICK_COOLDOWN:=1.10
const KICK_TRIGGER:=28.0
const KICK_REACH:=34.0
const KICK_CONE:=0.60
const PUSH_DISTANCE:=24.0
const MOVE_SPEED:=85.0
const NORMAL_ARROW_SPEED:=210.0
const RED_ARROW_SPEED:=340.0
const ARROW_RANGE:=230.0
const REST_TIME:=0.24
const REPOSITION_END:=0.80
const NEAR_DISTANCE:=90.0
const PREFERRED_FAR:=145.0
const SIDE_SPEED:=48.0
const EVADE_DISTANCE:=48.0
const EVADE_TIME:=0.32
const EVADE_MOVE_START:=0.24
const EVADE_MOVE_END:=0.06
const EVADE_SPEED:=150.0
const EPS:=0.000001

static func red_mode(mode: float) -> bool:
	return mode in [RED,RED_EVADE,RED_OPEN]

static func evade_mode(mode: float) -> bool:
	return mode in [NORMAL_EVADE,RED_EVADE]

static func profile(mode: float,base: Dictionary) -> Dictionary:
	var p:=base.duplicate()
	if mode==LEGACY: return p
	p.speed=MOVE_SPEED
	p.tell=NORMAL_TELL
	p.cooldown=NORMAL_COOLDOWN
	if red_mode(mode):
		p.tell=RED_TELL; p.cooldown=RED_COOLDOWN; p.damage=2
	elif mode==KICK:
		p.tell=KICK_TELL; p.cooldown=KICK_COOLDOWN
		p.reach=KICK_REACH; p.cone=KICK_CONE; p.damage=0
	return p

static func choose(previous: float,distance: float) -> float:
	# Kicks cannot chain. After an evade, a shot has a full open cycle.
	if distance<=KICK_TRIGGER and previous!=KICK: return KICK
	var red:=distance>=RED_DISTANCE
	if evade_mode(previous) or previous==KICK:
		return RED_OPEN if red else NORMAL_OPEN
	return RED if red else NORMAL

static func can_evade(mode: float,cooldown: float,distance: float,closing: bool,base: Dictionary) -> bool:
	if mode not in [NORMAL,RED] or distance>EVADE_DISTANCE or (not closing and distance>28.0): return false
	var age:=float(profile(mode,base).cooldown)-cooldown
	return age>=REST_TIME-EPS and age<=0.48 and cooldown>=EVADE_TIME+EPS

static func evade_progress(threat: Dictionary) -> float:
	return 1.0-float(threat.lunge)/EVADE_TIME if evade_mode(threat.step_clock) and threat.lunge>0.0 and threat.hp>0 and threat.engaged else -1.0

static func evade_motion(previous: float,remaining: float) -> float:
	return maxf(0.0,minf(previous,EVADE_MOVE_START)-maxf(remaining,EVADE_MOVE_END))*EVADE_SPEED

static func valid(threat: Dictionary,base: Dictionary) -> bool:
	# Older snapshots use float 0.0; the snapshot validator has already
	# checked numeric type and finiteness. Normalize only for membership,
	# not integer truncation, so fractional/unknown modes stay invalid.
	if float(threat.step_clock) not in MODES: return false
	var p:=profile(threat.step_clock,base)
	if threat.windup>p.tell+EPS or threat.cooldown>p.cooldown+EPS: return false
	if threat.lunge>0.0:
		if not evade_mode(threat.step_clock) or not threat.engaged or threat.hp==0 or threat.windup>0.0 or threat.lunge>EVADE_TIME+EPS or threat.lunge>threat.cooldown+EPS: return false
		if threat.cooldown>float(p.cooldown)-REST_TIME+EPS: return false
	if evade_mode(threat.step_clock) and threat.windup>0.0: return false
	return true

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
