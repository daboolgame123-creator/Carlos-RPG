extends RefCounted
## Held directional sword guard. Input is transient, never a timed action
## or a saved promise to block a future hit after restarting the game.
const Defense=preload("res://defense_contract.gd")
const CONE := 0.5
const MOVE_FACTOR := 0.35
# Hammer: one committed brace, not a held shield. The shared normal
# recovery clock is paid on start; this transient contact window is not saved.
const BRACE_COST:=16.0
const BRACE_WINDOW:=0.30
const BRACE_RECOVERY:=0.80
const BRACE_MOVE_FACTOR:=0.25
const BRACE_REDUCTION:=2
# A spear intercept is a short planted commitment against actual
# forward travel, not another incoming-damage reduction.
const INTERCEPT_COST:=12.0
const INTERCEPT_WINDOW:=0.36
const INTERCEPT_RECOVERY:=0.70
const INTERCEPT_REACH:=55.0
const INTERCEPT_CONE:=0.94
const INTERCEPT_APPROACH:=0.80
const LEGACY_WINDOW := 0.35
const LEGACY_COOLDOWN := 1.20
var state := idle()
var broken:=false
var brace_left:=0.0
var shield_active:=false
var perfect_left:=0.0
var timed_family: StringName=&""

static func idle() -> Dictionary:
	return {"direction":Vector2.ZERO}

func active() -> bool: return not state.direction.is_zero_approx()

func begin(direction: Vector2) -> bool:
	if broken or active() or not direction.is_finite() or direction.is_zero_approx(): return false
	state.direction=direction.normalized()
	return true

# Limited shield contract for the combat lab; no item or shop is created.
func begin_shield(direction: Vector2) -> bool:
	if not begin(direction): return false
	shield_active=true
	perfect_left=Defense.SHIELD_PERFECT_TIME
	return true

func close_perfect_window() -> void:
	perfect_left=0.0

func timed_active() -> bool:
	return active() and brace_left>0.0 and timed_family!=&""

func bracing() -> bool:
	return timed_active() and timed_family==&"axe"

func intercepting() -> bool:
	return timed_active() and timed_family==&"spear"

func _begin_timed(direction: Vector2,family: StringName,window: float) -> bool:
	if not begin(direction): return false
	timed_family=family
	brace_left=window
	return true

func begin_brace(direction: Vector2) -> bool:
	return _begin_timed(direction,&"axe",BRACE_WINDOW)

func begin_intercept(direction: Vector2) -> bool:
	return _begin_timed(direction,&"spear",INTERCEPT_WINDOW)

func movement_factor() -> float:
	if intercepting(): return 0.0
	return BRACE_MOVE_FACTOR if bracing() else MOVE_FACTOR

# Caller must separately establish live charge, same-space and actual
# legal terrain motion. No contact for standing, retreating, or flank.
static func intercept_contact(heading: Vector2,offset: Vector2,motion: Vector2,reach: float) -> bool:
	if not heading.is_finite() or not offset.is_finite() or not motion.is_finite() or not is_finite(reach): return false
	if heading.is_zero_approx() or offset.is_zero_approx() or motion.length_squared()<=0.000001 or reach<=0.0: return false
	var toward_enemy:=offset.normalized()
	return offset.length()<=minf(reach,INTERCEPT_REACH) and heading.normalized().dot(toward_enemy)>=INTERCEPT_CONE and motion.normalized().dot(-toward_enemy)>=INTERCEPT_APPROACH

func advance(delta: float) -> void:
	perfect_left=maxf(0.0,perfect_left-delta)
	if not timed_active(): return
	brace_left=maxf(0.0,brace_left-delta)
	if brace_left<=0.000001: cancel()

func cancel() -> void:
	state.direction=Vector2.ZERO
	brace_left=0.0
	timed_family=&""
	shield_active=false
	perfect_left=0.0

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
