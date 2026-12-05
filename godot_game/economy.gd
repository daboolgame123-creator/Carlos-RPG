extends RefCounted
signal rejected(code: StringName)
var last_error: StringName = &""

func _deny(code: StringName) -> bool:
	last_error = code
	rejected.emit(code)
	return false

func work_reason(profession: StringName, absolute_hour: float, own := false) -> StringName:
	if not _configured or not RECIPES.has(profession) or absolute_hour < now: return &"invalid"
	if not player_job.is_empty(): return &"work_pending"
	if not _player_at(profession): return &"too_far"
	var recipe: Dictionary = RECIPES[profession]
	var employer: Dictionary = sites[profession]
	var input: Dictionary = trade.sources if recipe.source else (trade.player if own else employer.inventory)
	if not _has(input, recipe.inputs): return &"materials"
	if not own and employer.copper < recipe.wage: return &"employer_funds"
	if _caravans_enabled:
		var uses: int = player_tool_uses[profession] if own else employer.tool_uses
		var inventory: Dictionary = trade.player if own else employer.inventory
		if uses <= 0 and inventory[&"tools"] < 1: return &"tools"
	return &""

func bread_reason() -> StringName:
	if trade.player.get(&"bread", 0) < 1: return &"no_food"
	return &"not_hungry" if player_hunger <= 0.0 else &""

## Disposable Godot-session economy. All capital/resources below are declared
## genesis endowments, never a periodic refill. The renderer does not own state.
signal changed
signal fact(record: Dictionary)

const Caravan = preload("res://caravan.gd")

const GOODS: Array[StringName] = [&"iron_ore", &"grain", &"wood", &"gel", &"hide", &"bread", &"tools", &"seed", &"water"]
const RECIPES := {
	&"mine": {"title": "التعدين", "duration": 1.0, "wage": 2, "inputs": {&"iron_ore": 2}, "outputs": {&"iron_ore": 2}, "source": true, "worker": &"hazem", "village": &"oak"},
	&"chop": {"title": "قطع الأخشاب", "duration": 1.0, "wage": 2, "inputs": {&"wood": 2}, "outputs": {&"wood": 2}, "source": true, "worker": &"suhail", "village": &"willow"},
	&"farm": {"title": "الزراعة", "duration": 2.0, "wage": 2, "inputs": {&"seed": 1, &"water": 1}, "outputs": {&"grain": 4, &"seed": 1}, "source": false, "worker": &"maryam", "village": &"willow"},
	&"bake": {"title": "الخبز", "duration": 1.0, "wage": 2, "inputs": {&"grain": 2, &"wood": 1}, "outputs": {&"bread": 4}, "source": false, "worker": &"adel", "village": &"oak"},
	&"smith": {"title": "الحدادة", "duration": 2.0, "wage": 3, "inputs": {&"iron_ore": 2, &"wood": 1}, "outputs": {&"tools": 1}, "source": false, "worker": &"rashid", "village": &"oak"},
}
const TARGETS := {&"iron_ore": 16, &"wood": 18, &"grain": 20, &"bread": 28, &"tools": 8}
const MARKETS := {&"oak": Vector2(354, 274), &"willow": Vector2(1890, -302)}
const MERCHANTS := {&"oak": &"salma", &"willow": &"layla"}
const THINK_HOURS := 0.025
const REACH := 34.0
const LEDGER_LIMIT := 256
const ORDER_HISTORY_LIMIT := 64
const PROCESSING_FEE := 1
const MAINTENANCE_INPUTS := {&"iron_ore": 1, &"wood": 1}
const MAINTENANCE_HOURS := 1.0
const MAINTENANCE_WAGE := 1
const PRICE_BASE := {
	&"oak": {&"iron_ore": 6, &"grain": 7, &"wood": 7, &"gel": 4, &"hide": 6, &"bread": 4, &"tools": 9},
	&"willow": {&"iron_ore": 10, &"grain": 3, &"wood": 4, &"gel": 4, &"hide": 6, &"bread": 5, &"tools": 13},
}
const MARKET_TARGET := {
	&"oak": {&"iron_ore": 8, &"grain": 12, &"wood": 10, &"gel": 2, &"hide": 2, &"bread": 20, &"tools": 3},
	&"willow": {&"iron_ore": 2, &"grain": 4, &"wood": 6, &"gel": 2, &"hide": 2, &"bread": 16, &"tools": 4},
}

var trade
var residents: Dictionary = {}
var people: Dictionary = {}
var sites: Dictionary = {}
var ledger: Array[Dictionary] = []
var produced: Dictionary = {}
var consumed: Dictionary = {}
var completed: Dictionary = {}
var paid_wages := 0
var meals := 0
var player_job: Dictionary = {}
var player_hunger := 0.0
var _last_player_need := 7.7
var now := 7.7
var _next_think := 7.7
var _player_position := Vector2.ZERO
var _initial: Dictionary = {}
var _sequence := 0
var _configured := false
var caravans: Dictionary = {}
var _caravans_enabled := false
var _next_prices := 7.7
var player_tool_uses: Dictionary = {}
var orders: Dictionary = {}
var manual_maintenance: Dictionary = {}
var orders_completed := 0
var maintenance_completed := 0
var _next_order_id := 1
var _recovery_enabled := false
# Optional session modules may hold a genuine departure or stop travel during
# an actual encounter. With no module installed both paths retain their rules.
var departure_gate: Callable
var travel_gate: Callable
var pending_departures: Dictionary = {}
var recovery_policy: RefCounted
var village_policy: RefCounted

