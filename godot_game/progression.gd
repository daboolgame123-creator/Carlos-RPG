extends RefCounted

signal changed
signal rejected(code: StringName)
var last_error: StringName = &""
var attribute_site_reason: Callable

func _deny(code: StringName) -> bool:
	last_error = code
	rejected.emit(code)
	return false

func attribute_reason(id: StringName) -> StringName:
	if id not in attribute_ids(): return &"invalid"
	if attribute_rank(id) >= ATTRIBUTE_LIMIT: return &"limit"
	if attribute_points() <= 0: return &"points"
	return attribute_site_reason.call() if attribute_site_reason.is_valid() else &""

func mastery_reason(id: StringName, upgrade: StringName) -> StringName:
	if id not in Weapons.IDS or upgrade not in UPGRADES: return &"invalid"
	if state.masteries[id].upgrades[upgrade] >= UPGRADE_LIMIT: return &"limit"
	return &"points" if mastery_points(id) <= 0 else &""

const HeroKit = preload("res://hero_kit.gd")
const Spells = preload("res://spell_cast.gd")
var hero: RefCounted
var journey: RefCounted
const Weapons = preload("res://weapons.gd")
const Armory = preload("res://armory.gd")
const Combat = preload("res://combat.gd")
const ATTRIBUTES := [&"strength", &"vitality", &"agility", &"endurance"]
const ATTRIBUTE_NAMES := {&"strength": "القوة", &"vitality": "الحيوية", &"agility": "الرشاقة", &"endurance": "التحمل", &"intellect": "الذكاء"}
const INTELLECT := &"intellect"
const UPGRADES := [&"damage", &"handling"]
const KILL_XP := {&"slime": 40, &"wolf": 60, &"goblin": 70, &"goblin_veteran": 120, &"bear": 100, &"archer": 60, &"armored": 120, &"guardian": 180}
const ATTRIBUTE_LIMIT := 5
const UPGRADE_LIMIT := 3
const MELEE_DAMAGE_PER_RANK := 0.5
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

static func upgrade_save(data: Dictionary, threats: Array = []) -> Dictionary:
	var result := data.duplicate(true)
	if result.version == 1:
		result.version = 2
		for id in [&"spear", &"dagger"]:
			result.masteries[id] = {"xp": 0, "upgrades": {&"damage": 0, &"handling": 0}}
			for encounter in result.encounters.values():
				encounter.weapons[id] = 0
	if not threats.is_empty() and result.version < 3:
		result.version = 3
		result.archived_xp = 0
		result.archived_damage = {}
		for id in Weapons.IDS: result.archived_damage[id] = 0
		for threat in threats:
			if result.encounters.has(threat.id):
				result.encounters[threat.id].cycle = 0
			else:
				result.encounters[threat.id] = _encounter(0, -1)
	return result

func enable_lifecycle(threats: Array) -> void:
	state = upgrade_save(state, threats)

static func _encounter(hp: int, generation: int) -> Dictionary:
	var damage := {}
	for id in Weapons.IDS: damage[id] = 0
	return {"baseline": hp, "remaining": hp, "player_damage": 0, "weapons": damage, "settled": hp == 0, "cycle": generation}

func restart_encounter(threat: Dictionary, generation: int) -> void:
	var previous: Dictionary = state.encounters[threat.id]
	assert(previous.settled and generation == previous.cycle + 1)
	if not uses_souls(): state.archived_xp += reward(threat, previous.player_damage)
	for id in Weapons.IDS: state.archived_damage[id] += previous.weapons[id]
	state.encounters[threat.id] = _encounter(threat.hp, generation)
	changed.emit()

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
		if not uses_souls(): state.total_xp += reward(threat, encounter.player_damage)
	changed.emit()

static func reward(threat: Dictionary, contribution: int) -> int:
	# Integer shares sum to at most the monster's reward; overkill is excluded.
	return int(KILL_XP[threat.kind] * contribution / int(_max_health(threat.kind)))

static func _max_health(kind: StringName) -> int:
	return Combat.SPECIES[kind].hp

static func track(total: int, mastery := false) -> Dictionary:
	var base := MASTERY_BASE if mastery else CHARACTER_BASE
	var step := MASTERY_STEP if mastery else CHARACTER_STEP
	var k := maxi(0, floori((-(2.0 * base - step) + sqrt(pow(2.0 * base - step, 2) + 8.0 * step * total)) / (2.0 * step)))
	var used := k * base + int(step * k * (k - 1) / 2)
	while used > total:
		k -= 1
		used = k * base + int(step * k * (k - 1) / 2)
	while total - used >= base + k * step:
		used += base + k * step
		k += 1
	var needed := base + k * step
	return {"level": k + 1, "xp": total - used, "needed": needed}

func uses_souls() -> bool:
	return adventure_enabled() and journey != null

func character_track() -> Dictionary:
	if uses_souls(): return {"level": journey.level()}
	return track(state.total_xp + (HeroKit.reward_xp(hero.state) if adventure_enabled() else 0))

func adventure_enabled() -> bool:
	return hero != null and hero.enabled

