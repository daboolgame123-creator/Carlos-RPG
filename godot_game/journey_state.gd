extends RefCounted

const POINTS := {
	&"oak": {"position": Vector2(306, 306), "label": "موقد عين السنديان"},
	&"willow": {"position": Vector2(2096, -270), "label": "موقد مرج الصفصاف"}
}
const SOURCES := {&"spring_pearl": 4, &"guardian": 6}
const SOURCE_THREATS := {&"spring_pearl": &"slime_spring", &"guardian": &"cave_guardian"}
const LEGACY_PURCHASE := 4
# Trial economy for the existing slice. Persisted values are tied to rules 06.
const SOULS := {&"slime": 30, &"wolf": 45, &"goblin": 55, &"goblin_veteran": 90,
	&"bear": 80, &"archer": 50, &"armored": 95, &"guardian": 145}
const BASE_COST := 80
const COST_STEP := 40
const MAX_LEVEL := 100000
const MAX_BALANCE := 1000000000

var state := initial()

static func initial() -> Dictionary:
	var result := legacy_initial()
	result.merge({"v": 2, "start_level": 1, "purchases": 0, "credit_xp": 0, "credit_needed": 100,
		"legacy_bonus": 0, "archived_souls": 0, "kills": {}, "legacy_pending": {}}, true)
	return result

static func legacy_initial() -> Dictionary:
	return {"v": 1, "last": &"oak", "visited": {}, "sources": {}, "essence": 0,
		"lost": 0, "spent": 0, "drop": {}}

static func migrate(old: Dictionary, track: Dictionary, bonus: int, growth: Dictionary,
		threats: Array, lives: Dictionary) -> Dictionary:
	var result := initial()
	result.merge(old.duplicate(true), true)
	result.v = 2
	result.start_level = track.level
	result.credit_xp = track.xp
	result.credit_needed = track.needed
	result.legacy_bonus = bonus
	for threat in threats:
		var id: StringName = threat.id
		var generation: int = lives.get(id, {}).get("generation", 0)
		if generation < 0: continue
		var damage: int = growth.get("encounters", {}).get(id, {}).get("player_damage", 0)
		if threat.hp > 0 and damage > 0:
			result.kills[id] = {"generation": generation, "damage": damage, "amount": -1}
		for source in SOURCE_THREATS:
			if id == SOURCE_THREATS[source] and threat.hp == 0 and threat.loot and not result.sources.has(source):
				result.legacy_pending[source] = generation
	return result

func claim_legacy(source: StringName, generation: int) -> bool:
	if not state.legacy_pending.has(source) or generation < state.legacy_pending[source]:
		return false
	state.legacy_pending.erase(source)
	state.sources[source] = true
	state.essence += SOURCES[source]
	return true

func begin_life(id: StringName, generation: int) -> void:
	var old: Dictionary = state.kills.get(id, {})
	if not old.is_empty() and old.generation < generation:
		state.archived_souls += maxi(0, old.amount)
		state.kills.erase(id)

func record_damage(id: StringName, kind: StringName, generation: int, max_hp: int,
		damage: int, from_player: bool, defeated: bool) -> int:
	if generation < 0 or damage <= 0 or not SOULS.has(kind): return 0
	var entry: Dictionary = state.kills.get(id, {})
	if entry.is_empty() and not (from_player or defeated): return 0
	if not entry.is_empty() and (entry.generation != generation or entry.amount >= 0): return 0
	if entry.is_empty():
		entry = {"generation": generation, "damage": 0, "amount": -1}
		state.kills[id] = entry
	if from_player: entry.damage = mini(max_hp, entry.damage + damage)
	if not defeated: return 0
	entry.amount = share(kind, entry.damage, max_hp)
	state.essence += entry.amount
	return entry.amount

static func share(kind: StringName, damage: int, max_hp: int) -> int:
	@warning_ignore("integer_division")
	return maxi(1, SOULS[kind] * damage / max_hp) if damage > 0 else 0