func configure(market, resident_models: Dictionary, start_hour := 7.7, enable_caravans := false, enable_recovery := false) -> void:
	assert(not _configured, "Economic genesis may only be applied once")
	_configured = true
	trade = market
	residents = resident_models
	now = start_hour
	_last_player_need = start_hour
	_next_think = start_hour
	_caravans_enabled = enable_caravans
	_recovery_enabled = enable_recovery and enable_caravans
	_next_prices = start_hour
	for item in GOODS:
		produced[item] = 0
		consumed[item] = 0
	# Finite deposits and opening trade capital are explicit world configuration.
	trade.sources[&"iron_ore"] = 120
	trade.sources[&"wood"] = 120
	trade.sources[&"grain"] = 12
	trade.player[&"seed"] = 1
	trade.player[&"water"] = 4
	for village in trade.villages:
		trade.villages[village].merchant_copper = 100
		trade.villages[village].stock[&"bread"] = 8
	for id in residents:
		var model = residents[id]
		var bag := _bag()
		bag[&"bread"] = 2
		people[id] = {"copper": 6, "inventory": bag, "hunger": 0.0, "last_need": start_hour,
			"profession": &"trade", "job": {}, "haul": {}, "next_attempt": start_hour, "next_food_trip": start_hour,
			"order_id": 0}
	for profession in RECIPES:
		var recipe: Dictionary = RECIPES[profession]
		people[recipe.worker].profession = profession
		var stock := _bag()
		if profession == &"farm":
			stock[&"seed"] = 4
			stock[&"water"] = 80
		elif profession == &"bake":
			stock[&"grain"] = 6
			stock[&"wood"] = 3
		elif profession == &"smith":
			stock[&"iron_ore"] = 6
			stock[&"wood"] = 3
		sites[profession] = {"copper": 40, "inventory": stock, "tool_uses": 4}
		completed[profession] = 0
		player_tool_uses[profession] = 4
	if _caravans_enabled:
		for data in [[&"basil", "باسل", &"oak"], [&"nadia", "نادية", &"willow"]]:
			var caravan := Caravan.new()
			caravan.configure(data[0], data[1], data[2], MARKETS[data[2]], GOODS, start_hour)
			caravans[caravan.id] = caravan
		_refresh_prices()
	_initial = live_totals()
	_record(&"", &"genesis", {"capital": _initial[&"copper"], "resources": _initial.duplicate()})

func advance(absolute_hour: float) -> void:
	if not _configured or absolute_hour < now:
		return
	now = absolute_hour
	if village_policy != null: village_policy.prepare(now)
	player_hunger = minf(100.0, player_hunger + now - _last_player_need)
	_last_player_need = now
	_check_player_job()
	if now < _next_think:
		return
	_next_think = now + THINK_HOURS
	if _caravans_enabled:
		if now >= _next_prices:
			_refresh_prices()
		for caravan in caravans.values():
			_advance_caravan(caravan)
	for id in people:
		var person: Dictionary = people[id]
		person.hunger = minf(100.0, person.hunger + (now - person.last_need))
		person.last_need = now
		_eat(id)
		# One dispatcher owns both livelihood reservations and paid jobs/hauls.
		if village_policy != null and village_policy.state.tasks.has(id):
			village_policy.dispatch(id)
			continue
		if not person.haul.is_empty():
			_advance_haul(id)
			continue
		if not person.job.is_empty():
			_advance_job(id)
			continue
		if village_policy != null and village_policy.dispatch(id): continue
		var profession: StringName = person.profession
		if RECIPES.has(profession):
			_try_work(id, profession)
		elif residents[id].at_work:
			_shop_person(id, residents[id].definition.region)
	changed.emit()

func activity_for(id: StringName) -> StringName:
	if village_policy != null:
		var shared: StringName = village_policy.activity(id)
		if shared != &"": return shared
	if not people.has(id):
		return &"idle"
	var person: Dictionary = people[id]
	if not person.job.is_empty():
		return person.profession
	if not person.haul.is_empty():
		return &"trade"
	return &"hungry" if person.hunger >= 24.0 else &"idle"

func player_site(profession: StringName) -> Vector2:
	if not RECIPES.has(profession):
		return Vector2(INF, INF)
	return residents[RECIPES[profession].worker].definition.route[-1]

func set_player_presence(position: Vector2) -> void:
	_player_position = position
	if not player_job.is_empty() and not _player_at(player_job.profession):
		cancel_player_work()
		_deny(&"left_work")

func begin_player_work(profession: StringName, absolute_hour: float, own_inputs := false) -> bool:
	last_error = work_reason(profession, absolute_hour, own_inputs)
	if last_error != &"": return _deny(last_error)
	if not _configured or not RECIPES.has(profession) or not player_job.is_empty() or absolute_hour < now or not _player_at(profession):
		return false
	var recipe: Dictionary = RECIPES[profession]
	var employer: Dictionary = sites[profession]
	var input: Dictionary = trade.player if own_inputs else employer.inventory
	if recipe.source:
		input = trade.sources
	if not _has(input, recipe.inputs) or (not own_inputs and employer.copper < recipe.wage):
		return false
	if _caravans_enabled and not _reserve_tool(profession, own_inputs, &"player"):
		return false
	var escrow: Dictionary = recipe.inputs.duplicate()
	_take(input, escrow)
	var wage: int = 0 if own_inputs else recipe.wage
	employer.copper -= wage
	player_job = {"profession": profession, "due": absolute_hour + recipe.duration,
		"inputs": escrow, "wage": wage, "own": own_inputs, "tool_reserved": _caravans_enabled}
	_record(recipe.village, &"work_started", {"worker": &"player", "profession": profession, "due": player_job.due})
	trade.changed.emit()
	return true

func cancel_player_work() -> bool:
	if player_job.is_empty():
		return _deny(&"no_work")
	last_error = &""
	var profession: StringName = player_job.profession
	var recipe: Dictionary = RECIPES[profession]
	var target: Dictionary = trade.player if player_job.own else sites[profession].inventory
	if recipe.source:
		target = trade.sources
	_put(target, player_job.inputs)
	sites[profession].copper += player_job.wage
	if player_job.tool_reserved:
		_refund_tool(profession, player_job.own)
	player_job.clear()
	_record(recipe.village, &"work_cancelled", {"worker": &"player", "profession": profession})
	trade.changed.emit()
	return true

func _check_player_job() -> void:
	if player_job.is_empty():
		return
	if not _player_at(player_job.profession):
		cancel_player_work()
		_deny(&"left_work")
		return
	if now < player_job.due:
		return
	var profession: StringName = player_job.profession
	var recipe: Dictionary = RECIPES[profession]
	var output: Dictionary = trade.player if player_job.own else sites[profession].inventory
	_transform(player_job.inputs, recipe.outputs, output)
	trade.player[&"copper"] += player_job.wage
	paid_wages += player_job.wage
	completed[profession] += 1
	_record(recipe.village, &"production", {"worker": &"player", "profession": profession,
		"inputs": player_job.inputs.duplicate(), "outputs": recipe.outputs.duplicate(), "wage": player_job.wage})
	player_job.clear()
	trade.changed.emit()

