extends RefCounted
## One directional deflection, not universal immunity or another resource.
const WINDOW := 0.35
const COOLDOWN := 1.20
const CONE := 0.5
const EPS := 0.000001
var state := idle()

static func idle() -> Dictionary:
	return {"version":1,"remaining":0.0,"cooldown":0.0,"direction":Vector2.ZERO}

func active() -> bool:
	return state.remaining>0.0

func begin(direction: Vector2) -> bool:
	if state.cooldown>0.0 or not direction.is_finite() or direction.is_zero_approx(): return false
	state={"version":1,"remaining":WINDOW,"cooldown":COOLDOWN,"direction":direction.normalized()}
	return true

func cancel() -> void:
	state.remaining=0.0
	state.direction=Vector2.ZERO

func reset() -> void:
	state=idle()

func deflect(toward_source: Vector2) -> bool:
	if not active() or not toward_source.is_finite() or toward_source.is_zero_approx(): return false
	if state.direction.dot(toward_source.normalized())<CONE: return false
	cancel()
	return true

func advance(delta: float) -> void:
	if state.cooldown<=0.0: return
	state.cooldown=maxf(0.0,state.cooldown-delta)
	state.remaining=maxf(0.0,state.remaining-delta)
	if state.remaining<=EPS: cancel()
	if state.cooldown<=EPS: reset()

static func validate(data: Variant) -> bool:
	if not data is Dictionary or data.size()!=4 or data.get("version")!=1: return false
	for key in ["remaining","cooldown"]:
		if typeof(data.get(key)) not in [TYPE_FLOAT,TYPE_INT] or not is_finite(float(data[key])): return false
	if not data.get("direction") is Vector2 or not data.direction.is_finite(): return false
	if data.remaining<0.0 or data.remaining>WINDOW or data.cooldown<=0.0 or data.cooldown>COOLDOWN: return false
	if data.remaining==0.0: return data.direction==Vector2.ZERO
	return absf(data.direction.length()-1.0)<0.001 and absf(data.cooldown-data.remaining-(COOLDOWN-WINDOW))<0.00001
