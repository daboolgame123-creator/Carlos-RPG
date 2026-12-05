extends RefCounted
# Native economic policy. Economy is the only job dispatcher and goods ledger;
# Resident remains the only movement implementation. No independent world tick.
const E = preload("res://economy.gd")
const VILLAGES := [&"oak",&"willow"]
const SITES := {
	&"oak_field":{"village":&"oak","recipe":&"farm","position":Vector2(270,224)},
	&"willow_field":{"village":&"willow","recipe":&"farm","position":Vector2(2436,-186)},
	&"oak_well":{"village":&"oak","recipe":&"water","position":Vector2(350,352)},
	&"willow_well":{"village":&"willow","recipe":&"water","position":Vector2(1886,-227)},
	&"oak_fuel":{"village":&"oak","recipe":&"wood","position":Vector2(520,442)},
	&"willow_fuel":{"village":&"willow","recipe":&"wood","position":Vector2(2121,-344)},
	&"oak_bake":{"village":&"oak","recipe":&"bake","position":Vector2(385,274)},
	&"willow_bake":{"village":&"willow","recipe":&"bake","position":Vector2(1921,-302)},
}
# Primary professions are not changed. Merchants retain their native presence.
const SKILLS := {&"rashid":[&"farm",&"seed"],&"maryam":[&"farm",&"seed"],
	&"hazem":[&"wood",&"water"],&"suhail":[&"wood",&"water"],
	&"adel":[&"bake"],&"faris":[&"bake"],&"salma":[],&"layla":[]}
const RESERVE := {&"bread":20,&"grain":8,&"wood":4,&"seed":1,&"water":2}
var _economy: WeakRef
var economy: RefCounted:
	get: return _economy.get_ref()
var state := {}

func configure(owner: RefCounted) -> void:
	_economy = weakref(owner)
	economy.village_policy = self
	_initialize(economy.now)

func _initialize(hour: float) -> void:
	state = {"version":1,"start":hour,"now":hour,"next_think":hour,"villages":{},"tasks":{},
		"cooldown":{},"created":economy._bag(),"metrics":{},"serial":0}
	for v in VILLAGES:
		state.villages[v] = {"inventory":economy._bag(),"copper":0,"wood_quota":6.0,"water_quota":4.0,
			"seed_right":2,"wood_harvested":0,"water_harvested":0,"seed_harvested":0}
	for id in SKILLS: state.cooldown[id] = hour

func _count(key: String, quantity: Variant = 1) -> void:
	state.metrics[key] = state.metrics.get(key,0)+quantity

func prepare(hour: float) -> void:
	var elapsed := maxf(0,hour-state.now)
	state.now = hour
	for v in VILLAGES:
		var a: Dictionary = state.villages[v]
		a.wood_quota = minf(12,a.wood_quota+elapsed*6.0/24.0)
		a.water_quota = minf(8,a.water_quota+elapsed*4.0/24.0)
	# Idle merchants and present drivers collect only at the actual public store.
	for id in economy.people: feed_present(id)
	for c in economy.caravans.values():
		# Physical access matters: a disabled departure can remain marked traveling
		# while still standing at the warehouse. No ration is sent down the road.
		if c.hunger < 10 or c.food >= 2: continue
		for v in VILLAGES:
			if c.position.distance_to(E.MARKETS[v]) > 1: continue
			var bag: Dictionary = state.villages[v].inventory
			var q: int = mini(2-c.food,bag[&"bread"])
			if q > 0:
				bag[&"bread"] -= q; c.food += q
				_count("allocated:"+str(v),q)
				economy._record(v,&"commons_ration",{"worker":c.id,"quantity":q,"owner":&"commons","recipient":c.id})

func feed_present(id: StringName) -> void:
	var p: Dictionary = economy.people[id]
	var model = economy.residents[id]
	var v: StringName = model.definition.region
	if p.hunger < 10 or p.inventory[&"bread"] >= 2 or model.position.distance_to(E.MARKETS[v]) > E.REACH: return
	var bag: Dictionary = state.villages[v].inventory
	var q: int = mini(2-p.inventory[&"bread"],bag[&"bread"])
	if q > 0:
		bag[&"bread"] -= q; p.inventory[&"bread"] += q
		_count("allocated:"+str(v),q)
		economy._record(v,&"commons_ration",{"worker":id,"quantity":q,"owner":&"commons","recipient":id})

static func route(from: Vector2, to: Vector2, village: StringName) -> PackedVector2Array:
	var y := 306.0 if village == &"oak" else -270.0
	var points := PackedVector2Array([from])
	for p in [Vector2(from.x,y),Vector2(to.x,y),to]:
		if points[-1].distance_to(p) > 0.1: points.append(p)
	return points