func _try_work(id: StringName, profession: StringName) -> void:
	var person: Dictionary = people[id]
	var model = residents[id]
	var recipe: Dictionary = RECIPES[profession]
	var employer: Dictionary = sites[profession]
	if now < person.next_attempt or not model.at_work or not _working(model):
		return
	person.next_attempt = now + 0.25
	if _recovery_enabled and person.order_id > 0:
		_start_order_work(id)
		return
	if _recovery_enabled and profession == &"smith" and employer.tool_uses <= 0 \
		and employer.inventory[&"tools"] <= 0 and _begin_maintenance(id):
		return
	if person.hunger >= 12.0 and person.inventory[&"bread"] == 0 \
		and (not _caravans_enabled or now >= person.next_food_trip):
		_start_haul(id, profession)
		return
	if _caravans_enabled and employer.tool_uses <= 0 and employer.inventory[&"tools"] <= 0:
		if employer.copper > 0 or recovery_policy != null:
			_start_haul(id, profession)
		return
	var input: Dictionary = trade.sources if recipe.source else employer.inventory
	if not _has(input, recipe.inputs):
		if not recipe.source and (employer.copper > 0 or recovery_policy != null):
			_start_haul(id, profession)
		return
	if employer.copper < recipe.wage:
		if _has_saleable(employer.inventory) or recovery_policy != null:
			_start_haul(id, profession)
		return
	for item in recipe.outputs:
		if item in TARGETS and employer.inventory[item] + trade.villages[recipe.village].stock[item] >= TARGETS[item]:
			if _has_saleable(employer.inventory):
				_start_haul(id, profession)
			return
	# Reserve the exact inputs and an affordable wage once. Neither can be
	# reused by the player or another worker while the work is in progress.
	if _caravans_enabled and not _reserve_tool(profession, false, id):
		return
	_take(input, recipe.inputs)
	employer.copper -= recipe.wage
	person.job = {"profession": profession, "due": now + recipe.duration,
		"inputs": recipe.inputs.duplicate(), "wage": recipe.wage, "tool_reserved": _caravans_enabled}
	_record(recipe.village, &"work_started", {"worker": id, "profession": profession, "due": person.job.due})

func _advance_job(id: StringName) -> void:
	var person: Dictionary = people[id]
	var job: Dictionary = person.job
	var recipe: Dictionary = RECIPES[job.profession]
	var employer: Dictionary = sites[job.profession]
	var order_id: int = job.get("order_id", 0)
	var order: Dictionary = orders.get(order_id, {})
	if not residents[id].at_work or not _working(residents[id]):
		var target: Dictionary = order.inventory if order_id > 0 else (trade.sources if recipe.source else employer.inventory)
		_put(target, job.inputs)
		if order_id > 0:
			order.cash += job.wage
			order.state = &"ready"
		else:
			employer.copper += job.wage
		if job.tool_reserved:
			_refund_tool(job.profession, false)
		manual_maintenance.erase(id)
		person.job = {}
		_record(recipe.village, &"work_cancelled", {"worker": id, "profession": job.profession})
		return
	if now < job.due:
		return
	if job.get("manual", false):
		_transform(job.inputs, {}, employer.inventory)
		employer.tool_uses += 4
		person.copper += job.wage
		paid_wages += job.wage
		person.job = {}
		manual_maintenance.erase(id)
		maintenance_completed += 1
		if order_id > 0:
			order.state = &"ready"
			order.manual = false
		_record(recipe.village, &"maintenance_completed", {"worker": id, "profession": &"smith",
			"inputs": job.inputs.duplicate(), "wage": job.wage, "tool_cycles": 4, "order_id": order_id})
		return
	var destination: Dictionary = order.inventory if order_id > 0 else employer.inventory
	_transform(job.inputs, recipe.outputs, destination)
	if order_id > 0 and job.profession == &"farm":
		destination[&"seed"] -= 1
		employer.inventory[&"seed"] += 1
	if recovery_policy != null and order_id > 0: recovery_policy.in_kind_wage(id,order)
	person.copper += job.wage
	paid_wages += job.wage
	completed[job.profession] += 1
	person.job = {}
	if order_id > 0:
		order.state = &"produced"
		order.custody = &"site"
	_record(recipe.village, &"production", {"worker": id, "profession": job.profession,
		"inputs": job.inputs.duplicate(), "outputs": recipe.outputs.duplicate(), "wage": job.wage})
	# Old saves/orders keep their exact settlement path. Ordinary paid batches
	# now share a delivery instead of making one road roundtrip per small batch.
	if village_policy == null or order_id > 0 or employer.inventory[recipe.outputs.keys()[0]] >= 8 \
		or not _has(employer.inventory,recipe.inputs) and not recipe.source:
		_start_haul(id, job.profession)

func _start_haul(id: StringName, profession: StringName) -> void:
	var person: Dictionary = people[id]
	if not person.haul.is_empty():
		return
	var recipe: Dictionary = RECIPES[profession]
	var employer: Dictionary = sites[profession]
	if village_policy != null and person.order_id == 0:
		var local: Dictionary = trade.villages[recipe.village]
		var needed := false
		for item in recipe.outputs:
			if item in trade.RESOURCES and employer.inventory[item] > 0 and local.merchant_copper >= local.sell[item]: needed = true
		if not recipe.source:
			for item in recipe.inputs:
				if item in trade.RESOURCES and employer.inventory[item] < recipe.inputs[item] and local.stock[item] > 0 and employer.copper >= local.buy[item]: needed = true
		if employer.tool_uses == 0 and employer.inventory[&"tools"] == 0 and local.stock[&"tools"] > 0 and employer.copper >= local.buy[&"tools"]: needed = true
		if person.hunger >= 12 and person.inventory[&"bread"] == 0 and local.stock[&"bread"] > 0 and person.copper >= local.buy[&"bread"]: needed = true
		if not needed: return
	var cargo := _bag()
	for item in recipe.outputs:
		if item not in trade.RESOURCES:
			continue
		var amount: int = mini(8, employer.inventory[item])
		employer.inventory[item] -= amount
		cargo[item] += amount
	if recovery_policy != null and profession in [&"bake", &"smith"] and person.order_id == 0:
		for item in recipe.inputs:
			var quantity: int = mini(recipe.inputs[item], employer.inventory[item])
			employer.inventory[item] -= quantity
			cargo[item] += quantity
	var copper: int = mini(24, employer.copper)
	employer.copper -= copper
	person.haul = {"profession": profession, "stage": &"out", "inventory": cargo, "copper": copper}
	if _recovery_enabled and person.order_id > 0:
		var order: Dictionary = orders[person.order_id]
		if order.state == &"produced":
			order.state = &"delivering"
			order.custody = &"worker"
			person.haul.order_id = person.order_id
	residents[id].follow_delivery(_delivery_route(id, true))
	_record(recipe.village, &"departure", {"worker": id, "destination": &"market", "goods": cargo.duplicate()})

