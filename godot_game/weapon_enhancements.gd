extends RefCounted
## Reusable learned effects. The active phase and its recovery are exclusive
## per definition, independent across definitions, and persistent.
const DATA: Dictionary={
	&"ember":{"label":"لهب","active":7.0,"recovery":10.0,"color":Color("#ff934d")},
	&"power":{"label":"قوة","active":6.0,"recovery":12.0,"color":Color("#f5ce77")},
	&"stride":{"label":"خطوة خفيفة","active":8.0,"recovery":9.0,"color":Color("#88e4bf")},
}
var slots:=1
var equipped: Array[StringName]=[]
var timers: Dictionary={}

func configure(count: int, ids: Array[StringName], in_combat: bool) -> bool:
	if in_combat or count<slots or count>DATA.size() or ids.size()>count: return false
	var seen: Dictionary={}
	for id in ids:
		if not DATA.has(id) or seen.has(id): return false
		seen[id]=true
	for id in timers:
		if active(id) and not seen.has(id): return false
	slots=count
	equipped.assign(ids)
	return true

func activate(index: int) -> StringName:
	if index<0 or index>=equipped.size(): return &""
	var id: StringName=equipped[index]
	if timers.has(id): return &""
	timers[id]={"active":DATA[id].active,"recovery":0.0}
	return id

func active(id: StringName) -> bool:
	return float(timers.get(id,{}).get("active",0.0))>0.0

func advance(delta: float) -> void:
	if not is_finite(delta) or delta<=0.0: return
	for id in timers.keys():
		var clock: Dictionary=timers[id]
		var left: float=delta
		if clock.active>0.0:
			var spent:=minf(left,float(clock.active))
			clock.active=maxf(0.0,float(clock.active)-spent)
			left-=spent
			if clock.active<=0.0: clock.recovery=DATA[id].recovery
		if clock.active<=0.0:
			clock.recovery=maxf(0.0,float(clock.recovery)-left)
			if clock.recovery<=0.0: timers.erase(id)

func capture() -> Dictionary:
	return {"slots":slots,"equipped":equipped.duplicate(),"timers":timers.duplicate(true)}

func restore(data: Dictionary) -> void:
	slots=data.get("slots",1)
	equipped.assign(data.get("equipped",[]))
	timers=data.get("timers",{}).duplicate(true)

static func _number(v: Variant, maximum: float) -> bool:
	return (v is int or v is float) and is_finite(float(v)) and v>=0.0 and v<=maximum

static func valid(data: Variant) -> bool:
	if not data is Dictionary or data.size()!=3 or not data.get("slots") is int or data.slots not in [1,2,3]: return false
	if not data.get("equipped") is Array or data.equipped.size()>data.slots or not data.get("timers") is Dictionary or data.timers.size()>DATA.size(): return false
	var seen: Dictionary={}
	for id in data.equipped:
		if not id is StringName or not DATA.has(id) or seen.has(id): return false
		seen[id]=true
	for id in data.timers:
		if not id is StringName or not DATA.has(id): return false
		var clock: Variant=data.timers[id]
		if not clock is Dictionary or clock.size()!=2 or not _number(clock.get("active"),DATA[id].active) or not _number(clock.get("recovery"),DATA[id].recovery): return false
		if (clock.active>0.0)==(clock.recovery>0.0) or (clock.active>0.0 and not seen.has(id)): return false
	return true
