extends RefCounted

const Economy = preload("res://economy.gd")
const IDS := [&"basil", &"nadia"]
const REPAIR_HOURS := 6.0
const KIT_CYCLES := 4
var _economy: WeakRef
var _guild: WeakRef
var economy: RefCounted:
	get: return _economy.get_ref()
var guild: RefCounted:
	get: return _guild.get_ref()
var state := {"version": 1, "now": 7.7, "next_think": 7.7, "caravans": {}}

func configure(world_economy: RefCounted, world_guild: RefCounted) -> void:
	_economy = weakref(world_economy)
	_guild = weakref(world_guild)
	economy.recovery_policy = self
	_initialize(economy.now)

func _initialize(hour: float) -> void:
	state = {"version": 1, "now": hour, "next_think": hour, "caravans": {}}
	for id in IDS:
		state.caravans[id] = {"mode": &"normal", "failed_journey": 0, "repair_due": -1.0,
			"cycles": 0, "failures": 0, "repairs": 0, "returns": 0, "spent_tools": 0,
			"return_route": PackedVector2Array(), "procurement": {}, "consignment": {}, "fundings": 0, "consignments": 0}

func advance(hour: float) -> void:
	state.now = maxf(state.now,hour)
	if hour < state.next_think: return
	state.next_think = hour + 0.1
	for id in IDS:
		var caravan = economy.caravans[id]
		var condition: Dictionary = guild.caravan_condition[id]
		var recovery: Dictionary = state.caravans[id]
		if condition.hp <= 0:
			if recovery.failed_journey != caravan.journeys or recovery.mode == &"normal":
				_close_failed(caravan,recovery)
			if recovery.mode == &"stranded": _begin_repair(caravan,recovery)
			if recovery.mode == &"repairing" and hour >= recovery.repair_due: _return_home(caravan,recovery)
		elif recovery.mode == &"returning" and not caravan.traveling:
			recovery.mode = &"normal"
			recovery.return_route = PackedVector2Array()
			recovery.returns += 1
			caravan.route = PackedVector2Array()
			caravan.waypoint = 0
			economy._record(caravan.village,&"caravan_recovered",{"worker":id,"journey":caravan.journeys,"goods":caravan.inventory.duplicate()})

func _close_failed(caravan, recovery: Dictionary) -> void:
	for contract in guild.contracts.values():
		if contract.caravan == caravan.id and not contract.settled: guild._fail(contract,&"dead")
	economy.pending_departures.erase(caravan.id)
	recovery.failed_journey = caravan.journeys
	recovery.failures += 1
	recovery.mode = &"stranded"
	recovery.repair_due = -1.0
	recovery.return_route = return_path(caravan.village,caravan.position)
	economy._record(&"",&"caravan_disabled",{"worker":caravan.id,"journey":caravan.journeys,"goods":caravan.inventory.duplicate(),"position":caravan.position})

func _begin_repair(caravan, recovery: Dictionary) -> void:
	if recovery.cycles == 0:
		if caravan.inventory[&"tools"] == 0: _buy_roadside_tool(caravan)
		if caravan.inventory[&"tools"] == 0: return
		var cost: int = ceili(float(caravan.costs[&"tools"]) / caravan.inventory[&"tools"])
		caravan.inventory[&"tools"] -= 1
		caravan.costs[&"tools"] = maxi(0,caravan.costs[&"tools"] - cost)
		economy.consumed[&"tools"] += 1
		recovery.cycles = KIT_CYCLES
		recovery.spent_tools += 1
		economy._record(&"",&"caravan_repair_kit",{"worker":caravan.id,"resource":&"tools","quantity":1,"cycles":KIT_CYCLES,"cost":cost})
	recovery.cycles -= 1
	recovery.mode = &"repairing"
	recovery.repair_due = state.now + REPAIR_HOURS
	economy._record(&"",&"caravan_repair_started",{"worker":caravan.id,"due":recovery.repair_due,"journey":caravan.journeys})