func attribute_ids() -> Array:
	return ATTRIBUTES + [INTELLECT] if adventure_enabled() else ATTRIBUTES

func attribute_rank(id: StringName) -> int:
	return hero.state.intellect if id == INTELLECT and adventure_enabled() else state.attributes.get(id,0)

func mastery_track(id: StringName) -> Dictionary:
	return track(state.masteries[id].xp, true)

func attribute_points() -> int:
	return (character_track().level - 1) * 2 - _sum(state.attributes) - attribute_rank(INTELLECT)

func remaining_attribute_ranks() -> int:
	return attribute_ids().size() * ATTRIBUTE_LIMIT - _sum(state.attributes) - attribute_rank(INTELLECT)

func mastery_points(id: StringName) -> int:
	return mastery_track(id).level - 1 - _sum(state.masteries[id].upgrades)

func spend_attribute(id: StringName) -> bool:
	last_error = attribute_reason(id)
	if last_error != &"": return _deny(last_error)
	if id == INTELLECT: hero.state.intellect += 1
	else: state.attributes[id] += 1
	changed.emit()
	return true

func spend_mastery(id: StringName, upgrade: StringName) -> bool:
	last_error = mastery_reason(id, upgrade)
	if last_error != &"": return _deny(last_error)
	state.masteries[id].upgrades[upgrade] += 1
	changed.emit()
	return true

static func health_at(vitality: int) -> int:
	return 8 + vitality * 2

func max_health() -> int:
	return health_at(attribute_rank(&"vitality"))

static func movement_at(agility: int, sprint: bool) -> float:
	return 180.0 + agility * 4.0 if sprint else 108.0 + agility * 3.0

func walk_speed() -> float:
	return movement_at(attribute_rank(&"agility"), false)

func run_speed() -> float:
	return movement_at(attribute_rank(&"agility"), true)

func weapon_profile(id: StringName) -> Dictionary:
	return preview_profile(state, id, _base_profile(id))

func _base_profile(id: StringName) -> Dictionary:
	if armory != null:
		var item: StringName = armory.preferred_item(id)
		if item != &"":
			return armory.base_profile(item)
	return Weapons.DATA[id]

func item_profile(item: StringName) -> Dictionary:
	var base := Armory.base_profile(item)
	return preview_profile(state, base.family, base, item)

func preview_profile(data: Dictionary, id: StringName, base: Dictionary = {}, item: StringName = &"") -> Dictionary:
	var identity := item
	if identity == &"" and armory != null: identity = armory.preferred_item(id)
	var ranked: bool = adventure_enabled() and hero.state.weapon_ranks.has(identity)
	return profile_for(data,id,base,adventure_enabled(),ranked)

static func profile_for(data: Dictionary, id: StringName, base: Dictionary = {}, adventure := false, ranked := false) -> Dictionary:
	var result: Dictionary = (Weapons.DATA[id] if base.is_empty() else base).duplicate()
	var ranks: Dictionary = data.masteries[id].upgrades
	# Both earned ranks retain their value; the previous +1 per rank
	# doubled/tripled early melee damage. Bow has no strength stacking and
	# retains its existing projectile/save contract until its own pass.
	var mastery_damage: int=ranks[&"damage"]
	var bonus: float=float(mastery_damage) if id==&"bow" else (float(mastery_damage)+float(data.attributes[&"strength"]))*MELEE_DAMAGE_PER_RANK
	if adventure:
		var attr: Dictionary=data.attributes
		if id==&"axe": bonus+=0.25*attr[&"strength"]
		if id in [&"dagger",&"bow",&"spear"]:
			result.cooldown *= 1.0-0.025*attr[&"agility"]
		if ranked:
			if id==&"bow": result.cooldown *= 0.92
			else: bonus+=0.5
	result.damage_rating=float(result.damage)+bonus
	result.damage=Weapons.hit_damage(result)
	result.range *= 1.0 + 0.01 * data.attributes[&"agility"] + 0.02 * ranks[&"handling"]
	result.cooldown *= (1.0 - 0.03 * data.attributes[&"endurance"]) * (1.0 - 0.05 * ranks[&"handling"])
	if result.windup > 0:
		result.windup *= 1.0 - 0.05 * ranks[&"handling"]
	return result