func _advance_haul(id: StringName) -> void:
	var person: Dictionary = people[id]
	var haul: Dictionary = person.haul
	var recipe: Dictionary = RECIPES[haul.profession]
	var model = residents[id]
	if haul.stage == &"out":
		if model.position.distance_to(MARKETS[recipe.village]) > REACH:
			return
		var merchant = residents[MERCHANTS[recipe.village]]
		if not merchant.at_work:
			# Waiting is real. Return with unsold cargo at night rather than
			# creating a staffed market or remote sale.
			if fposmod(now, 24.0) >= 19.0:
				haul.stage = &"back"
				model.follow_delivery(_delivery_route(id, false))
			return
		var local: Dictionary = trade.villages[recipe.village]
		if _recovery_enabled:
			_deliver_order(id, haul)
		if recovery_policy != null:
			recovery_policy.place_order(id, haul)
		for item in trade.RESOURCES:
			var price: int = local.sell[item]
			var quantity: int = mini(haul.inventory[item], int(local.merchant_copper / maxi(1, price)))
			if quantity <= 0:
				continue
			haul.inventory[item] -= quantity
			local.stock[item] += quantity
			local.merchant_copper -= quantity * price
			haul.copper += quantity * price
			_record(recipe.village, &"local_delivery", {"worker": id, "resource": item, "quantity": quantity, "copper": quantity * price})
		_shop_person(id, recipe.village)
		if village_policy != null: village_policy.buy_inputs(id,haul)
		if _recovery_enabled:
			_place_order(id, haul)
		if not recipe.source and person.order_id == 0:
			for item in recipe.inputs:
				if item not in trade.RESOURCES:
					continue
				var price: int = local.buy[item]
				var missing: int = maxi(0, recipe.inputs[item] * 2 - sites[haul.profession].inventory[item])
				var quantity: int = mini(missing, mini(local.stock[item], int(haul.copper / maxi(1, price))))
				if quantity <= 0:
					continue
				local.stock[item] -= quantity
				haul.inventory[item] += quantity
				haul.copper -= quantity * price
				local.merchant_copper += quantity * price
				_record(recipe.village, &"input_purchase", {"worker": id, "resource": item, "quantity": quantity, "copper": quantity * price})
		if _caravans_enabled and person.order_id == 0 and sites[haul.profession].tool_uses <= 1 and sites[haul.profession].inventory[&"tools"] == 0:
			var price: int = local.buy[&"tools"]
			if local.stock[&"tools"] > 0 and haul.copper >= price:
				local.stock[&"tools"] -= 1
				haul.inventory[&"tools"] += 1
				haul.copper -= price
				local.merchant_copper += price
				_record(recipe.village, &"input_purchase", {"worker": id, "resource": &"tools", "quantity": 1, "copper": price})
		if recovery_policy != null: recovery_policy.market_visit(id, haul)
		haul.stage = &"back"
		model.follow_delivery(_delivery_route(id, false))
		trade.changed.emit()
	else:
		if model.position.distance_to(player_site(haul.profession)) > 1.0:
			return
		var employer: Dictionary = sites[haul.profession]
		_put(employer.inventory, haul.inventory)
		employer.copper += haul.copper
		if _recovery_enabled and person.order_id > 0:
			var order: Dictionary = orders[person.order_id]
			if order.state == &"carrying_inputs":
				order.state = &"ready"
				order.custody = &"site"
			elif order.state == &"delivering":
				# A closed stall sent the carrier back with the buyer's goods.
				# Keep ownership and retry the real delivery next working day.
				order.state = &"produced"
				order.custody = &"site"
		_record(recipe.village, &"arrival", {"worker": id, "destination": haul.profession, "goods": haul.inventory.duplicate()})
		person.haul = {}
		# Avoid continuous empty-market shuttling; wait at the site before retry.
		person.next_attempt = now + 0.5
		model.release_delivery()

func _delivery_route(id: StringName, outbound: bool) -> PackedVector2Array:
	var model = residents[id]
	var profession: StringName = people[id].profession
	var village: StringName = RECIPES[profession].village
	var original: PackedVector2Array = model.definition.route
	var road_y := 306.0 if village == &"oak" else -270.0
	var market: Vector2 = MARKETS[village]
	var site: Vector2 = original[-1]
	# The existing villages' worksite access paths meet the horizontal road.
	# Preserve bends on the resident's route until it first reaches that road.
	var path := PackedVector2Array([site])
	for index in range(original.size() - 2, -1, -1):
		path.append(original[index])
		if absf(original[index].y - road_y) < 1.0:
			break
	path.append(Vector2(market.x, road_y))
	path.append(market)
	if not outbound:
		path.reverse()
	return path

func _shop_person(id: StringName, village: StringName) -> void:
	if not trade.villages.has(village) or not residents[MERCHANTS[village]].at_work:
		return
	if residents[id].position.distance_to(MARKETS[village]) > REACH:
		return
	var person: Dictionary = people[id]
	var local: Dictionary = trade.villages[village]
	var price: int = local.buy[&"bread"]
	var needed: int = maxi(0, 2 - person.inventory[&"bread"])
	var quantity: int = mini(needed, mini(local.stock[&"bread"], int(person.copper / maxi(1, price))))
	if quantity <= 0:
		# A failed, physically observed shopping attempt backs off. A hungry
		# baker may still perform available legal work instead of being trapped
		# forever retrying an empty stall before producing that very food.
		if _caravans_enabled and person.hunger >= 8.0 and person.inventory[&"bread"] == 0:
			person.next_food_trip = now + 4.0
		return
	person.copper -= quantity * price
	local.merchant_copper += quantity * price
	local.stock[&"bread"] -= quantity
	person.inventory[&"bread"] += quantity
	_record(village, &"food_purchase", {"worker": id, "resource": &"bread", "quantity": quantity, "copper": quantity * price})
	trade.changed.emit()
	_eat(id)

