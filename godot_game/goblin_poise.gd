extends RefCounted
## Orthogonal to the existing AI/attack state. Only confirmed, unmitigated
## ordinary sword hits on living unclaimed melee goblins enter this pilot.
## One light hit builds pressure; a second within the window or a finisher
## breaks balance. Damage and hit feedback are never suppressed by poise.
const ImpactBalance=preload("res://impact_balance.gd")
const Tactics=preload("res://goblin_tactics.gd")
const BUILD:=&"build"
const STAGGER:=&"stagger"
const RESIST:=&"resist"
const MEMORY:=0.85
const STAGGER_TIME:=0.60
const RESIST_TIME:=1.20
const EPS:=0.000001
var states: Dictionary={}
# Session-only diagnostics: never saved or used for combat decisions.
var break_counts: Dictionary={}

func phase(id: StringName) -> StringName:
	return states.get(id,{}).get("phase",&"")

func remaining(id: StringName) -> float:
	return float(states.get(id,{}).get("time",0.0))

func clear(id: StringName) -> void:
	states.erase(id)

func hit(id: StringName,move: int) -> bool:
	if move not in [1,2,3]: return false
	var current:=phase(id)
	if current==STAGGER or current==RESIST: return false
	if current==BUILD or move==3:
		states[id]={"phase":STAGGER,"time":STAGGER_TIME}
		break_counts[id]=int(break_counts.get(id,0))+1
		return true
	states[id]={"phase":BUILD,"time":MEMORY}
	return false

func advance(id: StringName,delta: float) -> void:
	if not states.has(id) or not is_finite(delta) or delta<=0.0: return
	var entry: Dictionary=states[id]
	var left: float=float(entry.time)-delta
	if left>EPS:
		entry.time=left
		return
	var resist:=ImpactBalance.next_legacy_phase(entry.phase,left,RESIST_TIME)
	if resist>EPS:
		states[id]={"phase":RESIST,"time":resist}
		return
	clear(id)

func capture() -> Dictionary:
	return states.duplicate(true)

static func valid(data: Variant,threats: Array) -> bool:
	# No idle extension; only existing, alive, loaded melee goblins.
	if not data is Dictionary or data.is_empty() or data.size()>threats.size(): return false
	for id in data:
		if not id is StringName: return false
		var threat: Dictionary={}
		for candidate in threats:
			if candidate.id==id:
				threat=candidate
				break
		if threat.is_empty() or not Tactics.is_melee_kind(threat.kind) or threat.hp<=0 or threat.pose.is_empty(): return false
		var entry: Variant=data[id]
		if not entry is Dictionary or entry.size()!=2 or not entry.has("phase") or not entry.has("time"): return false
		if entry.phase not in [BUILD,STAGGER,RESIST] or not entry.phase is StringName or typeof(entry.time) not in [TYPE_INT,TYPE_FLOAT]: return false
		var limit:=MEMORY if entry.phase==BUILD else (STAGGER_TIME if entry.phase==STAGGER else RESIST_TIME)
		if not is_finite(float(entry.time)) or entry.time<=0.0 or entry.time>limit: return false
		if entry.phase==STAGGER and (threat.windup!=0.0 or threat.cooldown!=0.0 or threat.lunge!=0.0 or threat.step_clock!=0.0 or not threat.engaged or threat.pose.warning.time!=0.0 or threat.pose.swing!=0.0 or not threat.pose.velocity.is_zero_approx()):
			return false
	return true
