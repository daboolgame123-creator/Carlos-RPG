extends RefCounted
## Shared real-time recovery across weapon families. Only a committed attack
## is persisted; no resource, damage, range or target data is trusted from saves.
const Hammer=preload("res://hammer_action.gd")
const Spear=preload("res://spear_action.gd")
const Dagger=preload("res://dagger_action.gd")
const BOW_PIERCE_VERSION:=6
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
	&"axe":{"title":"سحق الأرض","windup":0.40,"reach_bonus":5.0,"cone":0.82,"bonus":1,"single":true,"pierce_guard":true},
	&"bow":{"title":"سهم مركز · اختراق","windup":0.65,"reach_bonus":24.0,"cone":1.0,"bonus":2,"single":true,"pierce_guard":false},
	&"spear":{"title":"طعنات متتابعة","windup":0.32,"reach_bonus":12.0,"cone":0.98,"bonus":1,"single":true,"pierce_guard":false},
	&"dagger":{"title":"اندفاع النصلين","windup":0.18,"reach_bonus":4.0,"cone":0.75,"bonus":1,"single":true,"pierce_guard":false},
}
var state := idle()

static func idle() -> Dictionary:
	return {"version":1,"remaining":0.0,"cooldown":0.0,"family":&"","direction":Vector2.ZERO}

func active() -> bool:
	return state.remaining>0.0

# Sword focus uses the combo timeline; this model retains only its shared Q
# recovery clock. The legacy active sword shape remains readable from disk.
func start_cooldown(replace_recovery:=false) -> bool:
	if active() or (state.cooldown>0.0 and not replace_recovery): return false
	state=idle()
	state.cooldown=COOLDOWN
	return true

func hammer_active() -> bool:
	return active() and state.family==&"axe" and state.version==Hammer.VERSION

func spear_active() -> bool:
	return active() and state.family==&"spear" and Spear.is_flurry_version(state.version)

func bow_pierce_active() -> bool:
	return active() and state.family==&"bow" and state.version==BOW_PIERCE_VERSION

func dagger_active() -> bool:
	return active() and state.family==&"dagger" and state.version==Dagger.VERSION

static func duration(family: StringName,version: int) -> float:
	if version==Dagger.VERSION: return Dagger.DURATION
	if version==Hammer.VERSION: return Hammer.WINDUP
	if Spear.is_flurry_version(version): return Spear.duration(version)
	return float(DATA[family].windup)

func windup() -> float:
	return duration(state.family,state.version)

func begin(family: StringName, direction: Vector2,version:=1,replace_recovery:=false) -> bool:
	if active() or (state.cooldown>0.0 and not replace_recovery) or not DATA.has(family) or not direction.is_finite() or direction.is_zero_approx(): return false
	if version!=1 and not (version==Hammer.VERSION and family==&"axe") and not (Spear.is_flurry_version(version) and family==&"spear") and not (version==Dagger.VERSION and family==&"dagger") and not (version==BOW_PIERCE_VERSION and family==&"bow"): return false
	var length:=duration(family,version)
	state={"version":version,"remaining":length,"cooldown":COOLDOWN,"family":family,"direction":direction.normalized()}
	return true

func cancel() -> void:
	state.version=1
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
		var previous: float=state.remaining
		state.remaining=maxf(0.0,previous-delta)
		if state.family==&"spear" and Spear.is_flurry_version(state.version):
			var hits:=Spear.contacts(previous,state.remaining,state.version)
			if not hits.is_empty(): impact={"family":state.family,"direction":state.direction,"version":state.version,"hits":hits}
			if state.remaining<=EPS: cancel()
		elif dagger_active() or (state.family==&"dagger" and state.version==Dagger.VERSION):
			var hits:=Dagger.contacts(previous,state.remaining)
			if not hits.is_empty(): impact={"family":state.family,"direction":state.direction,"version":state.version,"hits":hits}
			if state.remaining<=EPS: cancel()
		elif state.remaining<=EPS:
			impact={"family":state.family,"direction":state.direction,"version":state.version}
			cancel()
	if state.cooldown<=EPS: reset()
	return impact

static func validate(data: Variant) -> bool:
	if not data is Dictionary or data.size()!=5 or typeof(data.get("version"))!=TYPE_INT or data.version not in [1,Hammer.VERSION,Spear.VERSION,Spear.SLOW_VERSION,Dagger.VERSION,BOW_PIERCE_VERSION]: return false
	for key in ["remaining","cooldown"]:
		if typeof(data.get(key)) not in [TYPE_FLOAT,TYPE_INT] or not is_finite(float(data[key])): return false
	if not data.get("direction") is Vector2 or not data.direction.is_finite(): return false
	if typeof(data.get("family"))!=TYPE_STRING_NAME or data.remaining<0.0 or data.cooldown<=0.0 or data.cooldown>COOLDOWN: return false
	if data.remaining==0.0: return data.version==1 and data.family==&"" and data.direction==Vector2.ZERO
	if not DATA.has(data.family) or (data.version==Hammer.VERSION and data.family!=&"axe") or (Spear.is_flurry_version(data.version) and data.family!=&"spear") or (data.version==Dagger.VERSION and data.family!=&"dagger") or (data.version==BOW_PIERCE_VERSION and data.family!=&"bow"): return false
	var windup:=duration(data.family,data.version)
	return data.remaining<=windup and absf(data.direction.length()-1.0)<0.001 and absf(data.cooldown-data.remaining-(COOLDOWN-windup))<0.00001