func _buy_roadside_tool(caravan) -> void:
	for other in economy.caravans.values():
		if other.id == caravan.id or guild.caravan_condition[other.id].hp <= 0 or other.inventory[&"tools"] < 1 \
			or caravan.position.distance_to(other.position) > Economy.REACH: continue
		var cost: int = ceili(float(other.costs[&"tools"]) / other.inventory[&"tools"])
		var price := maxi(1,cost + 1)
		if caravan.copper < price: continue
		other.inventory[&"tools"] -= 1
		other.costs[&"tools"] = maxi(0,other.costs[&"tools"] - cost)
		other.copper += price
		other.profit += price - cost
		caravan.copper -= price
		caravan.inventory[&"tools"] += 1
		caravan.costs[&"tools"] += price
		economy._record(&"",&"roadside_tool_sale",{"worker":caravan.id,"seller":other.id,"resource":&"tools","quantity":1,"copper":price,"position":caravan.position})
		return

func _return_home(caravan, recovery: Dictionary) -> void:
	var condition: Dictionary = guild.caravan_condition[caravan.id]
	condition.hp = condition.max_hp
	condition.paused = false
	recovery.repairs += 1
	recovery.repair_due = -1.0
	var path: PackedVector2Array = recovery.return_route
	if path.size() < 2:
		recovery.mode = &"normal"
		recovery.return_route = PackedVector2Array()
		caravan.traveling = false
		caravan.arrival_pending = true
		caravan.destination = caravan.village
		caravan.route = PackedVector2Array()
		caravan.waypoint = 0
		return
	caravan.journeys += 1
	caravan.destination = caravan.village
	caravan.route = path.duplicate()
	caravan.waypoint = 1
	caravan.traveling = true
	caravan.arrival_pending = false
	condition.journey = caravan.journeys
	condition.departure_hour = state.now
	condition.origin = caravan.village
	recovery.mode = &"returning"
	economy._record(&"",&"caravan_return_started",{"worker":caravan.id,"journey":caravan.journeys,"destination":caravan.village,"position":caravan.position})

static func return_path(origin: StringName, position: Vector2) -> PackedVector2Array:
	var road := PackedVector2Array([Economy.MARKETS[&"oak"],Vector2(354,306),Vector2(2436,306),Vector2(2436,-270),Vector2(1890,-270),Economy.MARKETS[&"willow"]])
	if origin == &"willow": road.reverse()
	var best := INF
	var index := -1
	for part in range(road.size()-1):
		var distance := position.distance_to(Geometry2D.get_closest_point_to_segment(position,road[part],road[part+1]))
		if distance < best:
			best = distance
			index = part
	if best > 0.11: return PackedVector2Array()
	var result := PackedVector2Array([position])
	for part in range(index,-1,-1):
		if result[-1].distance_to(road[part]) > 0.01: result.append(road[part])
	return result

func capture_save() -> Dictionary:
	return state.duplicate(true)

func apply_save(data: Dictionary) -> Dictionary:
	var checked := validate_save(data)
	if not checked.ok: return checked
	if data.is_empty(): _initialize(economy.now)
	else: state = data.duplicate(true)
	return {"ok":true,"error":""}

