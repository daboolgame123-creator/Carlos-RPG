extends RefCounted

## Disposable Godot-session economy. All capital/resources below are declared
## genesis endowments, never a periodic refill. The renderer does not own state.
signal changed
signal fact(record: Dictionary)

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

func configure(market, resident_models: Dictionary, start_hour := 7.7) -> void:
	assert(not _configured, "Economic genesis may only be applied once")
	_configured = true
	trade = market
	residents = resident_models
	now = start_hour
	_last_player_need = start_hour
	_next_think = start_hour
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
			"profession": &"trade", "job": {}, "haul": {}, "next_attempt": start_hour}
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
		sites[profession] = {"copper": 40, "inventory": stock}
		completed[profession] = 0
	_initial = live_totals()
	_record(&"", &"genesis", {"capital": _initial[&"copper"], "resources": _initial.duplicate()})

func advance(absolute_hour: float) -> void:
	if not _configured or absolute_hour < now:
		return
	now = absolute_hour
	player_hunger = minf(100.0, player_hunger + now - _last_player_need)
	_last_player_need = now
	_check_player_job()
	if now < _next_think:
		return
	_next_think = now + THINK_HOURS
	for id in people:
		var person: Dictionary = people[id]
		person.hunger = minf(100.0, person.hunger + (now - person.last_need))
		person.last_need = now
		_eat(id)
		if not person.haul.is_empty():
			_advance_haul(id)
			continue
		if not person.job.is_empty():
			_advance_job(id)
			continue
		var profession: StringName = person.profession
		if RECIPES.has(profession):
			_try_work(id, profession)
		elif residents[id].at_work:
			_shop_person(id, residents[id].definition.region)
	changed.emit()

func activity_for(id: StringName) -> StringName:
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

func begin_player_work(profession: StringName, absolute_hour: float, own_inputs := false) -> bool:
	if not _configured or not RECIPES.has(profession) or not player_job.is_empty() or absolute_hour < now or not _player_at(profession):
		return false
	var recipe: Dictionary = RECIPES[profession]
	var employer: Dictionary = sites[profession]
	var input: Dictionary = trade.player if own_inputs else employer.inventory
	if recipe.source:
		input = trade.sources
	if not _has(input, recipe.inputs) or (not own_inputs and employer.copper < recipe.wage):
		return false
	var escrow: Dictionary = recipe.inputs.duplicate()
	_take(input, escrow)
	var wage: int = 0 if own_inputs else recipe.wage
	employer.copper -= wage
	player_job = {"profession": profession, "due": absolute_hour + recipe.duration,
		"inputs": escrow, "wage": wage, "own": own_inputs}
	_record(recipe.village, &"work_started", {"worker": &"player", "profession": profession, "due": player_job.due})
	trade.changed.emit()
	return true

func cancel_player_work() -> bool:
	if player_job.is_empty():
		return false
	var profession: StringName = player_job.profession
	var recipe: Dictionary = RECIPES[profession]
	var target: Dictionary = trade.player if player_job.own else sites[profession].inventory
	if recipe.source:
		target = trade.sources
	_put(target, player_job.inputs)
	sites[profession].copper += player_job.wage
	player_job.clear()
	_record(recipe.village, &"work_cancelled", {"worker": &"player", "profession": profession})
	trade.changed.emit()
	return true

