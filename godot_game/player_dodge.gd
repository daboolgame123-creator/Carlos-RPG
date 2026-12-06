extends RefCounted
## Physical roll, funded per commitment by stamina. Only a tiny hidden
## separation between completed rolls; no immunity or collision changes.
const DURATION := 0.20
const GAP := 0.08
const COOLDOWN := DURATION+GAP
const LEGACY_COOLDOWN := 0.90
const SPEED := 340.0
const EPS := 0.000001
var state := idle()

static func idle() -> Dictionary:
	return {"version":2,"remaining":0.0,"cooldown":0.0,"direction":Vector2.ZERO}

func active() -> bool:
	return state.remaining > 0.0

func begin(direction: Vector2) -> bool:
	if active() or state.cooldown > 0.0 or not direction.is_finite() or direction.is_zero_approx(): return false
	state = {"version":2,"remaining":DURATION,"cooldown":COOLDOWN,"direction":direction.normalized()}
	return true

func cancel() -> void:
	state.remaining=0.0
	state.direction=Vector2.ZERO
	state.cooldown=minf(float(state.cooldown),GAP)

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
	if not data is Dictionary or data.size()!=4 or typeof(data.get("version"))!=TYPE_INT or data.version not in [1,2]: return false
	for key in ["remaining","cooldown"]:
		if typeof(data.get(key)) not in [TYPE_FLOAT,TYPE_INT] or not is_finite(float(data[key])): return false
	if not data.get("direction") is Vector2 or not data.direction.is_finite(): return false
	var maximum:=LEGACY_COOLDOWN if data.version==1 else COOLDOWN
	if data.remaining<0.0 or data.remaining>DURATION or data.cooldown<=0.0 or data.cooldown>maximum: return false
	if data.remaining==0.0:
		return data.direction==Vector2.ZERO and (data.version==1 or data.cooldown<=GAP+EPS)
	return absf(data.direction.length()-1.0)<0.001 and absf(data.cooldown-data.remaining-(maximum-DURATION))<0.00001
