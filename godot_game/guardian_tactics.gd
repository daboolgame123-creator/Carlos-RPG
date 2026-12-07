extends RefCounted
## Existing modes 0-3 retain the exact released save contracts.
## New phase-two rush is mode 4; the shorter follow-up sweep is 5.
## lunge is a bounded charge clock, not a second attack or a new save field.
const IDLE:=0.0
const SWEEP:=1.0
const SLAM:=2.0
const LEGACY_THRUST:=3.0
const CHARGE:=4.0
const FOLLOWUP:=5.0
const MODES:=[IDLE,SWEEP,SLAM,LEGACY_THRUST,CHARGE,FOLLOWUP]
const ESCALATION_HP:=12
const CHARGE_TIME:=0.40
const CHARGE_SPEED:=180.0
const CHARGE_RADIUS:=22.0
const CHARGE_REACH:=96.0
const CHARGE_RECOVERY:=1.20
const EPS:=0.000001

static func profile(mode: float,base: Dictionary) -> Dictionary:
	var p:=base.duplicate()
	match mode:
		SLAM: p.merge({"reach":63.0,"cone":-1.0,"tell":0.90,"cooldown":1.45,"damage":3},true)
		LEGACY_THRUST: p.merge({"reach":96.0,"cone":0.94,"tell":0.90,"cooldown":1.10,"damage":2},true)
		CHARGE: p.merge({"reach":CHARGE_REACH,"cone":0.94,"tell":0.90,"cooldown":CHARGE_RECOVERY,"damage":2},true)
		FOLLOWUP: p.merge({"reach":54.0,"cone":0.40,"tell":0.62,"cooldown":0.95,"damage":2},true)
	return p

static func choose(previous: float,hp: int,distance: float) -> float:
	if hp>ESCALATION_HP: return SLAM if previous==SWEEP else SWEEP
	# After a rush, always offer a full opening before a familiar
	# close-range attack. Never chain rushes or cancel recovery.
	if previous==CHARGE: return FOLLOWUP if distance<=54.0 else SLAM
	return CHARGE

static func charge_progress(threat: Dictionary) -> float:
	if threat.step_clock==CHARGE and threat.hp>0 and threat.engaged and threat.lunge>0.0:
		return clampf(1.0-float(threat.lunge)/CHARGE_TIME,0.0,1.0)
	return -1.0

static func valid(threat: Dictionary,base: Dictionary) -> bool:
	var mode:=float(threat.step_clock)
	if mode not in MODES: return false
	if mode>=LEGACY_THRUST and threat.hp>ESCALATION_HP: return false
	var p:=profile(mode,base)
	if threat.windup>p.tell+EPS or threat.cooldown>p.cooldown+EPS or (threat.windup>0.0 and mode==IDLE): return false
	if threat.lunge>0.0:
		if mode!=CHARGE or not threat.engaged or threat.hp<=0 or threat.windup>0.0 or threat.cooldown>0.0 or threat.lunge>CHARGE_TIME+EPS: return false
	return true


# World-space attack footprints, not the acquisition range. Samples are
# sparse surface details, with a maximum radius taken from the combat profile.
static func cue_anchor(mode: float,point: Vector2,aim: Vector2,travel: float) -> Vector2:
	if mode!=CHARGE: return Vector2.ZERO
	return aim*clampf(point.dot(aim),0.0,travel)

static func cue_points(mode: float,aim: Vector2,reach: float,cone: float,travel: float) -> PackedVector2Array:
	var points:=PackedVector2Array()
	if mode==IDLE: return points
	if mode==CHARGE:
		# The damage region is the capsule swept by the moving center,
		# not the 96-unit acquisition cone.
		var side:=aim.orthogonal()
		for i in range(7):
			var center:=aim*travel*float(i)/6.0
			points.append(center+side*CHARGE_RADIUS)
			points.append(center-side*CHARGE_RADIUS)
		for i in range(1,6):
			var angle:=lerpf(-PI/2.0,PI/2.0,float(i)/6.0)
			points.append(aim*travel+aim.rotated(angle)*CHARGE_RADIUS)
			points.append(-aim.rotated(angle)*CHARGE_RADIUS)
		return points
	if mode==SLAM:
		for i in range(18):
			var dir:=Vector2.from_angle(float(i)*TAU/18.0)
			points.append(dir*reach)
			if i%2==0: points.append(dir.rotated(0.14)*reach*0.56)
		return points
	var half:=acos(clampf(cone,-1.0,1.0))
	for i in range(11):
		var dir:=aim.rotated(lerpf(-half,half,float(i)/10.0))
		points.append(dir*reach)
		if i%2==0: points.append(dir*reach*0.63)
	for side in [-1.0,1.0]:
		points.append(aim.rotated(half*float(side))*reach*0.34)
	return points
