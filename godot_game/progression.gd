extends RefCounted

signal changed

const Weapons = preload("res://weapons.gd")
const Combat = preload("res://combat.gd")
const ATTRIBUTES := [&"strength", &"vitality", &"agility", &"endurance"]
const ATTRIBUTE_NAMES := {&"strength": "القوة", &"vitality": "الحيوية", &"agility": "الرشاقة", &"endurance": "التحمل"}
const UPGRADES := [&"damage", &"handling"]
const KILL_XP := {&"slime": 40, &"wolf": 60, &"goblin": 70, &"bear": 100}
const ATTRIBUTE_LIMIT := 5
const UPGRADE_LIMIT := 3
const XP_PER_DAMAGE := 10
const CHARACTER_BASE := 100
const CHARACTER_STEP := 50
const MASTERY_BASE := 30
const MASTERY_STEP := 20

var state: Dictionary = {}
var armory: RefCounted

func initialize(threats: Array, character_name := "كارلوس") -> void:
	state = initial_state(threats, character_name)
	changed.emit()

static func initial_state(threats: Array, character_name := "كارلوس") -> Dictionary:
	var data := {"version": 2, "name": character_name, "total_xp": 0, "attributes": {}, "masteries": {}, "encounters": {}}
	for id in ATTRIBUTES:
		data.attributes[id] = 0
	for id in Weapons.IDS:
		data.masteries[id] = {"xp": 0, "upgrades": {&"damage": 0, &"handling": 0}}
	for threat in threats:
		# Attach at the current health. Earlier damage/deaths never earn retroactive XP.
		var damage := {}
		for id in Weapons.IDS:
			damage[id] = 0
		data.encounters[threat.id] = {"baseline": threat.hp, "remaining": threat.hp,
			"player_damage": 0, "weapons": damage, "settled": threat.hp == 0}
	return data

static func upgrade_save(data: Dictionary) -> Dictionary:
	var result := data.duplicate(true)
	if result.version == 1:
		result.version = 2
		for id in [&"spear", &"dagger"]:
			result.masteries[id] = {"xp": 0, "upgrades": {&"damage": 0, &"handling": 0}}
			for encounter in result.encounters.values():
				encounter.weapons[id] = 0
	return result

func record_damage(threat: Dictionary, before: int, after: int, weapon: StringName) -> void:
	if not state.encounters.has(threat.id) or before <= after or after < 0:
		return
	var encounter: Dictionary = state.encounters[threat.id]
	if encounter.settled or encounter.remaining != before:
		return
	var actual := before - after
	encounter.remaining = after
	if weapon in Weapons.IDS:
		encounter.player_damage += actual
		encounter.weapons[weapon] += actual
		state.masteries[weapon].xp += actual * XP_PER_DAMAGE
	if after == 0:
		encounter.settled = true
		state.total_xp += reward(threat, encounter.player_damage)
	changed.emit()

static func reward(threat: Dictionary, contribution: int) -> int:
	# Integer shares sum to at most the monster's reward; overkill is excluded.
	return int(KILL_XP[threat.kind] * contribution / int(_max_health(threat.kind)))

static func _max_health(kind: StringName) -> int:
	return Combat.SPECIES[kind].hp

static func track(total: int, mastery := false) -> Dictionary:
	var level := 1
	var remaining := total
	var needed := MASTERY_BASE if mastery else CHARACTER_BASE
	var step := MASTERY_STEP if mastery else CHARACTER_STEP
	while remaining >= needed:
		remaining -= needed
		level += 1
		needed += step
	return {"level": level, "xp": remaining, "needed": needed}

func character_track() -> Dictionary:
	return track(state.total_xp)

func mastery_track(id: StringName) -> Dictionary:
	return track(state.masteries[id].xp, true)

func attribute_points() -> int:
	return (character_track().level - 1) * 2 - _sum(state.attributes)

func mastery_points(id: StringName) -> int:
	return mastery_track(id).level - 1 - _sum(state.masteries[id].upgrades)

func spend_attribute(id: StringName) -> bool:
	if id not in ATTRIBUTES or attribute_points() <= 0 or state.attributes[id] >= ATTRIBUTE_LIMIT:
		return false
	state.attributes[id] += 1
	changed.emit()
	return true

func spend_mastery(id: StringName, upgrade: StringName) -> bool:
	if id not in Weapons.IDS or upgrade not in UPGRADES or mastery_points(id) <= 0 \
		or state.masteries[id].upgrades[upgrade] >= UPGRADE_LIMIT:
		return false
	state.masteries[id].upgrades[upgrade] += 1
	changed.emit()
	return true

func max_health() -> int:
	return 8 + state.attributes[&"vitality"] * 2

func walk_speed() -> float:
	return 108.0 + state.attributes[&"agility"] * 3.0

func run_speed() -> float:
	return 180.0 + state.attributes[&"agility"] * 4.0

func weapon_profile(id: StringName) -> Dictionary:
	return profile_for(state, id, _base_profile(id))

func _base_profile(id: StringName) -> Dictionary:
	if armory != null:
		var item: StringName = armory.preferred_item(id)
		if item != &"":
			return armory.base_profile(item)
	return Weapons.DATA[id]

