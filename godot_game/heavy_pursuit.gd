extends RefCounted
## Player-facing heavy defender pursuit. Existing step_clock, windup,
## lunge and cooldown are the only clocks; the reserved mode is distinct
## from older ordinary attacks. No input reading, no tracking after tell.
const MODE:=20.0
const EPS:=0.000001
const DATA: Dictionary={
	&"bear":{"tell":0.40,"travel":0.50,"speed":240.0,"reach":38.0,"cone":0.70,"cooldown":1.45,"min_gap":40.0,"max_gap":84.0},
	&"armored":{"tell":0.36,"travel":0.40,"speed":210.0,"reach":54.0,"cone":0.80,"cooldown":1.40,"min_gap":34.0,"max_gap":76.0},
}

static func active(threat: Dictionary) -> bool:
	return DATA.has(threat.kind) and threat.step_clock==MODE

static func profile(kind: StringName,base: Dictionary) -> Dictionary:
	var p:=base.duplicate()
	var attack: Dictionary=DATA[kind]
	for key in ["tell","reach","cone","cooldown"]: p[key]=attack[key]
	return p

static func can_start(kind: StringName,gap: float,away_speed: float) -> bool:
	if not DATA.has(kind): return false
	var p: Dictionary=DATA[kind]
	return gap>=p.min_gap and gap<=p.max_gap and away_speed>=28.0

# A wounded defender can use its existing announced rush to close a
# visible ranged gap even when the shooter stands still. The wider
# activation band does not change the rush travel, contact or recovery.
const RANGED_START_MAX: Dictionary={&"bear":180.0,&"armored":150.0}

static func can_close_ranged_gap(kind: StringName,gap: float) -> bool:
	if not RANGED_START_MAX.has(kind): return false
	return gap>=float(DATA[kind].min_gap) and gap<=float(RANGED_START_MAX[kind])

static func valid(threat: Dictionary) -> bool:
	if not active(threat): return true
	var p: Dictionary=DATA[threat.kind]
	if not threat.engaged or threat.hp<=0: return false
	var phases:=int(threat.windup>0.0)+int(threat.lunge>0.0)+int(threat.cooldown>0.0)
	return phases==1 and threat.windup<=float(p.tell)+EPS and threat.lunge<=float(p.travel)+EPS and threat.cooldown<=float(p.cooldown)+EPS

static func pose(threat: Dictionary) -> Dictionary:
	if not active(threat): return {"phase":&"","progress":0.0}
	var p: Dictionary=DATA[threat.kind]
	if threat.windup>0.0: return {"phase":&"load","progress":clampf(1.0-float(threat.windup)/float(p.tell),0.0,1.0)}
	if threat.lunge>0.0: return {"phase":&"rush","progress":clampf(1.0-float(threat.lunge)/float(p.travel),0.0,1.0)}
	return {"phase":&"recover","progress":clampf(1.0-float(threat.cooldown)/float(p.cooldown),0.0,1.0)}
