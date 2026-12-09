extends RefCounted
## Held directional sword guard. Input is transient, never a timed action
## or a saved promise to block a future hit after restarting the game.
const CONE := 0.5
const MOVE_FACTOR := 0.35
# Hammer: one committed brace, not a held shield. The shared normal
# recovery clock is paid on start; this transient contact window is not saved.
const BRACE_COST:=16.0
const BRACE_WINDOW:=0.30
const BRACE_RECOVERY:=0.80
const BRACE_MOVE_FACTOR:=0.25
const BRACE_REDUCTION:=2
const LEGACY_WINDOW := 0.35
const LEGACY_COOLDOWN := 1.20
var state := idle()
var broken:=false
var brace_left:=0.0

static func idle() -> Dictionary:
	return {"direction":Vector2.ZERO}

func active() -> bool: return not state.direction.is_zero_approx()

func begin(direction: Vector2) -> bool:
	if broken or active() or not direction.is_finite() or direction.is_zero_approx(): return false
	state.direction=direction.normalized()
	return true

func bracing() -> bool:
	return active() and brace_left>0.0

func begin_brace(direction: Vector2) -> bool:
	if not begin(direction): return false
	brace_left=BRACE_WINDOW
	return true

func advance(delta: float) -> void:
	if not bracing(): return
	brace_left=maxf(0.0,brace_left-delta)
	if brace_left<=0.000001: cancel()

func cancel() -> void:
	state.direction=Vector2.ZERO
	brace_left=0.0

func reset() -> void:
	cancel()
	broken=false

func break_guard() -> void:
	cancel()
	broken=true

func deflect(toward_source: Vector2) -> bool:
	return active() and toward_source.is_finite() and not toward_source.is_zero_approx() and state.direction.dot(toward_source.normalized())>=CONE

# Validate old snapshots exactly as before; their timed input is discarded
# on resume, but any stamina actually spent remains in the resource state.
static func validate(data: Variant) -> bool:
	if not data is Dictionary or data.size()!=4 or data.get("version")!=1: return false
	for key in ["remaining","cooldown"]:
		if typeof(data.get(key)) not in [TYPE_FLOAT,TYPE_INT] or not is_finite(float(data[key])): return false
	if not data.get("direction") is Vector2 or not data.direction.is_finite(): return false
	if data.remaining<0.0 or data.remaining>LEGACY_WINDOW or data.cooldown<=0.0 or data.cooldown>LEGACY_COOLDOWN: return false
	if data.remaining==0.0: return data.direction==Vector2.ZERO
	return absf(data.direction.length()-1.0)<0.001 and absf(data.cooldown-data.remaining-(LEGACY_COOLDOWN-LEGACY_WINDOW))<0.00001
