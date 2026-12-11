extends RefCounted

signal changed
signal rejected(code: StringName)
var last_error: StringName = &""
var context_reason: Callable
var sale_protected: Callable

func _deny(code: StringName) -> bool:
	last_error = code
	rejected.emit(code)
	return false

func buy_reason(village: StringName, resource: StringName) -> StringName:
	if not villages.has(village) or resource not in RESOURCES: return &"invalid"
	if context_reason.is_valid():
		var context: StringName = context_reason.call(village)
		if context != &"": return context
	if villages[village].stock[resource] < 1: return &"stock"
	if player[&"copper"] < villages[village].buy[resource]: return &"funds"
	return &""

func offer_reason(village: StringName, resource: StringName) -> StringName:
	if sale_protected.is_valid() and sale_protected.call(resource): return &"protected_item"
	if not villages.has(village) or resource not in RESOURCES: return &"invalid"
	if villages[village].offers.has(resource): return &"offer_exists"
	return &"stock" if player[resource] < 1 else &""

func gel_reason(target) -> StringName:
	if player[&"gel"] < 1: return &"no_gel"
	if target.hp <= 0: return &"dead"
	return &"full_health" if target.hp >= target.max_hp else &""
signal transaction(village: StringName, kind: StringName, resource: StringName, quantity: int, copper: int)

const RESOURCES: Array[StringName] = [&"iron_ore", &"grain", &"wood", &"gel", &"hide", &"bread", &"tools"]
const INSPECTION_HOURS := 0.25

var player := {&"copper": 14, &"iron_ore": 0, &"grain": 0, &"wood": 0, &"gel": 0, &"hide": 0, &"bread": 0, &"tools": 0, &"seed": 0, &"water": 0}
var used_gel := 0
var villages := {
	&"oak": {
		"merchant_copper": 0, "buyer_copper": 18,
		"stock": {&"iron_ore": 3, &"grain": 1, &"wood": 0, &"gel": 0, &"hide": 0},
		"bought": {&"iron_ore": 0, &"grain": 0, &"wood": 0, &"gel": 0, &"hide": 0},
		"buy": {&"iron_ore": 6, &"grain": 6, &"wood": 7, &"gel": 4, &"hide": 6},
		"sell": {&"iron_ore": 8, &"grain": 5, &"wood": 6, &"gel": 2, &"hide": 3},
		"offers": {}, "buyer_since": -1.0},
	&"willow": {
		"merchant_copper": 0, "buyer_copper": 24,
		"stock": {&"iron_ore": 0, &"grain": 5, &"wood": 4, &"gel": 0, &"hide": 0},
		"bought": {&"iron_ore": 0, &"grain": 0, &"wood": 0, &"gel": 0, &"hide": 0},
		"buy": {&"iron_ore": 13, &"grain": 3, &"wood": 4, &"gel": 4, &"hide": 6},
		"sell": {&"iron_ore": 11, &"grain": 2, &"wood": 3, &"gel": 2, &"hide": 4},
		"offers": {}, "buyer_since": -1.0}
}
var sources := {&"iron_ore": 3, &"grain": 3, &"wood": 3, &"gel": 0, &"hide": 0, &"bread": 0, &"tools": 0}

func _init() -> void:
	for local in villages.values():
		for resource in [&"bread", &"tools"]:
			local.stock[resource] = 0
			local.bought[resource] = 0
			local.buy[resource] = 3 if resource == &"bread" else 10
			local.sell[resource] = 2 if resource == &"bread" else 7

func buy(village: StringName, resource: StringName) -> bool:
	last_error = buy_reason(village, resource)
	if last_error != &"": return _deny(last_error)
	if not villages.has(village) or resource not in RESOURCES:
		return false
	var local: Dictionary = villages[village]
	var price: int = local.buy[resource]
	if local.stock[resource] < 1 or player[&"copper"] < price:
		return false
	local.stock[resource] -= 1
	local.merchant_copper += price
	player[&"copper"] -= price
	player[resource] += 1
	transaction.emit(village, &"player_buy", resource, 1, price)
	changed.emit()
	return true

func list_offer(village: StringName, resource: StringName, absolute_hour: float) -> bool:
	last_error = offer_reason(village, resource)
	if last_error != &"": return _deny(last_error)
	if not villages.has(village) or resource not in RESOURCES:
		return false
	var offers: Dictionary = villages[village].offers
	if offers.has(resource) or player[resource] < 1:
		return false
	player[resource] -= 1
	offers[resource] = absolute_hour
	changed.emit()
	return true

func cancel(village: StringName, resource: StringName) -> bool:
	if not villages.has(village) or not villages[village].offers.has(resource):
		return _deny(&"no_offer")
	last_error = &""
	villages[village].offers.erase(resource)
	player[resource] += 1
	changed.emit()
	return true

func settle(village: StringName, hour: float, buyer_present: bool) -> Array[StringName]:
	var sold: Array[StringName] = []
	var local: Dictionary = villages[village]
	if not buyer_present:
		local.buyer_since = -1.0
		return sold
	if local.buyer_since < 0.0:
		local.buyer_since = hour
	for resource in local.offers.keys():
		if hour < maxf(local.offers[resource], local.buyer_since) + INSPECTION_HOURS:
			continue
		var price: int = local.sell[resource]
		if local.buyer_copper < price:
			continue
		local.buyer_copper -= price
		player[&"copper"] += price
		local.bought[resource] += 1
		local.offers.erase(resource)
		sold.append(resource)
		transaction.emit(village, &"player_sell", resource, 1, price)
	if not sold.is_empty():
		changed.emit()
	return sold

func gather(resource: StringName) -> bool:
	if not sources.has(resource) or sources[resource] < 1:
		return false
	sources[resource] -= 1
	player[resource] += 1
	changed.emit()
	return true

func totals() -> Dictionary:
	var result := player.duplicate()
	result[&"gel"] += used_gel
	for resource in RESOURCES:
		result[resource] += sources[resource]
	for local in villages.values():
		result[&"copper"] += local.merchant_copper + local.buyer_copper
		for resource in RESOURCES:
			result[resource] += local.stock[resource] + local.bought[resource] + int(local.offers.has(resource))
	return result

func use_gel(target) -> bool:
	last_error = gel_reason(target)
	if last_error != &"": return _deny(last_error)
	player[&"gel"] -= 1
	used_gel += 1
	target.hp = mini(target.max_hp, target.hp + 2)
	target.queue_redraw()
	changed.emit()
	return true