static func length(path: PackedVector2Array) -> float:
	var total := 0.0
	for i in range(1,path.size()): total += path[i-1].distance_to(path[i])
	return total

func _path(id: StringName, target: Vector2) -> void:
	var t: Dictionary = state.tasks[id]
	t.path = route(economy.residents[id].position,target,t.village)
	economy.residents[id].follow_delivery(t.path)

func _spec(v: StringName, kind: StringName, quantity: int) -> Dictionary:
	var suffix := "field" if kind in [&"farm",&"seed"] else ("fuel" if kind == &"wood" else ("well" if kind == &"water" else str(kind)))
	var site := StringName(str(v)+"_"+suffix)
	var inputs := {}
	var outputs := {}
	var hours := 0.0
	if kind == &"farm": inputs = {&"seed":1,&"water":quantity}; outputs = {&"grain":4*quantity,&"seed":1}; hours = 3.0*quantity
	elif kind == &"bake": inputs = {&"grain":2*quantity,&"wood":quantity}; outputs = {&"bread":4*quantity}; hours = 1.5*quantity
	elif kind == &"wood": outputs = {&"wood":quantity}; hours = 1.5*quantity/2.0
	elif kind == &"water": outputs = {&"water":quantity}; hours = 0.5
	elif kind == &"seed": outputs = {&"seed":quantity}; hours = 0.5
	return {"site":site,"kind":kind,"inputs":inputs,"outputs":outputs,"hours":hours,"quantity":quantity}

func _choose(id: StringName) -> Dictionary:
	var v: StringName = economy.residents[id].definition.region
	var a: Dictionary = state.villages[v]
	var b: Dictionary = a.inventory
	var skills: Array = SKILLS[id]
	if &"farm" in skills:
		if b[&"seed"] == 0 and a.seed_right > 0: return _spec(v,&"seed",1)
		if b[&"seed"] > 0 and b[&"water"] > 0 and b[&"grain"] < 12:
			return _spec(v,&"farm",2 if b[&"water"] >= 2 else 1)
	if &"bake" in skills and b[&"bread"] < 24 and b[&"grain"] >= 2 and b[&"wood"] >= 1:
		return _spec(v,&"bake",mini(2,mini(int(b[&"grain"]/2),b[&"wood"])))
	if &"water" in skills and b[&"water"] < 4 and a.water_quota >= 4: return _spec(v,&"water",4)
	if &"wood" in skills and b[&"wood"] < 8 and a.wood_quota >= 2:
		return _spec(v,&"wood",4 if a.wood_quota >= 4 else 2)
	return {}

func needs_worker(id: StringName) -> bool:
	return state.tasks.has(id) or not _choose(id).is_empty()

func dispatch(id: StringName) -> bool:
	if state.tasks.has(id): _advance(id); return true
	var p: Dictionary = economy.people[id]
	if not p.job.is_empty() or not p.haul.is_empty() or p.order_id != 0: return false
	var model = economy.residents[id]
	var v: StringName = model.definition.region
	var local := fposmod(economy.now,24.0)
	if local < model.definition.start_hour or local >= model.definition.end_hour: return false
	if id in E.MERCHANTS.values(): return false
	if economy.now < state.cooldown[id]: return false
	if p.hunger >= 12 and p.inventory[&"bread"] == 0 and state.villages[v].inventory[&"bread"] > 0:
		var travel := length(route(model.position,E.MARKETS[v],v))+length(route(E.MARKETS[v],model.definition.route[-1],v))
		if local+travel/900.0+0.1 < model.definition.end_hour:
			state.serial += 1
			state.tasks[id] = {"id":state.serial,"village":v,"kind":&"meal","site":&"","phase":&"meal", "bag":economy._bag(),"reserved":{},"outputs":{},"inputs":{},"hours":0.0,"due":-1.0,"began":economy.now,"quantity":0,"path":PackedVector2Array()}
			_path(id,E.MARKETS[v]); return true
	var spec := _choose(id)
	if spec.is_empty(): return false
	var store: Vector2 = E.MARKETS[v]
	var spot: Vector2 = SITES[spec.site].position
	var first: Vector2 = store if not spec.inputs.is_empty() else spot
	var distance := length(route(model.position,first,v))+length(route(first,spot,v))+length(route(spot,store,v))+length(route(store,model.definition.route[-1],v))
	if local+distance/900.0+spec.hours+0.1 >= model.definition.end_hour:
		if spec.quantity == 2 and spec.kind in [&"farm",&"bake"]: spec = _spec(v,spec.kind,1)
		if local+distance/900.0+spec.hours+0.1 >= model.definition.end_hour: return false
	var b: Dictionary = state.villages[v].inventory
	if not economy._has(b,spec.inputs): return false
	if spec.kind in [&"wood",&"water"]:
		state.villages[v][str(spec.kind)+"_quota"] -= spec.quantity
	elif spec.kind == &"seed": state.villages[v].seed_right -= spec.quantity
	economy._take(b,spec.inputs)
	state.serial += 1
	var t: Dictionary = spec.duplicate(true)
	t.merge({"id":state.serial,"village":v,"phase":&"fetch" if not spec.inputs.is_empty() else &"out", "bag":economy._bag(),"reserved":spec.inputs.duplicate(),"due":-1.0,"began":economy.now,"path":PackedVector2Array()})
	state.tasks[id] = t
	_path(id,first)
	economy._record(v,&"livelihood_departure",{"worker":id,"task":spec.kind,"site":spec.site,"owner":&"commons","quantity":spec.quantity})
	return true