func _check_player_job() -> void:
	if player_job.is_empty():
		return
	if not _player_at(player_job.profession):
		cancel_player_work()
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
	if person.hunger >= 8.0 and person.inventory[&"bread"] == 0:
		_start_haul(id, profession)
		return
	var input: Dictionary = trade.sources if recipe.source else employer.inventory
	if not _has(input, recipe.inputs):
		if not recipe.source and employer.copper > 0:
			_start_haul(id, profession)
		return
	if employer.copper < recipe.wage:
		if _has_saleable(employer.inventory):
			_start_haul(id, profession)
		return
	for item in recipe.outputs:
		if item in TARGETS and employer.inventory[item] + trade.villages[recipe.village].stock[item] >= TARGETS[item]:
			if _has_saleable(employer.inventory):
				_start_haul(id, profession)
			return
	# Reserve the exact inputs and an affordable wage once. Neither can be
	# reused by the player or another worker while the work is in progress.
	_take(input, recipe.inputs)
	employer.copper -= recipe.wage
	person.job = {"profession": profession, "due": now + recipe.duration,
		"inputs": recipe.inputs.duplicate(), "wage": recipe.wage}
	_record(recipe.village, &"work_started", {"worker": id, "profession": profession, "due": person.job.due})

func _advance_job(id: StringName) -> void:
	var person: Dictionary = people[id]
	var job: Dictionary = person.job
	var recipe: Dictionary = RECIPES[job.profession]
	var employer: Dictionary = sites[job.profession]
	if not residents[id].at_work or not _working(residents[id]):
		var target: Dictionary = trade.sources if recipe.source else employer.inventory
		_put(target, job.inputs)
		employer.copper += job.wage
		person.job = {}
		_record(recipe.village, &"work_cancelled", {"worker": id, "profession": job.profession})
		return
	if now < job.due:
		return
	_transform(job.inputs, recipe.outputs, employer.inventory)
	person.copper += job.wage
	paid_wages += job.wage
	completed[job.profession] += 1
	person.job = {}
	_record(recipe.village, &"production", {"worker": id, "profession": job.profession,
		"inputs": job.inputs.duplicate(), "outputs": recipe.outputs.duplicate(), "wage": job.wage})
	_start_haul(id, job.profession)

func _start_haul(id: StringName, profession: StringName) -> void:
	var person: Dictionary = people[id]
	if not person.haul.is_empty():
		return
	var recipe: Dictionary = RECIPES[profession]
	var employer: Dictionary = sites[profession]
	var cargo := _bag()
	for item in recipe.outputs:
		if item not in trade.RESOURCES:
			continue
		var amount: int = mini(8, employer.inventory[item])
		employer.inventory[item] -= amount
		cargo[item] += amount
	var copper: int = mini(24, employer.copper)
	employer.copper -= copper
	person.haul = {"profession": profession, "stage": &"out", "inventory": cargo, "copper": copper}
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
		if not recipe.source:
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
		haul.stage = &"back"
		model.follow_delivery(_delivery_route(id, false))
		trade.changed.emit()
	else:
		if model.position.distance_to(player_site(haul.profession)) > 1.0:
			return
		var employer: Dictionary = sites[haul.profession]
		_put(employer.inventory, haul.inventory)
		employer.copper += haul.copper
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
	if person.hunger < 8.0 or person.inventory[&"bread"] < 1:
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
	return consume_player_bread()

func audited_totals() -> Dictionary:
	return audit().explained

func _transform(inputs: Dictionary, outputs: Dictionary, destination: Dictionary) -> void:
	for item in inputs:
		consumed[item] += inputs[item]
	for item in outputs:
		produced[item] += outputs[item]
	_put(destination, outputs)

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
	return result

func audit() -> Dictionary:
	var live := live_totals()
	var explained := live.duplicate()
	for item in GOODS:
		explained[item] += consumed[item] - produced[item]
	var valid := explained == _initial
	for value in live.values():
		valid = valid and value >= 0
	return {"valid": valid, "initial": _initial.duplicate(), "live": live,
		"explained": explained, "produced": produced.duplicate(), "consumed": consumed.duplicate(),
		"completed": completed.duplicate(), "wages": paid_wages, "meals": meals, "events": _sequence}

func _record(village: StringName, kind: StringName, details: Dictionary) -> void:
	_sequence += 1
	var entry := {"sequence": _sequence, "hour": now, "village": village, "kind": kind, "details": details}
	ledger.append(entry)
	if ledger.size() > LEDGER_LIMIT:
		ledger.pop_front()
	fact.emit(entry)