static func profile_for(data: Dictionary, id: StringName, base: Dictionary = {}) -> Dictionary:
	var result: Dictionary = (Weapons.DATA[id] if base.is_empty() else base).duplicate()
	var ranks: Dictionary = data.masteries[id].upgrades
	result.damage += ranks[&"damage"] + (data.attributes[&"strength"] if id != &"bow" else 0)
	result.range *= 1.0 + 0.01 * data.attributes[&"agility"] + 0.02 * ranks[&"handling"]
	result.cooldown *= (1.0 - 0.03 * data.attributes[&"endurance"]) * (1.0 - 0.05 * ranks[&"handling"])
	if result.windup > 0:
		result.windup *= 1.0 - 0.05 * ranks[&"handling"]
	return result

func attribute_preview(id: StringName) -> String:
	var rank: int = state.attributes[id]
	match id:
		&"strength": return "ضرر قريب إضافي %d ← %d" % [rank, rank + 1]
		&"vitality": return "الصحة القصوى %d ← %d (دون علاج)" % [max_health(), max_health() + 2]
		&"agility": return "مشي %.0f ← %.0f · جري %.0f ← %.0f · مدى +1%%" % [walk_speed(), walk_speed() + 3, run_speed(), run_speed() + 4]
		&"endurance": return "تقليل فترة الهجوم %d%% ← %d%%" % [rank * 3, (rank + 1) * 3]
	return ""

func mastery_preview(id: StringName, upgrade: StringName) -> String:
	var current := weapon_profile(id)
	var next := state.duplicate(true)
	next.masteries[id].upgrades[upgrade] += 1
	var improved := profile_for(next, id, _base_profile(id))
	if upgrade == &"damage":
		return "الضرر %d ← %d" % [current.damage, improved.damage]
	return "الفترة %.3f ← %.3fث · المدى %.1f ← %.1f" % [current.cooldown, improved.cooldown, current.range, improved.range]

static func valid_name(value: Variant) -> bool:
	if not value is String or value.strip_edges() != value or value.is_empty() or value.length() > 24:
		return false
	for index in value.length():
		var code: int = value.unicode_at(index)
		if code < 32 or code == 127 or (code >= 0x202a and code <= 0x202e) or (code >= 0x2066 and code <= 0x2069):
			return false
	return true

static func validate(data: Variant, threats: Array) -> bool:
	if not _shape(data, ["version", "name", "total_xp", "attributes", "masteries", "encounters"]) \
		or data.version not in [1, 2] or not valid_name(data.name) or not _int(data.total_xp, 10000) \
		or not _ranks(data.attributes, ATTRIBUTES, ATTRIBUTE_LIMIT) \
		or not data.encounters is Dictionary or data.encounters.size() != threats.size():
		return false
	var families: Array = Weapons.LEGACY_IDS if data.version == 1 else Weapons.IDS
	if not _shape(data.masteries, families):
		return false
	var earned := 0
	var weapon_damage := {}
	for id in families:
		weapon_damage[id] = 0
	for threat in threats:
		if not data.encounters.has(threat.id):
			return false
		var encounter: Variant = data.encounters[threat.id]
		if not _shape(encounter, ["baseline", "remaining", "player_damage", "weapons", "settled"]) \
			or not _int(encounter.baseline, _max_health(threat.kind)) or not _int(encounter.remaining, encounter.baseline) \
			or encounter.remaining != threat.hp or not _int(encounter.player_damage, encounter.baseline - encounter.remaining) \
			or not _ranks(encounter.weapons, families, encounter.player_damage) \
			or _sum(encounter.weapons) != encounter.player_damage or not encounter.settled is bool \
			or encounter.settled != (threat.hp == 0):
			return false
		if encounter.settled:
			earned += reward(threat, encounter.player_damage)
		for id in families:
			weapon_damage[id] += encounter.weapons[id]
	if earned != data.total_xp or _sum(data.attributes) > (track(earned).level - 1) * 2:
		return false
	for id in families:
		var mastery: Variant = data.masteries[id]
		if not _shape(mastery, ["xp", "upgrades"]) or not _int(mastery.xp, 10000) \
			or mastery.xp != weapon_damage[id] * XP_PER_DAMAGE or not _ranks(mastery.upgrades, UPGRADES, UPGRADE_LIMIT) \
			or _sum(mastery.upgrades) > track(mastery.xp, true).level - 1:
			return false
	return true

static func _sum(values: Dictionary) -> int:
	var result := 0
	for amount in values.values():
		result += amount
	return result

static func _int(value: Variant, maximum: int) -> bool:
	return typeof(value) == TYPE_INT and value >= 0 and value <= maximum

static func _ranks(value: Variant, keys: Array, maximum: int) -> bool:
	if not _shape(value, keys):
		return false
	for key in keys:
		if not _int(value[key], maximum):
			return false
	return true

static func _shape(value: Variant, keys: Array) -> bool:
	if not value is Dictionary or value.size() != keys.size():
		return false
	for key in keys:
		if not value.has(key):
			return false
	return true
