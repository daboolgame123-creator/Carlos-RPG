extends RefCounted

signal changed
signal rejected(code: StringName)
var last_error: StringName = &""
var context_reason: Callable

func _deny(code: StringName) -> bool:
	last_error = code
	rejected.emit(code)
	return false
signal transaction(village: StringName, kind: StringName, item: StringName, copper: int)

const Weapons = preload("res://weapons.gd")
const CAVE_BLADE := &"wayfarer_blade"
const MINE_AXE := &"miner_axe"
const SECRET_DAGGER := &"hidden_fang"
const CAVE_OWNER := &"rock_cave"
const WIND_SPEAR := &"watchman_spear"
const WIND_OWNER := &"wind"
# Explicit finite opening stock, not a production/refill rule. These identities
# never change definition, and every identity has exactly one current custodian.
const GENESIS := {
	&"starter_sword": {"definition": &"sword_basic", "owner": &"player"},
	&"oak_sword": {"definition": &"sword_long", "owner": &"oak"},
	&"oak_axe": {"definition": &"axe_basic", "owner": &"oak"},
	&"oak_bow": {"definition": &"bow_basic", "owner": &"oak"},
	&"oak_spear": {"definition": &"spear_basic", "owner": &"oak"},
	&"oak_dagger": {"definition": &"dagger_basic", "owner": &"oak"},
	&"willow_spear": {"definition": &"spear_basic", "owner": &"willow"},
	&"willow_dagger": {"definition": &"dagger_basic", "owner": &"willow"},
	&"legacy_axe": {"definition": &"axe_basic", "owner": &"player"},
	&"legacy_bow": {"definition": &"bow_basic", "owner": &"player"},
	CAVE_BLADE: {"definition": &"sword_wayfarer", "owner": CAVE_OWNER},
	MINE_AXE: {"definition": &"axe_miner", "owner": CAVE_OWNER},
	SECRET_DAGGER: {"definition": &"dagger_hidden", "owner": CAVE_OWNER},
	WIND_SPEAR: {"definition": &"spear_watchman", "owner": WIND_OWNER},
}
var state: Dictionary = initial_state()
var sale_protected: Callable
var armor_burden: Callable
var _trade: RefCounted
var _trade_context: Callable
var _can_switch: Callable

func configure(trade: RefCounted, context: Callable, can_switch: Callable) -> void:
	_trade = trade
	_trade_context = context
	_can_switch = can_switch

static func initial_state(legacy := false, equipped_family: StringName = &"sword") -> Dictionary:
	var owners := {}
	for id in GENESIS:
		if not legacy and id in [&"legacy_axe", &"legacy_bow"]:
			continue
		owners[id] = GENESIS[id].owner
	var equipped: StringName = {&"sword": &"starter_sword", &"axe": &"legacy_axe", &"bow": &"legacy_bow"}.get(equipped_family, &"starter_sword")
	return {"version": 5, "legacy": legacy, "owners": owners, "equipped": equipped}

# Called only after the previous exact roster has passed validation.
# An old save gains a sealed finite chest, never an item in the player's bag.
static func upgrade_save(data: Dictionary) -> Dictionary:
	var result := data.duplicate(true)
	if result.version == 1:
		result.version = 2
		result.owners[CAVE_BLADE] = CAVE_OWNER
	if result.version == 2:
		result.version = 3
		result.owners[MINE_AXE] = CAVE_OWNER
	if result.version == 3:
		result.version = 4
		result.owners[SECRET_DAGGER] = CAVE_OWNER
	if result.version == 4:
		result.version = 5
		result.owners[WIND_SPEAR] = WIND_OWNER
	return result

func cave_chest_opened() -> bool:
	return state.owners.get(CAVE_BLADE) != CAVE_OWNER

# World interaction checks reach, line of sight and the archer first.
# Custody itself is an atomic one-way transfer, not a renewable drop.
func claim_cave_blade() -> bool:
	if state.owners.get(CAVE_BLADE) != CAVE_OWNER: return false
	state.owners[CAVE_BLADE] = &"player"
	changed.emit()
	return true

func mine_cache_opened() -> bool:
	return state.owners.get(MINE_AXE) != CAVE_OWNER

func claim_mine_axe() -> bool:
	if state.owners.get(MINE_AXE) != CAVE_OWNER: return false
	state.owners[MINE_AXE] = &"player"
	changed.emit()
	return true

func secret_chest_opened() -> bool:
	return state.owners.get(SECRET_DAGGER) != CAVE_OWNER

func claim_secret_dagger() -> bool:
	if state.owners.get(SECRET_DAGGER) != CAVE_OWNER: return false
	state.owners[SECRET_DAGGER] = &"player"
	changed.emit()
	return true

func wind_cache_opened() -> bool:
	return state.owners.get(WIND_SPEAR) != WIND_OWNER

func claim_wind_spear() -> bool:
	if state.owners.get(WIND_SPEAR) != WIND_OWNER: return false
	state.owners[WIND_SPEAR] = &"player"
	changed.emit()
	return true

func attach_legacy(family: StringName) -> void:
	state = initial_state(true, family)

# Explicit developer grant only: transfer ordinary existing stock, never
# create identities, spend copper, claim rare chests or reset mastery.
# Repeating the action adds only missing families.
func grant_test_weapons() -> int:
	var granted:=0
	for family in Weapons.IDS:
		if preferred_item(family)!=&"": continue
		for id in GENESIS:
			if family_of(id)!=family or id in [CAVE_BLADE,MINE_AXE,SECRET_DAGGER,WIND_SPEAR] or state.owners.get(id) not in [&"oak",&"willow"]: continue
			state.owners[id]=&"player"
			if state.equipped==&"": state.equipped=id
			granted+=1
			break
	if granted>0: changed.emit()
	return granted