func _eat(id: StringName) -> void:
	var person: Dictionary = people[id]
	if person.hunger < 12.0 or person.inventory[&"bread"] < 1:
		return
	person.inventory[&"bread"] -= 1
	person.hunger = maxf(0.0, person.hunger - 12.0)
	consumed[&"bread"] += 1
	meals += 1
	_record(residents[id].definition.region, &"meal", {"worker": id, "resource": &"bread", "quantity": 1})

func consume_player_bread() -> bool:
	if trade.player[&"bread"] < 1 or player_hunger <= 0.0:
		return false
	trade.player[&"bread"] -= 1
	player_hunger = maxf(0.0, player_hunger - 12.0)
	consumed[&"bread"] += 1
	_record(&"", &"meal", {"worker": &"player", "resource": &"bread", "quantity": 1})
	trade.changed.emit()
	return true

func eat_player_bread() -> bool:
	last_error = bread_reason()
	if last_error != &"": return _deny(last_error)
	return consume_player_bread()

func audited_totals() -> Dictionary:
	return audit().explained

func advance_travel(real_delta: float) -> void:
	# Only addition/multiplication and a handful of existing road waypoints.
	# Decisions, stock scans and event publication stay on the due-time tick.
	for caravan in caravans.values():
		if not travel_gate.is_valid() or travel_gate.call(caravan):
			caravan.advance(real_delta)

func caravan_route(origin: StringName, destination: StringName) -> PackedVector2Array:
	if origin == destination or origin not in MARKETS or destination not in MARKETS:
		return PackedVector2Array()
	var path := PackedVector2Array([MARKETS[&"oak"], Vector2(354, 306), Vector2(2436, 306),
		Vector2(2436, -270), Vector2(1890, -270), MARKETS[&"willow"]])
	if origin == &"willow":
		path.reverse()
	return path

func _refresh_prices() -> void:
	_next_prices = now + 1.0
	for village in trade.villages:
		var local: Dictionary = trade.villages[village]
		for item in trade.RESOURCES:
			var target: int = MARKET_TARGET[village][item]
			var scarcity := clampi(roundi(2.0 * (target - local.stock[item]) / target), -2, 2)
			var price: int = maxi(2, PRICE_BASE[village][item] + scarcity)
			local.buy[item] = price
			local.sell[item] = maxi(1, price - 2)
	trade.changed.emit()

func _local_demand(village: StringName) -> Dictionary:
	var result := {}
	for item in trade.RESOURCES:
		result[item] = maxi(0, MARKET_TARGET[village][item] - trade.villages[village].stock[item])
		if recovery_policy != null:
			result[item] = mini(result[item], int(trade.villages[village].merchant_copper / maxi(1, trade.villages[village].sell[item])))
	# Local common meals supersede speculative survival-food imports. A small
	# retail buffer is replenished only after real consumers have depleted it.
	if village_policy != null:
		var local: Dictionary = trade.villages[village]
		result[&"bread"] = mini(maxi(0,2-local.stock[&"bread"]),
			int(local.merchant_copper / maxi(1,local.sell[&"bread"])))
	return result

func _advance_caravan(caravan) -> void:
	caravan.hunger = minf(100.0, caravan.hunger + now - caravan.last_need)
	caravan.last_need = now
	if caravan.hunger >= 12.0 and caravan.food > 0:
		caravan.food -= 1
		caravan.hunger = maxf(0.0, caravan.hunger - 12.0)
		consumed[&"bread"] += 1
		meals += 1
		_record(&"", &"caravan_meal", {"worker": caravan.id, "resource": &"bread", "quantity": 1})
	if caravan.traveling:
		return
	var village: StringName = caravan.village
	if caravan.position.distance_to(MARKETS[village]) > 0.1:
		return
	if caravan.arrival_pending:
		caravan.arrival_pending = false
		_record(village, &"caravan_arrival", {"worker": caravan.id, "title": caravan.title,
			"goods": caravan.inventory.duplicate(), "copper": caravan.copper})
	if pending_departures.has(caravan.id):
		var waiting: Dictionary = pending_departures[caravan.id]
		if now >= waiting.due:
			pending_departures.erase(caravan.id)
			_depart_caravan(caravan, waiting.target, true)
		return
	if now < caravan.next_decision or not residents[MERCHANTS[village]].at_work:
		return
	caravan.next_decision = now + 0.5
	var local: Dictionary = trade.villages[village]
	# The only read of current market data for this trader is at the actual
	# staffed stall. All remote expectations below use this trader's own cache.
	caravan.observe(local, _local_demand(village), now)
	if recovery_policy != null and recovery_policy.advance_consignment(caravan): return
	if recovery_policy != null and recovery_policy.waiting_order(caravan.id): return
	_caravan_sell(caravan, village)
	_caravan_food(caravan, village)
	if recovery_policy != null and recovery_policy.plan_procurement(caravan): return
	caravan.observe(local, _local_demand(village), now)
	var other: StringName = &"willow" if village == &"oak" else &"oak"
	if not caravan.knows(other, now):
		caravan.last_plan = {"mode": &"explore", "from": village, "to": other,
			"expected_profit": 0, "quote_hour": -1.0}
		_depart_caravan(caravan, other)
		return
	_caravan_buy(caravan, village, other)
	# Unsold goods retain their ownership and cost. A failed expectation may
	# legitimately strand capital; exploration is retried only after a wait.
	if caravan.load_size() > 0:
		if recovery_policy == null or recovery_policy.should_depart(caravan, other): _depart_caravan(caravan, other)
	else:
		caravan.last_plan = {"mode": &"wait", "from": village, "to": other, "expected_profit": 0,
			"quote_hour": caravan.quotes[other].hour}