func level() -> int:
	return state.start_level + state.purchases

static func price(at_level: int) -> int:
	return BASE_COST + (at_level - 1) * COST_STEP

static func credit(data: Dictionary) -> int:
	var cost := price(data.start_level)
	@warning_ignore("integer_division")
	return mini(cost - 1, (cost * data.credit_xp + data.credit_needed - 1) / data.credit_needed)

func level_cost() -> int:
	return price(level()) - (credit(state) if state.purchases == 0 else 0)

func buy_level(expected_level: int, expected_cost: int) -> bool:
	var cost := level_cost()
	if level() != expected_level or level() >= MAX_LEVEL or cost != expected_cost or state.essence < cost:
		return false
	state.essence -= cost
	state.purchases += 1
	return true

func drop_at(position: Vector2) -> void:
	state.lost += state.drop.get("amount", 0)
	state.drop = {}
	if state.essence > 0:
		state.drop = {"point": position, "amount": state.essence}
		state.essence = 0

func take() -> bool:
	if state.drop.is_empty(): return false
	state.essence += state.drop.amount
	state.drop = {}
	return true

static func silver_gold(copper: int) -> String:
	@warning_ignore("integer_division")
	return "%d ذهب · %d فضة · %d نحاس" % [copper / 10000, (copper / 100) % 100, copper % 100]

static func _int(value: Variant, low: int, high: int) -> bool:
	return value is int and value >= low and value <= high

static func valid(data: Variant, modern := true, points := POINTS, starting_rest := &"oak") -> bool:
	if not data is Dictionary or data.size() != (16 if modern else 8) \
		or data.get("v") != (2 if modern else 1) or not points.has(data.get("last")): return false
	for key in ["visited", "sources", "drop"]:
		if not data.get(key) is Dictionary: return false
	for id in data.visited:
		if not points.has(id) or not data.visited[id] is bool or not data.visited[id]: return false
	if data.last != starting_rest and not data.visited.has(data.last): return false
	var issued := 0
	for id in data.sources:
		if not SOURCES.has(id) or not data.sources[id] is bool or not data.sources[id]: return false
		issued += SOURCES[id]
	var accounted := 0
	for key in ["essence", "lost", "spent"]:
		if not _int(data.get(key), 0, MAX_BALANCE): return false
		accounted += data[key]
	if data.spent not in [0, LEGACY_PURCHASE]: return false
	if not data.drop.is_empty():
		if data.drop.size() != 2 or not data.drop.get("point") is Vector2 or not data.drop.point.is_finite(): return false
		if not _int(data.drop.get("amount"), 1, MAX_BALANCE): return false
		accounted += data.drop.amount
	if not modern: return accounted == issued
	if not _int(data.get("start_level"), 1, MAX_LEVEL) or not _int(data.get("purchases"), 0, MAX_LEVEL - data.start_level) \
		or not _int(data.get("credit_needed"), 1, MAX_BALANCE) or not _int(data.get("credit_xp"), 0, data.credit_needed - 1) \
		or not _int(data.get("legacy_bonus"), 0, 210) or not _int(data.get("archived_souls"), 0, MAX_BALANCE) \
		or not data.get("kills") is Dictionary or not data.get("legacy_pending") is Dictionary: return false
	issued += data.archived_souls
	for entry in data.kills.values():
		if not entry is Dictionary or entry.size() != 3 or not _int(entry.get("generation"), 0, 100000) \
			or not _int(entry.get("damage"), 0, 100) or not _int(entry.get("amount"), -1, MAX_BALANCE): return false
		issued += maxi(0, entry.amount)
	if data.purchases > 0:
		@warning_ignore("integer_division")
		accounted += price(data.start_level) * data.purchases + COST_STEP * data.purchases * (data.purchases - 1) / 2 - credit(data)
	return issued == accounted
