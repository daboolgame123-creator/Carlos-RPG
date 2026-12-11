extends RefCounted
## Physical roll, funded per commitment by stamina. Only a tiny hidden
## separation between completed rolls; no immunity or collision changes.
const DURATION := 0.20
const GAP := 0.08
const COOLDOWN := DURATION+GAP
const LEGACY_COOLDOWN := 0.90
const SPEED := 340.0
# Dagger sidestep shares the physical evade clock, but preserves the
# chosen facing and only moves laterally. No immunity or attack.
const STEP_VERSION:=3
const WEIGHT_VERSION:=4
const STEP_DURATION:=0.15
const STEP_SPEED:=200.0
const STEP_GAP:=0.25
const STEP_COST:=8.0
const STEP_COOLDOWN:=STEP_DURATION+STEP_GAP
const EPS := 0.000001
var state := idle()

static func idle() -> Dictionary:
	return {"version":2,"remaining":0.0,"cooldown":0.0,"direction":Vector2.ZERO}

func active() -> bool:
	return state.remaining > 0.0

static func gap_for_load(load: int) -> float:
	return GAP+0.025*clampi(load,0,2)

func begin(direction: Vector2, load:=0) -> bool:
	if active() or state.cooldown > 0.0 or not direction.is_finite() or direction.is_zero_approx(): return false
	load=clampi(load,0,2)
	state = {"version":2,"remaining":DURATION,"cooldown":COOLDOWN,"direction":direction.normalized()}
	if load>0:
		state.version=WEIGHT_VERSION
		state.load=load
		state.cooldown=DURATION+gap_for_load(load)
	return true

func sidestepping() -> bool:
	return active() and state.version==STEP_VERSION

func motion_duration() -> float:
	return STEP_DURATION if sidestepping() else DURATION

func motion_speed() -> float:
	return STEP_SPEED if sidestepping() else SPEED

func locked_heading() -> Vector2:
	return state.facing if sidestepping() else state.direction

func progress() -> float:
	return clampf(1.0-float(state.remaining)/motion_duration(),0.0,1.0) if active() else 0.0

func begin_sidestep(heading: Vector2,movement: Vector2) -> bool:
	if active() or state.cooldown>0.0 or not heading.is_finite() or heading.is_zero_approx() or not movement.is_finite(): return false
	var aim:=heading.normalized()
	var side:=Vector2(-aim.y,aim.x)
	# Screen-clockwise relative to aim is the neutral default; the
	# player's projected movement chooses the other side explicitly.
	if movement.dot(side)<-0.10: side=-side
	state={"version":STEP_VERSION,"remaining":STEP_DURATION,"cooldown":STEP_COOLDOWN,"direction":side,"facing":aim}
	return true

func cancel() -> void:
	state.remaining=0.0
	state.direction=Vector2.ZERO
	if state.version==STEP_VERSION: state.facing=Vector2.ZERO
	state.cooldown=minf(float(state.cooldown),STEP_GAP if state.version==STEP_VERSION else gap_for_load(state.get("load",0)))

func reset() -> void:
	state=idle()

func advance(delta: float) -> void:
	if state.cooldown <= 0.0: return
	state.cooldown=maxf(0.0,state.cooldown-delta)
	state.remaining=maxf(0.0,state.remaining-delta)
	if state.remaining <= EPS: cancel()
	if state.cooldown <= EPS: reset()

static func upgrade_save(data: Dictionary) -> Dictionary:
	var result:=data.duplicate()
	if result.version==1:
		result.version=2
		# Finish any already-paid motion without a second charge. Retire the
		# obsolete long lockout, including cancelled old actions.
		result.cooldown=float(result.remaining)+GAP if result.remaining>0.0 else minf(float(result.cooldown),GAP)
	return result

static func validate(data: Variant) -> bool:
	if not data is Dictionary or typeof(data.get("version"))!=TYPE_INT or data.version not in [1,2,STEP_VERSION,WEIGHT_VERSION]: return false
	var step: bool=data.version==STEP_VERSION
	var weighted: bool=data.version==WEIGHT_VERSION
	if data.size()!=(5 if step or weighted else 4): return false
	if weighted and (not data.get("load") is int or int(data.load) not in [1,2]): return false
	if not data.has_all(["version","remaining","cooldown","direction"]): return false
	if step and (not data.get("facing") is Vector2 or not data.facing.is_finite()): return false
	for key in ["remaining","cooldown"]:
		if typeof(data.get(key)) not in [TYPE_FLOAT,TYPE_INT] or not is_finite(float(data[key])): return false
	if not data.get("direction") is Vector2 or not data.direction.is_finite(): return false
	var duration:=STEP_DURATION if step else DURATION
	var gap:=STEP_GAP if step else gap_for_load(data.get("load",0))
	var maximum:=LEGACY_COOLDOWN if data.version==1 else duration+gap
	if data.remaining<0.0 or data.remaining>duration or data.cooldown<=0.0 or data.cooldown>maximum: return false
	if data.remaining==0.0:
		return data.direction==Vector2.ZERO and (not step or data.facing==Vector2.ZERO) and (data.version==1 or data.cooldown<=gap+EPS)
	if step and (absf(data.facing.length()-1.0)>=0.001 or absf(data.facing.dot(data.direction))>=0.001): return false
	return absf(data.direction.length()-1.0)<0.001 and absf(data.cooldown-data.remaining-(maximum-duration))<0.00001