func _caravan_sell(caravan, village: StringName) -> void:
	var local: Dictionary = trade.villages[village]
	var demand := _local_demand(village)
	for item in trade.RESOURCES:
		if caravan.inventory[item] <= 0:
			continue
		var price: int = local.sell[item]
		# Selling below actual cost is allowed after a stale forecast: there is
		# no guaranteed profit or hidden compensation for a bad journey.
		var quantity: int = mini(caravan.inventory[item], mini(demand[item], int(local.merchant_copper / price)))
		if quantity <= 0:
			continue
		var before: int = caravan.inventory[item]
		var cost: int = caravan.costs[item] if quantity == before \
			else floori(float(caravan.costs[item]) * quantity / before)
		caravan.inventory[item] -= quantity
		caravan.costs[item] -= cost
		local.stock[item] += quantity
		local.merchant_copper -= quantity * price
		caravan.copper += quantity * price
		caravan.profit += quantity * price - cost
		caravan.sales += quantity
		_record(village, &"caravan_sale", {"worker": caravan.id, "title": caravan.title,
			"resource": item, "quantity": quantity, "copper": quantity * price, "cost": cost})
		trade.changed.emit()

func _caravan_food(caravan, village: StringName) -> void:
	if recovery_policy != null and caravan.food < 1 and caravan.hunger >= 4.0 and caravan.inventory[&"bread"] > 0:
		var cost: int = ceili(float(caravan.costs[&"bread"])/caravan.inventory[&"bread"])
		caravan.inventory[&"bread"] -= 1
		caravan.costs[&"bread"] -= cost
		caravan.food += 1
		_record(village, &"cargo_food", {"worker":caravan.id,"quantity":1,"cost":cost})
	if caravan.food >= 1 or caravan.hunger < 4.0:
		return
	var local: Dictionary = trade.villages[village]
	var price: int = local.buy[&"bread"]
	if local.stock[&"bread"] <= 0 or caravan.copper < price:
		return
	local.stock[&"bread"] -= 1
	local.merchant_copper += price
	caravan.copper -= price
	caravan.food += 1
	_record(village, &"caravan_buy", {"worker": caravan.id, "title": caravan.title,
		"resource": &"bread", "quantity": 1, "copper": price, "purpose": &"food"})
	trade.changed.emit()

func _caravan_buy(caravan, village: StringName, other: StringName) -> void:
	if not caravan.knows(other,now): return
	var local: Dictionary = trade.villages[village]
	var quote: Dictionary = caravan.quotes[other]
	var best_item: StringName = &""
	var best_quantity := 0
	var best_profit := 2
	var best_price := 0
	var best_seller: StringName = &"market"
	var room: int = Caravan.CAPACITY - caravan.load_size()
	for item in trade.RESOURCES:
		var offers := {&"market":{"quantity":local.stock[item],"price":local.buy[item]}}
		if village_policy != null:
			var shared: Dictionary = village_policy.caravan_offer(caravan,village,item)
			if not shared.is_empty(): offers[&"commons"] = shared
		for seller in offers:
			var offer: Dictionary = offers[seller]
			var price: int = offer.price
			var margin: int = quote.sell[item] - price
			if margin <= 0: continue
			var known_need: int = maxi(0, quote.demand[item] - caravan.inventory[item])
			var quantity: int = mini(room, mini(offer.quantity, mini(known_need, int(maxi(0, caravan.copper - 4) / price))))
			var expected := quantity * margin
			if expected > best_profit:
				best_profit = expected
				best_quantity = quantity
				best_item = item
				best_price = price
				best_seller = seller
	if best_quantity <= 0:
		return
	if best_seller == &"commons":
		if not village_policy.sell_to_caravan(caravan,village,best_item,best_quantity,best_price): return
	else:
		local.stock[best_item] -= best_quantity
		local.merchant_copper += best_quantity * best_price
		caravan.inventory[best_item] += best_quantity
		caravan.costs[best_item] += best_quantity * best_price
		caravan.copper -= best_quantity * best_price
		caravan.purchases += best_quantity
	caravan.last_plan = {"mode": &"profit", "from": village, "to": other, "resource": best_item,
		"quantity": best_quantity, "expected_profit": best_profit, "quote_hour": quote.hour,
		"expected_bid": quote.sell[best_item], "purchase_ask": best_price, "seller":best_seller}
	_record(village, &"caravan_buy", {"worker": caravan.id, "title": caravan.title,
		"resource": best_item, "quantity": best_quantity, "copper": best_quantity * best_price,
		"expected_profit": best_profit, "quote_hour": quote.hour,"seller":best_seller,
		"quoted_demand":quote.demand[best_item],"expected_bid":quote.sell[best_item],"purchase_ask":best_price})
	trade.changed.emit()

func _depart_caravan(caravan, target: StringName, gate_satisfied := false) -> void:
	var origin: StringName = caravan.village
	if not gate_satisfied and departure_gate.is_valid():
		var due: float = departure_gate.call(caravan, target, now)
		if due > now:
			pending_departures[caravan.id] = {"target": target, "due": due}
			return
	if not caravan.begin_journey(target, caravan_route(origin, target)):
		return
	_record(origin, &"caravan_departure", {"worker": caravan.id, "title": caravan.title,
		"destination": target, "goods": caravan.inventory.duplicate(), "plan": caravan.last_plan.duplicate()})

func _transform(inputs: Dictionary, outputs: Dictionary, destination: Dictionary) -> void:
	for item in inputs:
		consumed[item] += inputs[item]
	for item in outputs:
		produced[item] += outputs[item]
	_put(destination, outputs)

func _reserve_tool(profession: StringName, own: bool, worker: StringName) -> bool:
	var uses: int = player_tool_uses[profession] if own else sites[profession].tool_uses
	var inventory: Dictionary = trade.player if own else sites[profession].inventory
	if uses <= 0:
		if inventory[&"tools"] < 1:
			return false
		inventory[&"tools"] -= 1
		consumed[&"tools"] += 1
		uses = 4
		_record(RECIPES[profession].village, &"tool_used", {"worker": worker, "resource": &"tools", "quantity": 1})
	if own:
		player_tool_uses[profession] = uses - 1
	else:
		sites[profession].tool_uses = uses - 1
	return true