func validate_save(data: Dictionary) -> Dictionary:
	var bad := {"ok":false,"error":"ECONOMIC_RECOVERY_STATE"}
	if data.is_empty(): return {"ok":true,"error":"","totals":{&"copper":0}}
	if data.size() != 4 or data.get("version") != 1 or not _number(data.get("now"),0,10000000) \
		or not _number(data.get("next_think"),0,10000001) or not data.get("caravans") is Dictionary or data.caravans.size() != 2: return bad
	for id in IDS:
		var entry: Variant = data.caravans.get(id)
		if not entry is Dictionary or entry.size() != 13 or entry.get("mode") not in [&"normal",&"stranded",&"repairing",&"returning"] \
			or not _number(entry.get("repair_due"),-1,data.now+REPAIR_HOURS+0.01) or not entry.get("return_route") is PackedVector2Array \
			or entry.return_route.size() > 7: return bad
		for key in ["failed_journey","cycles","failures","repairs","returns","spent_tools","fundings","consignments"]:
			if not entry.get(key) is int or entry[key] < 0 or entry[key] > 1000000: return bad
		if entry.cycles > 3 or entry.repairs > entry.failures or entry.returns > entry.repairs \
			or (entry.mode == &"repairing") != (entry.repair_due >= 0.0): return bad
		if entry.consignments > entry.fundings or entry.fundings-entry.consignments > 1: return bad
		var consignment: Variant = entry.get("consignment")
		if not consignment is Dictionary: return bad
		if not consignment.is_empty() and (consignment.size() != 4 or consignment.get("customer") != &"willow" \
			or consignment.get("stage") not in [&"outbound",&"processing",&"return"] \
			or not consignment.get("order_id") is int or consignment.order_id < 0 or consignment.order_id > 1000000000 \
			or consignment.get("advance") != 9): return bad
		if consignment.is_empty() != (entry.fundings == entry.consignments): return bad
		var request: Variant = entry.get("procurement")
		if not request is Dictionary: return bad
		if not request.is_empty() and (request.size() != 3 or request.get("home") not in [&"oak",&"willow"] \
			or request.get("resource") not in [&"wood",&"grain",&"iron_ore",&"tools"] or request.get("stage") not in [&"collect",&"deliver"]): return bad
		for point in entry.return_route:
			if not point.is_finite(): return bad
	return {"ok":true,"error":"","totals":{&"copper":0}}

static func _number(value: Variant, low: float, high: float) -> bool:
	return typeof(value) in [TYPE_FLOAT,TYPE_INT] and is_finite(float(value)) and value >= low and value <= high

# At the staffed market only: real worker/caravan trades and funded batches.
# The policy has no purse or inventory; all assets stay in audited core owners.
func waiting_order(id: StringName) -> bool:
	for order in economy.orders.values():
		if order.buyer == id and order.state != &"delivered": return true
	return false

func should_depart(caravan, other: StringName) -> bool:
	if not caravan.knows(other, economy.now): return false
	var quote: Dictionary = caravan.quotes[other]
	for item in economy.trade.RESOURCES:
		if caravan.inventory[item] > 0 and quote.demand[item] > 0: return true
	return false

func market_visit(id: StringName, haul: Dictionary) -> void:
	var person: Dictionary = economy.people[id]
	var recipe: Dictionary = Economy.RECIPES[person.profession]
	var village: StringName = recipe.village
	var local: Dictionary = economy.trade.villages[village]
	for caravan in economy.caravans.values():
		if not state.caravans[caravan.id].consignment.is_empty() or caravan.traveling or caravan.position.distance_to(Economy.MARKETS[village]) > Economy.REACH \
			or guild.caravan_condition[caravan.id].hp <= 0: continue
		# Input requests are backed by the workshop's physically carried cash.
		var needs := {}
		if economy.sites[person.profession].tool_uses <= 1 and haul.inventory[&"tools"] == 0 \
			and economy.sites[person.profession].inventory[&"tools"] == 0: needs[&"tools"] = 1
		if not recipe.source and person.profession != &"farm" and person.order_id == 0:
			for item in recipe.inputs:
				needs[item] = maxi(0, recipe.inputs[item] - haul.inventory[item])
		for item in needs:
			var quantity: int = mini(needs[item], caravan.inventory[item])
			if quantity <= 0: continue
			var unit: int = ceili(float(caravan.costs[item])/caravan.inventory[item])
			var ask: int = maxi(1,unit+1)
			quantity = mini(quantity,int(haul.copper/ask))
			if quantity <= 0: continue
			var cost: int = mini(caravan.costs[item], unit*quantity)
			caravan.inventory[item] -= quantity
			caravan.costs[item] -= cost
			caravan.copper += quantity*ask
			caravan.profit += quantity*ask-cost
			caravan.sales += quantity
			haul.copper -= quantity*ask
			haul.inventory[item] += quantity
			economy._record(village,&"producer_purchase",{"worker":id,"seller":caravan.id,"resource":item,"quantity":quantity,"copper":quantity*ask})