func owned_items() -> Array:
	return items_for(&"player")

func items_for(owner: StringName) -> Array:
	var result := []
	for id in state.owners:
		if state.owners[id] == owner:
			result.append(id)
	return result

static func family_of(id: StringName) -> StringName:
	return Weapons.CATALOG[GENESIS[id].definition].family if GENESIS.has(id) else &""

func equipped_load() -> int:
	return load_with_weapon(state.equipped)

func load_with_weapon(id: StringName, armor_override := -1) -> int:
	var base := Weapons.definition_load(GENESIS[id].definition) if GENESIS.has(id) else 0
	var worn := armor_override
	if worn < 0: worn = int(armor_burden.call()) if armor_burden.is_valid() else 0
	return clampi(base + worn, 0, 2)

func equipped_family() -> StringName:
	return family_of(state.equipped)

func preferred_item(family: StringName) -> StringName:
	if equipped_family() == family and state.equipped != &"":
		return state.equipped
	for id in owned_items():
		if family_of(id) == family:
			return id
	return &""

static func base_profile(id: StringName) -> Dictionary:
	return Weapons.definition_profile(GENESIS[id].definition) if GENESIS.has(id) else {}

func equip(id: StringName) -> bool:
	last_error = equip_reason(id)
	if last_error != &"": return _deny(last_error)
	if id in Weapons.IDS:
		id = preferred_item(id)
	if id == &"" or state.owners.get(id) != &"player":
		return false
	if id == state.equipped:
		return true
	if not can_switch():
		return false
	state.equipped = id
	changed.emit()
	return true

func can_switch() -> bool:
	return not _can_switch.is_valid() or _can_switch.call()

func market_available(village: StringName) -> bool:
	return market_reason(village) == &""

func market_reason(village: StringName) -> StringName:
	if _trade == null or village not in [&"oak", &"willow"]: return &"invalid"
	if context_reason.is_valid(): return context_reason.call(village)
	return &"" if _trade_context.is_valid() and _trade_context.call(village) else &"too_far"

func equip_reason(id: StringName) -> StringName:
	if id in Weapons.IDS: id = preferred_item(id)
	if id == &"" or state.owners.get(id) != &"player": return &"not_owned"
	if not can_switch(): return &"busy"
	return &""

func buy_reason(id: StringName, village: StringName) -> StringName:
	var context := market_reason(village)
	if context != &"": return context
	if state.owners.get(id) != village: return &"stock"
	if _trade.player[&"copper"] < Weapons.CATALOG[GENESIS[id].definition].buy: return &"funds"
	return &""

func sell_reason(id: StringName, village: StringName) -> StringName:
	var context := market_reason(village)
	if context != &"": return context
	if state.owners.get(id) != &"player": return &"not_owned"
	if sale_protected.is_valid() and sale_protected.call(id): return &"protected_item"
	if id == state.equipped and not can_switch(): return &"busy"
	if _trade.villages[village].merchant_copper < Weapons.CATALOG[GENESIS[id].definition].sell: return &"merchant_funds"
	return &""

func buy(id: StringName, village: StringName) -> bool:
	last_error = buy_reason(id, village)
	if last_error != &"": return _deny(last_error)
	if not market_available(village) or state.owners.get(id) != village:
		return false
	var price: int = Weapons.CATALOG[GENESIS[id].definition].buy
	if _trade.player[&"copper"] < price:
		return false
	# All rejection paths precede this single main-thread ownership/cash transfer.
	state.owners[id] = &"player"
	_trade.player[&"copper"] -= price
	_trade.villages[village].merchant_copper += price
	transaction.emit(village, &"weapon_buy", id, price)
	changed.emit()
	_trade.changed.emit()
	return true

func sell(id: StringName, village: StringName) -> bool:
	last_error = sell_reason(id, village)
	if last_error != &"": return _deny(last_error)
	if not market_available(village) or state.owners.get(id) != &"player" or (id == state.equipped and not can_switch()):
		return false
	var price: int = Weapons.CATALOG[GENESIS[id].definition].sell
	if _trade.villages[village].merchant_copper < price:
		return false
	state.owners[id] = village
	_trade.villages[village].merchant_copper -= price
	_trade.player[&"copper"] += price
	if state.equipped == id:
		var remaining := owned_items()
		state.equipped = remaining[0] if not remaining.is_empty() else &""
	transaction.emit(village, &"weapon_sell", id, price)
	changed.emit()
	_trade.changed.emit()
	return true

static func validate(data: Variant) -> bool:
	if not data is Dictionary or data.size() != 4 or data.get("version") not in [1,2,3,4,5] or not data.get("legacy") is bool \
		or not data.get("owners") is Dictionary or not data.get("equipped") is StringName:
		return false
	var initial := initial_state(data.legacy)
	if data.version == 1: initial.owners.erase(CAVE_BLADE)
	if data.version < 3: initial.owners.erase(MINE_AXE)
	if data.version < 4: initial.owners.erase(SECRET_DAGGER)
	if data.version < 5: initial.owners.erase(WIND_SPEAR)
	if data.owners.size() != initial.owners.size():
		return false
	for id in initial.owners:
		var allowed := [&"player", &"oak", &"willow"]
		if id in [CAVE_BLADE, MINE_AXE, SECRET_DAGGER]: allowed.append(CAVE_OWNER)
		if id == WIND_SPEAR: allowed.append(WIND_OWNER)
		if data.owners.get(id) not in allowed: return false
	return data.equipped == &"" or data.owners.get(data.equipped) == &"player"