func _refund_tool(profession: StringName, own: bool) -> void:
	if own:
		player_tool_uses[profession] += 1
	else:
		sites[profession].tool_uses += 1

func _place_order(id: StringName, haul: Dictionary) -> bool:
	if recovery_policy != null: return recovery_policy.place_order(id, haul)
	var person: Dictionary = people[id]
	var profession: StringName = person.profession
	if person.order_id != 0 or profession not in [&"bake", &"smith"]:
		return false
	var recipe: Dictionary = RECIPES[profession]
	var village: StringName = recipe.village
	if residents[id].position.distance_to(MARKETS[village]) > REACH \
		or not residents[MERCHANTS[village]].at_work:
		return false
	var local: Dictionary = trade.villages[village]
	var output: StringName = &"bread" if profession == &"bake" else &"tools"
	# One real batch and one active contract per worksite. This is a local
	# reseller's stock order, not a guarantee that every resident can afford it.
	if local.stock[output] >= (8 if profession == &"bake" else 2):
		return false
	var employer: Dictionary = sites[profession]
	var inputs: Dictionary = recipe.inputs.duplicate()
	var maintenance := false
	var supplied_tool := false
	if employer.tool_uses <= 0 and employer.inventory[&"tools"] == 0:
		if profession == &"smith":
			maintenance = true
			_put(inputs, MAINTENANCE_INPUTS)
		else:
			inputs[&"tools"] = 1
			supplied_tool = true
	var fee: int = recipe.wage + PROCESSING_FEE + (MAINTENANCE_WAGE if maintenance else 0)
	if local.merchant_copper < fee or not _has(local.stock, inputs):
		return false
	var material_value := 0
	for item in inputs:
		material_value += inputs[item] * local.buy[item]
	_take(local.stock, inputs)
	local.merchant_copper -= fee
	var identifier := _next_order_id
	_next_order_id += 1
	orders[identifier] = {"id": identifier, "worker": id, "profession": profession, "buyer": village,
		"placed": now, "state": &"carrying_inputs", "custody": &"worker", "inventory": inputs.duplicate(),
		"cash": fee, "wage": recipe.wage, "processing_fee": PROCESSING_FEE,
		"material_value": material_value, "batch_cost": material_value + fee,
		"inputs": inputs.duplicate(), "outputs": recipe.outputs.duplicate(),
		"manual": maintenance, "supplied_tool": supplied_tool, "delivered": -1.0}
	person.order_id = identifier
	haul.order_id = identifier
	_trim_orders()
	_record(village, &"order_placed", {"worker": id, "order_id": identifier, "profession": profession,
		"inputs": inputs.duplicate(), "outputs": recipe.outputs.duplicate(), "escrow": fee,
		"material_value": material_value, "batch_cost": material_value + fee})
	trade.changed.emit()
	return true

func _start_order_work(id: StringName) -> bool:
	var person: Dictionary = people[id]
	if not person.job.is_empty() or not residents[id].at_work or not _working(residents[id]):
		return false
	var order: Dictionary = orders[person.order_id]
	if order.state == &"produced" and order.custody == &"site":
		_start_haul(id, order.profession)
		return true
	if order.state != &"ready" or order.custody != &"site":
		return false
	var profession: StringName = order.profession
	var employer: Dictionary = sites[profession]
	if order.manual and employer.tool_uses <= 0:
		return _begin_maintenance(id, order.id)
	if employer.tool_uses <= 0 and employer.inventory[&"tools"] == 0 and order.inventory.get(&"tools", 0) > 0:
		# Buyer-provided tool is installed as a genuine input service, not
		# quietly transferred to the producer's saleable personal inventory.
		order.inventory[&"tools"] -= 1
		consumed[&"tools"] += 1
		employer.tool_uses += 4
		_record(RECIPES[profession].village, &"tool_used", {"worker": id, "order_id": order.id, "resource": &"tools", "quantity": 1})
	var recipe: Dictionary = RECIPES[profession]
	if recovery_policy != null and (recipe.source or profession == &"farm") and not _has(order.inventory, recipe.inputs):
		var source: Dictionary = trade.sources if recipe.source else employer.inventory
		if not _has(source, recipe.inputs): return false
		_take(source, recipe.inputs)
		_put(order.inventory, recipe.inputs)
	if not _has(order.inventory, recipe.inputs) or order.cash < order.wage \
		or not _reserve_tool(profession, false, id):
		return false
	_take(order.inventory, recipe.inputs)
	order.cash -= order.wage
	order.state = &"working"
	person.job = {"profession": profession, "due": now + recipe.duration,
		"inputs": recipe.inputs.duplicate(), "wage": order.wage, "tool_reserved": true, "order_id": order.id}
	_record(RECIPES[profession].village, &"work_started", {"worker": id, "profession": profession,
		"order_id": order.id, "due": person.job.due})
	return true

func _deliver_order(id: StringName, haul: Dictionary) -> bool:
	var person: Dictionary = people[id]
	var identifier: int = haul.get("order_id", 0)
	if identifier <= 0 or not orders.has(identifier):
		return false
	var order: Dictionary = orders[identifier]
	var village: StringName = RECIPES[order.profession].village
	if order.state != &"delivering" or order.custody != &"worker" \
		or residents[id].position.distance_to(MARKETS[village]) > REACH \
		or not residents[MERCHANTS[village]].at_work:
		return false
	var goods: Dictionary = order.inventory.duplicate()
	for item in goods.keys():
		if goods[item] == 0: goods.erase(item)
	if caravans.has(order.buyer):
		var buyer = caravans[order.buyer]
		if buyer.traveling or buyer.position.distance_to(MARKETS[village]) > REACH: return false
		var quantity := 0
		for amount in goods.values(): quantity += amount
		if buyer.load_size() + quantity > Caravan.CAPACITY: return false
		_put(buyer.inventory, goods)
		var output: StringName = &"bread" if order.profession == &"bake" else &"tools"
		buyer.costs[output] += order.batch_cost
	else:
		_put(trade.villages[village].stock, goods)
	order.inventory.clear()
	# The remaining actual processing fee travels back with the carrier;
	# no cash appears at the distant workshop when the buyer receives goods.
	haul.copper += order.cash
	order.cash = 0
	order.state = &"delivered"
	order.custody = &"buyer"
	order.delivered = now
	orders_completed += 1
	person.order_id = 0
	_record(village, &"order_delivered", {"worker": id, "order_id": identifier,
		"profession": order.profession, "outputs": goods, "processing_fee": order.processing_fee})
	trade.changed.emit()
	return true