func place_order(id: StringName, haul: Dictionary) -> bool:
	var person: Dictionary = economy.people[id]
	if person.order_id != 0: return false
	# Never sell a new commercial promise over a livelihood time reservation.
	# Already-funded legacy/current orders still settle through the same path.
	if economy.village_policy != null and economy.village_policy.needs_worker(id): return false
	var profession: StringName = person.profession
	var recipe: Dictionary = Economy.RECIPES[profession]
	var village: StringName = recipe.village
	var local: Dictionary = economy.trade.villages[village]
	if economy.residents[id].position.distance_to(Economy.MARKETS[village]) > Economy.REACH \
		or not economy.residents[Economy.MERCHANTS[village]].at_work: return false
	var output: StringName = recipe.outputs.keys()[0]
	if economy.village_policy != null and economy._local_demand(village).get(output,0) <= 0: return false
	if local.stock[output] >= recipe.outputs[output]*2: return false
	var employer: Dictionary = economy.sites[profession]
	var inputs: Dictionary = {} if recipe.source or profession == &"farm" else recipe.inputs.duplicate()
	var manual := false
	var supplied := false
	if employer.tool_uses <= 0 and employer.inventory[&"tools"] == 0 and haul.inventory[&"tools"] == 0:
		if profession == &"smith":
			manual = true
			economy._put(inputs,Economy.MAINTENANCE_INPUTS)
		else:
			inputs[&"tools"] = 1
			supplied = true
	if recipe.source and not economy._has(economy.trade.sources,recipe.inputs): return false
	if profession == &"farm" and not economy._has(employer.inventory,recipe.inputs): return false
	var wage: int = maxi(recipe.wage,local.buy[&"bread"])
	var buyers: Array = [village]
	if profession in [&"bake", &"smith"]:
		for caravan in economy.caravans.values():
			if not caravan.traveling and caravan.village == village and caravan.position.distance_to(Economy.MARKETS[village]) < 0.1 \
				and guild.caravan_condition[caravan.id].hp > 0 and not waiting_order(caravan.id) and not economy.pending_departures.has(caravan.id) \
				and _delivery_room(caravan,inputs,recipe.outputs[output]) and (state.caravans[caravan.id].consignment.is_empty() or (profession == &"bake" and state.caravans[caravan.id].consignment.stage == &"outbound")): buyers.append(caravan.id)
	# A physically carried customer batch takes precedence over speculative stock.
	for candidate in buyers.duplicate():
		if candidate != village and not state.caravans[candidate].consignment.is_empty(): buyers = [candidate]; break
	for buyer in buyers:
		var commissioned: bool = buyer != village and not state.caravans[buyer].consignment.is_empty()
		var batch_wage: int = recipe.wage if commissioned else wage
		var batch_fee: int = batch_wage + Economy.PROCESSING_FEE + (Economy.MAINTENANCE_WAGE if manual else 0)
		if buyer != village:
			for item in inputs:
				if local.stock.get(item,0)+haul.inventory.get(item,0)+economy.caravans[buyer].inventory.get(item,0) < inputs[item]:
					state.caravans[buyer].procurement = {"home":village,"resource":item,"stage":&"collect"}
					break
		var cargo: Dictionary = {} if buyer == village else economy.caravans[buyer].inventory
		var taken := {}
		var payment := 0
		var material_value := 0
		var possible := true
		for item in inputs:
			var from_cargo: int = mini(inputs[item],cargo.get(item,0)) if commissioned else 0
			var from_worker: int = mini(inputs[item]-from_cargo,haul.inventory.get(item,0))
			if not commissioned: from_cargo = mini(inputs[item]-from_worker,cargo.get(item,0))
			var from_market: int = inputs[item]-from_worker-from_cargo
			if local.stock.get(item,0) < from_market: possible = false; break
			var price: int = local.sell[item]
			var market_cost: int = from_market*price if buyer != village else 0
			material_value += (from_worker+from_market)*price
			if from_cargo > 0: material_value += ceili(float(economy.caravans[buyer].costs[item])*from_cargo/cargo[item])
			payment += from_worker*price + market_cost
			taken[item] = [from_worker,from_cargo,from_market]
		var cash: int = local.merchant_copper if buyer == village else economy.caravans[buyer].copper
		if not possible or cash < batch_fee+payment: continue
		if buyer == village: local.merchant_copper -= batch_fee+payment
		else: economy.caravans[buyer].copper -= batch_fee+payment
		for item in taken:
			var amounts: Array = taken[item]
			haul.inventory[item] -= amounts[0]
			haul.copper += amounts[0]*local.sell[item]
			if amounts[1] > 0:
				var car = economy.caravans[buyer]
				var cost: int = ceili(float(car.costs[item])*amounts[1]/car.inventory[item])
				car.costs[item] -= cost
				car.inventory[item] -= amounts[1]
			local.stock[item] -= amounts[2]
			if buyer != village: local.merchant_copper += amounts[2]*local.sell[item]
		var identifier: int = economy._next_order_id
		economy._next_order_id += 1
		economy.orders[identifier] = {"id":identifier,"worker":id,"profession":profession,"buyer":buyer,
			"placed":economy.now,"state":&"carrying_inputs","custody":&"worker","inventory":inputs.duplicate(),
			"cash":batch_fee,"wage":batch_wage,"processing_fee":Economy.PROCESSING_FEE,"material_value":material_value,
			"batch_cost":material_value+batch_fee,"inputs":inputs.duplicate(),"outputs":recipe.outputs.duplicate(),
			"manual":manual,"supplied_tool":supplied,"delivered":-1.0}
		if buyer != village:
			state.caravans[buyer].procurement = {}
			if commissioned:
				state.caravans[buyer].consignment.stage = &"processing"
				state.caravans[buyer].consignment.order_id = identifier
		person.order_id = identifier
		haul.order_id = identifier
		economy._trim_orders()
		economy._record(village,&"order_placed",{"worker":id,"order_id":identifier,"buyer":buyer,"profession":profession,"inputs":inputs.duplicate(),"outputs":recipe.outputs.duplicate(),"escrow":batch_fee,"material_value":material_value,"batch_cost":material_value+batch_fee})
		return true
	return false