func attribute_preview(id: StringName) -> String:
	if id not in attribute_ids(): return ""
	var rank := attribute_rank(id)
	if rank >= ATTRIBUTE_LIMIT: return "بلغت الخاصية حدها الحالي."
	if id == &"vitality":
		return "الصحة القصوى من %d إلى %d. تبقى صحتك الحالية." % [max_health(), health_at(rank + 1)]
	if id == INTELLECT:
		var next_hero: Dictionary = hero.state.duplicate()
		next_hero.intellect += 1
		var mana := HeroKit.caps(hero.state, state.attributes).y
		var next_mana := HeroKit.caps(next_hero, state.attributes).y
		var power := HeroKit.spell_power(rank)
		var next_power := HeroKit.spell_power(rank + 1)
		var spark: int = Spells.DATA.spark.damage.magic + Spells.DATA.spark.damage.fire
		var mend: int = Spells.DATA.mend.heal
		return "المانا %d إلى %d · ضرر الشرارة %d إلى %d · شفاء الترميم %d إلى %d" % [
			mana, next_mana, spark + power, spark + next_power, mend + power, mend + next_power]

	var family: StringName = armory.equipped_family() if armory != null else &""
	if family == &"": family = &"sword"
	var current := weapon_profile(family)
	var next := state.duplicate(true)
	next.attributes[id] += 1
	var improved := preview_profile(next, family, _base_profile(family))
	match id:
		&"strength":
			return "%s · ضرر أول ضربة %d إلى %d · قيمة الضرر %.2f إلى %.2f" % [
				current.title, current.damage, improved.damage, current.damage_rating, improved.damage_rating]
		&"agility":
			return "مشي %.0f إلى %.0f · جري %.0f إلى %.0f · مدى %s %.1f إلى %.1f" % [
				walk_speed(), movement_at(rank + 1, false), run_speed(), movement_at(rank + 1, true),
				current.title, current.range, improved.range]
		&"endurance":
			var period := "فترة أساس السلاح %.3f إلى %.3f ث" % [current.cooldown, improved.cooldown]
			if not adventure_enabled() or armory == null: return period
			var stamina := HeroKit.caps(hero.state, state.attributes).x
			var next_stamina := HeroKit.caps(hero.state, next.attributes).x
			var load: int = armory.equipped_load()
			var next_load: int = armory.load_with_weapon(armory.state.equipped, HeroKit.armor_burden(hero.state, rank + 1))
			return "التحمل %d إلى %d · حمل التجهيز %d إلى %d\n%s" % [stamina, next_stamina, load, next_load, period]
	return ""

func mastery_preview(id: StringName, upgrade: StringName) -> String:
	var current := weapon_profile(id)
	var next := state.duplicate(true)
	next.masteries[id].upgrades[upgrade] += 1
	var improved := preview_profile(next, id, _base_profile(id))
	if upgrade == &"damage":
		return "قيمة الضرر %.1f ← %.1f · عادي %d ← %d" % [current.damage_rating,improved.damage_rating,current.damage,improved.damage]
	return "الفترة %.3f ← %.3fث · المدى %.1f ← %.1f" % [current.cooldown, improved.cooldown, current.range, improved.range]

static func valid_name(value: Variant) -> bool:
	if not value is String or value.strip_edges() != value or value.is_empty() or value.length() > 24:
		return false
	for index in value.length():
		var code: int = value.unicode_at(index)
		if code < 32 or code == 127 or (code >= 0x202a and code <= 0x202e) or (code >= 0x2066 and code <= 0x2069):
			return false
	return true

static func validate(data: Variant, threats: Array, bonus_xp := 0, intellect := 0, soul_level := 0) -> bool:
	if not data is Dictionary: return false
	var recurrent: bool = data.get("version") == 3
	if not _shape(data, ["version", "name", "total_xp", "attributes", "masteries", "encounters"] + (["archived_xp", "archived_damage"] if recurrent else [])) \
		or data.version not in [1, 2, 3] or not valid_name(data.name) or not _int(data.total_xp, 1000000000) \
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
	if recurrent:
		if not _int(data.archived_xp, 1000000000) or not _ranks(data.archived_damage, Weapons.IDS, 100000000) \
			or (soul_level == 0 and data.archived_xp != _sum(data.archived_damage) * 10): return false
		earned = data.archived_xp
		weapon_damage = data.archived_damage.duplicate()
	for threat in threats:
		if not data.encounters.has(threat.id):
			return false
		var encounter: Variant = data.encounters[threat.id]
		if not _shape(encounter, ["baseline", "remaining", "player_damage", "weapons", "settled"] + (["cycle"] if recurrent else [])) \
			or not _int(encounter.baseline, _max_health(threat.kind)) or not _int(encounter.remaining, encounter.baseline) \
			or encounter.remaining != threat.hp or not _int(encounter.player_damage, encounter.baseline - encounter.remaining) \
			or not _ranks(encounter.weapons, families, encounter.player_damage) \
			or _sum(encounter.weapons) != encounter.player_damage or not encounter.settled is bool \
			or encounter.settled != (threat.hp == 0):
			return false
		if recurrent and (typeof(encounter.cycle) != TYPE_INT or encounter.cycle < -1 or encounter.cycle > 100000): return false
		if encounter.settled and soul_level == 0:
			earned += reward(threat, encounter.player_damage)
		for id in families:
			weapon_damage[id] += encounter.weapons[id]
	if soul_level == 0 and earned != data.total_xp: return false
	var level: int = soul_level if soul_level > 0 else track(earned + bonus_xp).level
	if _sum(data.attributes) + intellect > (level - 1) * 2: return false
	for id in families:
		var mastery: Variant = data.masteries[id]
		if not _shape(mastery, ["xp", "upgrades"]) or not _int(mastery.xp, 1000000000) \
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