func _begin_maintenance(id: StringName, order_id := 0) -> bool:
	var person: Dictionary = people[id]
	var employer: Dictionary = sites[&"smith"]
	if person.profession != &"smith" or not person.job.is_empty() or not residents[id].at_work \
		or not _working(residents[id]) or employer.tool_uses > 0:
		return false
	var owner: Dictionary = orders[order_id] if order_id > 0 else employer
	var cash_key: String = "cash" if order_id > 0 else "copper"
	if not _has(owner.inventory, MAINTENANCE_INPUTS) or owner[cash_key] < MAINTENANCE_WAGE:
		return false
	_take(owner.inventory, MAINTENANCE_INPUTS)
	owner[cash_key] -= MAINTENANCE_WAGE
	person.job = {"profession": &"smith", "due": now + MAINTENANCE_HOURS,
		"inputs": MAINTENANCE_INPUTS.duplicate(), "wage": MAINTENANCE_WAGE,
		"tool_reserved": false, "order_id": order_id, "manual": true}
	# Descriptor for UI/persistence; inventory and wage live only in person.job.
	manual_maintenance[id] = {"worker": id, "due": person.job.due, "order_id": order_id}
	if order_id > 0:
		owner.state = &"maintenance"
	_record(&"oak", &"maintenance_started", {"worker": id, "due": person.job.due, "order_id": order_id})
	return true

func _trim_orders() -> void:
	if orders.size() <= ORDER_HISTORY_LIMIT:
		return
	for identifier in orders.keys():
		if orders.size() <= ORDER_HISTORY_LIMIT:
			return
		if orders[identifier].state == &"delivered":
			orders.erase(identifier)

func _working(model) -> bool:
	var hour := fposmod(now, 24.0)
	return hour >= model.definition.start_hour and hour < model.definition.end_hour

func _player_at(profession: StringName) -> bool:
	return _player_position.distance_to(player_site(profession)) <= REACH

func _has_saleable(inventory: Dictionary) -> bool:
	for item in trade.RESOURCES:
		if inventory[item] > 0:
			return true
	return false

func _bag() -> Dictionary:
	var result := {}
	for item in GOODS:
		result[item] = 0
	return result

func _has(inventory: Dictionary, amounts: Dictionary) -> bool:
	for item in amounts:
		if inventory.get(item, 0) < amounts[item]:
			return false
	return true

func _take(inventory: Dictionary, amounts: Dictionary) -> void:
	for item in amounts:
		inventory[item] -= amounts[item]

func _put(inventory: Dictionary, amounts: Dictionary) -> void:
	for item in amounts:
		inventory[item] = inventory.get(item, 0) + amounts[item]

func live_totals() -> Dictionary:
	var result: Dictionary = trade.totals()
	for item in GOODS:
		if not result.has(item):
			result[item] = 0
	for person in people.values():
		result[&"copper"] += person.copper
		_put(result, person.inventory)
		if not person.job.is_empty():
			_put(result, person.job.inputs)
			result[&"copper"] += person.job.wage
		if not person.haul.is_empty():
			_put(result, person.haul.inventory)
			result[&"copper"] += person.haul.copper
	for site in sites.values():
		result[&"copper"] += site.copper
		_put(result, site.inventory)
	if not player_job.is_empty():
		_put(result, player_job.inputs)
		result[&"copper"] += player_job.wage
	for caravan in caravans.values():
		result[&"copper"] += caravan.copper
		_put(result, caravan.inventory)
		result[&"bread"] += caravan.food
	for order in orders.values():
		result[&"copper"] += order.cash
		_put(result, order.inventory)
	if village_policy != null: _put(result,village_policy.live_totals())
	return result

func audit() -> Dictionary:
	var live := live_totals()
	var explained := live.duplicate()
	for item in GOODS:
		explained[item] += consumed[item] - produced[item]
	var valid := explained == _initial
	for value in live.values():
		valid = valid and value >= 0
	valid = valid and _owners_nonnegative()
	return {"valid": valid, "initial": _initial.duplicate(), "live": live,
		"explained": explained, "produced": produced.duplicate(), "consumed": consumed.duplicate(),
		"completed": completed.duplicate(), "wages": paid_wages, "meals": meals, "events": _sequence,
		"orders_completed": orders_completed, "maintenance_completed": maintenance_completed}

func _owners_nonnegative() -> bool:
	if not _nonnegative(trade.player) or not _nonnegative(trade.sources) or trade.used_gel < 0:
		return false
	for local in trade.villages.values():
		if local.merchant_copper < 0 or local.buyer_copper < 0 \
			or not _nonnegative(local.stock) or not _nonnegative(local.bought):
			return false
	for site in sites.values():
		if site.copper < 0 or site.tool_uses < 0 or not _nonnegative(site.inventory):
			return false
	for person in people.values():
		if person.copper < 0 or not _nonnegative(person.inventory):
			return false
		if not person.job.is_empty() and (person.job.wage < 0 or not _nonnegative(person.job.inputs)):
			return false
		if not person.haul.is_empty() and (person.haul.copper < 0 or not _nonnegative(person.haul.inventory)):
			return false
	if not player_job.is_empty() and (player_job.wage < 0 or not _nonnegative(player_job.inputs)):
		return false
	for caravan in caravans.values():
		if caravan.copper < 0 or caravan.food < 0 or not _nonnegative(caravan.inventory) or not _nonnegative(caravan.costs):
			return false
	for order in orders.values():
		if order.cash < 0 or not _nonnegative(order.inventory):
			return false
	return _nonnegative(player_tool_uses)

func _nonnegative(inventory: Dictionary) -> bool:
	for value in inventory.values():
		if value < 0:
			return false
	return true

func _record(village: StringName, kind: StringName, details: Dictionary) -> void:
	_sequence += 1
	var entry := {"sequence": _sequence, "hour": now, "village": village, "kind": kind, "details": details}
	ledger.append(entry)
	if ledger.size() > LEDGER_LIMIT:
		ledger.pop_front()
	fact.emit(entry)