func plan_procurement(caravan) -> bool:
	var request: Dictionary = state.caravans[caravan.id].procurement
	if request.is_empty(): return false
	var home: StringName = request.home
	var other: StringName = &"willow" if home == &"oak" else &"oak"
	var item: StringName = request.resource
	if caravan.village == home:
		if request.stage == &"deliver": return true # Wait for the requesting worker's actual visit.
		if not caravan.knows(other,economy.now):
			economy._depart_caravan(caravan,other)
			return true
		if caravan.quotes[other].stock[item] <= 0: return false
		economy._depart_caravan(caravan,other)
		return true
	var local: Dictionary = economy.trade.villages[other]
	var price: int = local.buy[item]
	var wanted := 1 if item == &"tools" else 4
	var quantity: int = mini(wanted-caravan.inventory[item],mini(8-caravan.load_size(),mini(local.stock[item],int(maxi(0,caravan.copper-4)/price))))
	if quantity > 0:
		local.stock[item] -= quantity
		local.merchant_copper += quantity*price
		caravan.inventory[item] += quantity
		caravan.costs[item] += quantity*price
		caravan.copper -= quantity*price
		caravan.purchases += quantity
		economy._record(other,&"caravan_buy",{"worker":caravan.id,"resource":item,"quantity":quantity,"copper":quantity*price,"purpose":&"production_inputs"})
	if caravan.inventory[item] <= 0: return false
	request.stage = &"deliver"
	var margin: int = maxi(0,caravan.quotes.get(home,{}).get("sell",{}).get(item,price)-price)
	caravan.last_plan = {"mode":&"procurement","from":other,"to":home,"resource":item,"quantity":caravan.inventory[item],"expected_profit":margin*caravan.inventory[item]}
	economy._depart_caravan(caravan,home)
	return true

