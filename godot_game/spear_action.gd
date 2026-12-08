extends RefCounted
## One committed three-thrust clock; no target lock or saved hit list.
const VERSION:=3
const DURATION:=0.60
const CONTACTS: Array[float]=[0.28,0.44,0.60]
const MOVE_FACTOR:=0.60
const BLEED_DURATION:=1.50
const BLEED_INTERVAL:=0.75
const EPS:=0.000001

static func contacts(previous: float,current: float) -> Array[int]:
	var hits: Array[int]=[]
	for i in CONTACTS.size():
		var boundary:=DURATION-CONTACTS[i]
		if previous>boundary+EPS and current<=boundary+EPS: hits.append(i+1)
	return hits

static func damage_factor(index: int) -> float:
	return 1.0 if index==3 else 0.55

static func can_bleed(kind: StringName) -> bool:
	return kind in [&"wolf",&"bear",&"goblin",&"archer"]

static func bleed_ticks(previous: float,current: float) -> int:
	var count:=0
	for boundary in [BLEED_INTERVAL,0.0]:
		if previous>boundary+EPS and current<=boundary+EPS: count+=1
	return count

static func valid_bleeds(data: Variant,threats: Array) -> bool:
	if not data is Dictionary or data.is_empty() or data.size()>threats.size(): return false
	for id in data:
		if not id is StringName: return false
		var t: Dictionary={}
		for candidate in threats:
			if candidate.id==id:
				t=candidate
				break
		if t.is_empty() or t.hp<=0 or t.pose.is_empty() or not can_bleed(t.kind): return false
		var left: Variant=data[id]
		if typeof(left) not in [TYPE_INT,TYPE_FLOAT] or not is_finite(float(left)) or left<=EPS or left>BLEED_DURATION: return false
	return true