func _advance(id: StringName) -> void:
	var t: Dictionary = state.tasks[id]
	var model = economy.residents[id]
	var p: Dictionary = economy.people[id]
	assert(p.job.is_empty() and p.haul.is_empty(),"worker booked twice")
	if t.phase == &"work":
		if economy.now < t.due: return
		economy._take(t.bag,t.inputs)
		economy._transform(t.inputs,t.outputs,t.bag)
		if t.kind in [&"wood",&"water",&"seed"]:
			state.created[t.kind] += t.quantity
			state.villages[t.village][str(t.kind)+"_harvested"] += t.quantity
		_count("work_hours:"+str(t.village),t.hours)
		for item in t.outputs: _count("produced:"+str(t.village)+":"+str(item),t.outputs[item])
		economy._record(t.village,&"livelihood_production",{"worker":id,"site":t.site,"task":t.kind,"inputs":t.inputs.duplicate(),"outputs":t.outputs.duplicate(),"source":t.kind if t.kind in [&"wood",&"water",&"seed"] else &"conversion"})
		t.phase = &"deliver"; t.due = -1.0; _path(id,E.MARKETS[t.village]); return
	if not model.at_delivery_end: return
	if t.phase == &"fetch":
		economy._put(t.bag,t.reserved); t.reserved = {}
		feed_present(id)
		t.phase = &"out"; _path(id,SITES[t.site].position)
	elif t.phase == &"out":
		if fposmod(economy.now,24.0)+t.hours > model.definition.end_hour:
			if t.kind in [&"wood",&"water"]:
				var key := str(t.kind)+"_quota"
				state.villages[t.village][key] = minf(12 if t.kind == &"wood" else 8,state.villages[t.village][key]+t.quantity)
			elif t.kind == &"seed": state.villages[t.village].seed_right += t.quantity
			t.phase = &"deliver"; economy._put(t.bag,t.reserved); t.reserved = {}; _path(id,E.MARKETS[t.village]); return
		t.phase = &"work"; t.due = economy.now+t.hours
	elif t.phase in [&"deliver",&"meal"]:
		if t.phase == &"deliver":
			economy._put(state.villages[t.village].inventory,t.bag); t.bag = economy._bag()
			_count("deliveries:"+str(t.village))
		feed_present(id)
		t.phase = &"return"; _path(id,model.definition.route[-1])
	elif t.phase == &"return":
		_count("task_hours:"+str(t.village),economy.now-t.began)
		model.release_delivery(); model._waypoint = model.definition.route.size()-1
		state.tasks.erase(id); state.cooldown[id] = economy.now+0.25

func activity(id: StringName) -> StringName:
	if not state.tasks.has(id): return &""
	var t: Dictionary = state.tasks[id]
	return t.kind if t.phase == &"work" and t.kind in [&"farm",&"bake"] else (&"chop" if t.phase == &"work" and t.kind == &"wood" else &"trade")

func live_totals() -> Dictionary:
	var total: Dictionary = economy._bag(); total[&"copper"] = 0
	for a in state.villages.values(): economy._put(total,a.inventory); total[&"copper"] += a.copper
	for t in state.tasks.values(): economy._put(total,t.bag); economy._put(total,t.reserved)
	return total

