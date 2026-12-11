extends RefCounted
## A hit can break balance only during an allowed attack phase. Resistance
## cannot be refreshed by more hits, including simultaneous group contacts.
const BUILD:=&"build"
const STAGGER:=&"stagger"
const RESIST:=&"resist"
const MEMORY:=0.85
const RESIST_TIME:=1.20
const ENEMY_TIME:=0.40
const PLAYER_TIME:=0.25
const EPS:=0.000001
const PROFILE: Dictionary={&"bear":5,&"armored":7,&"guardian":9,&"player":5}
var states: Dictionary={}

static func threshold(kind: StringName, executing: bool) -> int:
	return int(PROFILE.get(kind,0))+(3 if executing and PROFILE.has(kind) else 0)

func phase(id: StringName) -> StringName:
	return states.get(id,{}).get("phase",&"")

func hit(id: StringName, kind: StringName, impulse: int, interruptible: bool, executing:=false) -> bool:
	var gate:=threshold(kind,executing)
	if impulse<=0 or gate<=0 or phase(id) in [STAGGER,RESIST]: return false
	var pressure:=int(states.get(id,{}).get("pressure",0))+impulse
	if interruptible and pressure>=gate:
		states[id]={"phase":STAGGER,"left":PLAYER_TIME if kind==&"player" else ENEMY_TIME,"pressure":0}
		return true
	states[id]={"phase":BUILD,"left":MEMORY,"pressure":mini(pressure,threshold(kind,false))}
	return false

static func next_legacy_phase(phase: StringName, overshoot: float, resistance: float) -> float:
	return maxf(0.0,resistance+overshoot) if phase==STAGGER else 0.0

func advance(id: StringName,delta: float) -> void:
	if not states.has(id) or not is_finite(delta) or delta<=0.0: return
	var entry: Dictionary=states[id]
	var left:=float(entry.left)-delta
	entry.left=maxf(left,0.0)
	if entry.left>EPS: return
	var resist:=next_legacy_phase(entry.phase,left,RESIST_TIME)
	if resist>EPS: states[id]={"phase":RESIST,"left":resist,"pressure":0}
	else: states.erase(id)

static func valid(data: Variant, threats: Array, player_hp: Variant) -> bool:
	if not data is Dictionary or data.is_empty() or data.size()>threats.size()+1: return false
	for id in data:
		if not id is StringName: return false
		var kind: StringName=&"player" if id==&"player" and player_hp is int and player_hp>0 else &""
		if id!=&"player":
			for t in threats:
				if t.id==id and t.hp>0 and not t.pose.is_empty():
					kind=t.kind
					break
		if not PROFILE.has(kind): return false
		var s: Variant=data[id]
		if not s is Dictionary or s.size()!=3 or not s.has_all(["phase","left","pressure"]): return false
		if not s.phase is StringName or s.phase not in [BUILD,STAGGER,RESIST] or not s.pressure is int: return false
		if not (s.left is int or s.left is float) or not is_finite(float(s.left)): return false
		var max_time: float=MEMORY if s.phase==BUILD else (RESIST_TIME if s.phase==RESIST else (PLAYER_TIME if kind==&"player" else ENEMY_TIME))
		if s.left<=0.0 or s.left>max_time: return false
		if s.phase==BUILD and (s.pressure<=0 or s.pressure>threshold(kind,false)): return false
		if s.phase!=BUILD and s.pressure!=0: return false
	return true
