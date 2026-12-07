extends RefCounted
## Shared real-time recovery across weapon families. Only a committed attack
## is persisted; no resource, damage, range or target data is trusted from saves.
const COOLDOWN := 3.0
const EPS := 0.000001
const BOW_RECOVERY := 0.25
const AXE_RECOVERY := 0.35
const SPEAR_RECOVERY := 0.22
const SPEAR_TIP_START := 0.72
const SPEAR_TIP_BONUS := 1
const DAGGER_RECOVERY := 0.20
const DAGGER_MOVE_FACTOR := 0.90
const DAGGER_BACK_DOT := -0.60
const DAGGER_BACK_BONUS := 1
const DATA := {
	&"sword":{"title":"دائرة النصل","windup":0.35,"reach_bonus":12.0,"cone":-1.0,"bonus":0,"single":false,"pierce_guard":false},
	&"axe":{"title":"كاسر الدرع","windup":0.40,"reach_bonus":5.0,"cone":0.82,"bonus":1,"single":true,"pierce_guard":true},
	&"bow":{"title":"سهم مركز","windup":0.65,"reach_bonus":24.0,"cone":1.0,"bonus":2,"single":true,"pierce_guard":false},
	&"spear":{"title":"طعنة مركزة","windup":0.32,"reach_bonus":12.0,"cone":0.98,"bonus":1,"single":true,"pierce_guard":false},
	&"dagger":{"title":"طعنة خاطفة","windup":0.18,"reach_bonus":4.0,"cone":0.75,"bonus":1,"single":true,"pierce_guard":false},
}
var state := idle()

static func idle() -> Dictionary:
	return {"version":1,"remaining":0.0,"cooldown":0.0,"family":&"","direction":Vector2.ZERO}

func active() -> bool:
	return state.remaining>0.0

# Sword focus uses the combo timeline; this model retains only its shared Q
# recovery clock. The legacy active sword shape remains readable from disk.
func start_cooldown() -> bool:
	if state.cooldown>0.0: return false
	state=idle()
	state.cooldown=COOLDOWN
	return true

func begin(family: StringName, direction: Vector2) -> bool:
	if state.cooldown>0.0 or not DATA.has(family) or not direction.is_finite() or direction.is_zero_approx(): return false
	state={"version":1,"remaining":DATA[family].windup,"cooldown":COOLDOWN,"family":family,"direction":direction.normalized()}
	return true

func cancel() -> void:
	state.remaining=0.0
	state.family=&""
	state.direction=Vector2.ZERO

func reset() -> void:
	state=idle()

func advance(delta: float) -> Dictionary:
	var impact := {}
	if state.cooldown<=0.0: return impact
	state.cooldown=maxf(0.0,state.cooldown-delta)
	if active():
		state.remaining=maxf(0.0,state.remaining-delta)
		if state.remaining<=EPS:
			impact={"family":state.family,"direction":state.direction}
			cancel()
	if state.cooldown<=EPS: reset()
	return impact

static func validate(data: Variant) -> bool:
	if not data is Dictionary or data.size()!=5 or data.get("version")!=1: return false
	for key in ["remaining","cooldown"]:
		if typeof(data.get(key)) not in [TYPE_FLOAT,TYPE_INT] or not is_finite(float(data[key])): return false
	if not data.get("direction") is Vector2 or not data.direction.is_finite(): return false
	if typeof(data.get("family"))!=TYPE_STRING_NAME or data.remaining<0.0 or data.cooldown<=0.0 or data.cooldown>COOLDOWN: return false
	if data.remaining==0.0: return data.family==&"" and data.direction==Vector2.ZERO
	if not DATA.has(data.family): return false
	var windup: float=DATA[data.family].windup
	return data.remaining<=windup and absf(data.direction.length()-1.0)<0.001 and absf(data.cooldown-data.remaining-(COOLDOWN-windup))<0.00001