func caravan_offer(caravan, village: StringName, item: StringName) -> Dictionary:
	# Only goods physically available at this staffed public store are offered.
	# Reserved task inputs/cargo have already left this inventory and cannot sell.
	if village not in VILLAGES or item not in RESERVE or item not in economy.trade.RESOURCES: return {}
	if economy.caravans.get(caravan.id) != caravan or caravan.traveling or caravan.village != village \
		or caravan.position.distance_to(E.MARKETS[village]) > 0.1 or not economy.residents[E.MERCHANTS[village]].at_work: return {}
	var a: Dictionary = state.villages[village]
	for good in RESERVE:
		if a.inventory[good] < RESERVE[good]: return {}
	var surplus: int = maxi(0,a.inventory[item]-RESERVE[item])
	return {"quantity":surplus,"price":economy.trade.villages[village].sell[item]} if surplus > 0 else {}

func sell_to_caravan(caravan, village: StringName, item: StringName, quantity: int, price: int) -> bool:
	var offer := caravan_offer(caravan,village,item)
	if offer.is_empty() or quantity <= 0 or quantity > offer.quantity or price != offer.price \
		or caravan.load_size()+quantity > 8 or caravan.copper-quantity*price < 4: return false
	var a: Dictionary = state.villages[village]
	a.inventory[item] -= quantity; a.copper += quantity*price
	caravan.inventory[item] += quantity; caravan.costs[item] += quantity*price
	caravan.copper -= quantity*price; caravan.purchases += quantity
	_count("exported:"+str(village)+":"+str(item),quantity)
	return true

func buy_inputs(id: StringName, haul: Dictionary) -> void:
	var p: Dictionary = economy.people[id]
	var r: Dictionary = E.RECIPES[p.profession]
	var v: StringName = r.village
	if economy.residents[id].position.distance_to(E.MARKETS[v]) > E.REACH or not economy.residents[E.MERCHANTS[v]].at_work: return
	var a: Dictionary = state.villages[v]
	for good in RESERVE:
		if a.inventory[good] < RESERVE[good]: return
	for good in r.inputs:
		if good not in RESERVE or good not in economy.trade.RESOURCES: continue
		var need: int = maxi(0,r.inputs[good]-haul.inventory[good]-economy.sites[p.profession].inventory[good])
		var surplus: int = maxi(0,a.inventory[good]-RESERVE[good])
		var price: int = economy.trade.villages[v].sell[good]
		var q: int = mini(need,mini(surplus,int(haul.copper/maxi(1,price))))
		# A genuine existing firm's next recipe, financed by physically carried cash.
		if q > 0:
			a.inventory[good] -= q; haul.inventory[good] += q
			haul.copper -= q*price; a.copper += q*price
			economy._record(v,&"commons_surplus_sale",{"worker":id,"resource":good,"quantity":q,"copper":q*price,"owner":&"commons"})
			_count("sold:"+str(v)+":"+str(good),q)

func capture_save() -> Dictionary: return state.duplicate(true)

func apply_save(data: Dictionary) -> Dictionary:
	var checked := validate_save(data)
	if not checked.ok: return checked
	if data.is_empty(): _initialize(economy.now)
	else: state = data.duplicate(true)
	return {"ok":true,"error":""}

static func _shape(d: Variant, keys: Array) -> bool:
	if not d is Dictionary or d.size() != keys.size(): return false
	for k in keys:
		if not d.has(k): return false
	return true

static func _num(n: Variant, low: float, high: float) -> bool:
	return typeof(n) in [TYPE_FLOAT,TYPE_INT] and is_finite(float(n)) and n >= low and n <= high