func _delivery_room(caravan, inputs: Dictionary, amount: int) -> bool:
	var remaining: int = caravan.load_size()
	for item in inputs: remaining -= mini(inputs[item],caravan.inventory.get(item,0))
	return remaining+amount <= 8

# Customer owns these inputs/products while the named caravan has custody.
# One outstanding commission per caravan; advance9 = cash wage2 + work fee1
# + carrier fee6. One of the four loaves is explicit earned in-kind baker pay.
func advance_consignment(caravan) -> bool:
	var recovery: Dictionary = state.caravans[caravan.id]
	var contract: Dictionary = recovery.consignment
	if contract.is_empty():
		# Local basic food supersedes the old Willow->Oak survival commission.
		# A carried legacy commission is completed, never canceled or refunded twice.
		if economy.village_policy != null: return false
		if caravan.village != &"willow" or caravan.load_size() != 0 or waiting_order(caravan.id) \
			or economy.pending_departures.has(caravan.id): return false
		var customer: Dictionary = economy.trade.villages[&"willow"]
		if customer.stock[&"bread"] >= 6 or customer.stock[&"tools"] < 1 or guild.caravan_condition[caravan.id].hp <= 0 or customer.merchant_copper < 9 \
			or customer.stock[&"grain"] < 2 or customer.stock[&"wood"] < 1: return false
		# The supplier's last physical request establishes tool need. With no
		# current report carry one existing tool if available, never create one.
		for item in {&"grain":2,&"wood":1}:
			var amount: int = 2 if item == &"grain" else 1
			customer.stock[item] -= amount
			caravan.inventory[item] += amount
		if customer.stock[&"tools"] > 0:
			customer.stock[&"tools"] -= 1
			caravan.inventory[&"tools"] += 1
		customer.merchant_copper -= 9
		caravan.copper += 9
		recovery.fundings += 1
		recovery.consignment = {"customer":&"willow","stage":&"outbound","order_id":0,"advance":9}
		recovery.procurement = {}
		economy._record(&"willow",&"consignment_funded",{"worker":caravan.id,"id":recovery.fundings,"copper":9,"goods":caravan.inventory.duplicate(),"owed_bread":3,"baker_food":1})
		economy._depart_caravan(caravan,&"oak")
		return true
	if contract.stage == &"processing":
		var order: Dictionary = economy.orders.get(contract.order_id,{})
		if order.is_empty() or order.state != &"delivered": return true
		contract.stage = &"return"
	if contract.stage == &"outbound":
		if caravan.village == &"willow": economy._depart_caravan(caravan,&"oak")
		return true # At Oak, wait for the actual baker/input handover.
	if caravan.village == &"oak":
		caravan.last_plan = {"mode":&"commission","from":&"oak","to":&"willow","expected_profit":6}
		economy._depart_caravan(caravan,&"willow")
		return true
	if caravan.inventory[&"bread"] < 3: return true
	var goods := {}
	for item in economy.trade.RESOURCES:
		if caravan.inventory[item] > 0:
			goods[item] = caravan.inventory[item]
			economy.trade.villages[&"willow"].stock[item] += caravan.inventory[item]
			caravan.inventory[item] = 0
			caravan.costs[item] = 0
	recovery.consignments += 1
	recovery.consignment = {}
	economy._record(&"willow",&"consignment_delivered",{"worker":caravan.id,"id":recovery.fundings,"goods":goods,"copper":0})
	return true

func in_kind_wage(id: StringName, order: Dictionary) -> void:
	if not state.caravans.has(order.buyer): return
	var contract: Dictionary = state.caravans[order.buyer].consignment
	if contract.is_empty() or contract.order_id != order.id or order.profession != &"bake": return
	assert(order.inventory.get(&"bread",0) == 4)
	order.inventory[&"bread"] -= 1
	economy.people[id].inventory[&"bread"] += 1
	economy._record(&"oak",&"in_kind_wage",{"worker":id,"order_id":order.id,"buyer":order.buyer,"resource":&"bread","quantity":1})
	economy._eat(id)