func validate_save(data: Dictionary) -> Dictionary:
	var bad := {"ok":false,"error":"VILLAGE_LIVELIHOOD_STATE"}
	if data.is_empty(): return {"ok":true,"error":"","totals":{&"copper":0}}
	if not _shape(data,["version","start","now","next_think","villages","tasks","cooldown","created","metrics","serial"]) or data.version != 1: return bad
	if not _num(data.start,7.7,10000000) or not _num(data.now,data.start,10000000) or not _num(data.next_think,data.start,data.now+1): return bad
	if not _shape(data.villages,VILLAGES) or not _shape(data.cooldown,SKILLS.keys()) or not data.tasks is Dictionary or data.tasks.size() > 6: return bad
	if not data.metrics is Dictionary or not data.serial is int or data.serial < 0: return bad
	for n in data.metrics.values():
		if not _num(n,0,1000000000): return bad
	var total: Dictionary = economy._bag(); total[&"copper"] = 0
	var seeds := 0; var woods := 0; var waters := 0
	for v in VILLAGES:
		var a: Variant = data.villages[v]
		if not _shape(a,["inventory","copper","wood_quota","water_quota","seed_right","wood_harvested","water_harvested","seed_harvested"]): return bad
		if not _bag(a.inventory) or not a.copper is int or a.copper < 0 or a.copper > 624: return bad
		if not _num(a.wood_quota,0,12) or not _num(a.water_quota,0,8) or not a.seed_right is int or a.seed_right < 0 or a.seed_right > 2: return bad
		for k in ["wood_harvested","water_harvested","seed_harvested"]:
			if not a[k] is int or a[k] < 0: return bad
		if a.wood_harvested > 6+(data.now-data.start)*6.0/24.0+0.001 or a.water_harvested > 4+(data.now-data.start)*4.0/24.0+0.001 or a.seed_harvested > 2: return bad
		seeds += a.seed_harvested; woods += a.wood_harvested; waters += a.water_harvested
		economy._put(total,a.inventory); total[&"copper"] += a.copper
	if not _bag(data.created) or data.created[&"seed"] != seeds or data.created[&"wood"] != woods or data.created[&"water"] != waters: return bad
	for good in E.GOODS:
		if good not in [&"seed",&"wood",&"water"] and data.created[good] != 0: return bad
	for id in SKILLS:
		if not _num(data.cooldown[id],data.start,data.now+1): return bad
	for id in data.tasks:
		if id not in SKILLS or id in E.MERCHANTS.values(): return bad
		var t: Variant = data.tasks[id]
		if not _shape(t,["site","kind","inputs","outputs","hours","quantity","id","village","phase","bag","reserved","due","began","path"]): return bad
		if t.village != economy.residents[id].definition.region or not t.id is int or t.id < 0 or t.id > data.serial: return bad
		if t.phase not in [&"fetch",&"out",&"work",&"deliver",&"return",&"meal"] or not _bag(t.bag): return bad
		if not t.inputs is Dictionary or not t.outputs is Dictionary or not t.reserved is Dictionary: return bad
		if not _num(t.began,data.start,data.now) or not t.path is PackedVector2Array or t.path.size() < 1 or t.path.size() > 4: return bad
		for point in t.path:
			if not point.is_finite() or point.x < 0 or point.x > 3072 or point.y < -576 or point.y > 576: return bad
		if t.kind == &"meal":
			if t.site != &"" or t.hours != 0 or t.quantity != 0 or not t.inputs.is_empty() or not t.outputs.is_empty(): return bad
		elif t.kind not in SKILLS[id] or not t.quantity is int or t.quantity < 1 or t.quantity > (2 if t.kind in [&"farm",&"bake"] else (1 if t.kind == &"seed" else 4)): return bad
		else:
			var spec := _spec(t.village,t.kind,t.quantity)
			for k in ["site","inputs","outputs","hours"]:
				if t[k] != spec[k]: return bad
		if not _num(t.due,-1,data.now+6.01) or (t.phase == &"work") != (t.due >= 0): return bad
		var target: Vector2 = E.MARKETS[t.village]
		if t.phase in [&"out",&"work"]:
			if t.site not in SITES: return bad
			target = SITES[t.site].position
		elif t.phase == &"return": target = economy.residents[id].definition.route[-1]
		if t.path != route(t.path[0],target,t.village): return bad
		if t.phase == &"fetch" and t.reserved != t.inputs: return bad
		if t.phase != &"fetch" and not t.reserved.is_empty(): return bad
		if t.phase in [&"fetch",&"return",&"meal"] and t.bag.values().any(func(n): return n != 0): return bad
		if t.phase in [&"out",&"work"]:
			for good in E.GOODS:
				if t.bag[good] != t.inputs.get(good,0): return bad
		for good in t.reserved:
			if good not in E.GOODS or not t.reserved[good] is int or t.reserved[good] < 0: return bad
		economy._put(total,t.bag); economy._put(total,t.reserved)
	for v in VILLAGES:
		var pending := {&"wood":0,&"water":0,&"seed":0}
		for t in data.tasks.values():
			if t.village == v and t.kind in pending and t.phase in [&"out",&"work"]: pending[t.kind] += t.quantity
		var a: Dictionary = data.villages[v]
		if a.seed_right+a.seed_harvested+pending[&"seed"] != 2: return bad
		if a.wood_quota+a.wood_harvested+pending[&"wood"] > 6+(data.now-data.start)*6.0/24.0+0.001: return bad
		if a.water_quota+a.water_harvested+pending[&"water"] > 4+(data.now-data.start)*4.0/24.0+0.001: return bad
	return {"ok":true,"error":"","totals":total}

func _bag(b: Variant) -> bool:
	if not _shape(b,E.GOODS): return false
	for n in b.values():
		if not n is int or n < 0 or n > 1000000000: return false
	return true
