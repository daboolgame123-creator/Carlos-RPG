extends RefCounted
## Legacy weapons and material stacks remain authoritative in Armory/Trade.
## This layer owns only new adventure finds and cross-inventory preferences.
const HeroKit = preload("res://hero_kit.gd")
const Armory = preload("res://armory.gd")
const CATEGORIES := [&"weapons", &"equipment", &"consumables", &"materials", &"collectibles", &"quests"]
const LABELS := ["الأسلحة", "المعدات", "المستهلكات", "المواد", "المقتنيات", "أغراض المهام"]
const TRADE := {
	&"bread": [&"consumables", "خبز"], &"gel": [&"consumables", "هلام"],
	&"iron_ore": [&"materials", "خام الحديد"], &"grain": [&"materials", "قمح"],
	&"wood": [&"materials", "خشب"], &"hide": [&"materials", "جلد"],
	&"tools": [&"equipment", "أدوات العمل"], &"seed": [&"materials", "بذور"], &"water": [&"materials", "ماء"]
}
const WestLayout = preload("res://world/central_west_layout.gd")
const FINDS := {
	WestLayout.TALLY: [&"collectibles", WestLayout.TALLY_NAME],
	&"spring_pearl": [&"collectibles", "لؤلؤة نبع الغابة"],
	&"river_votive": [&"collectibles", "وشاح الرحّال"],
	&"traveler_rubbing": [&"quests", "نسخة نقش الرحّال"],
	&"wolf_fang": [&"materials", "ناب ذئب"]
}
const UNIQUE := [&"spring_pearl", &"traveler_rubbing", &"river_votive", WestLayout.TALLY]
var state: Dictionary = initial()

static func initial() -> Dictionary: return {"v": 1, "finds": {}, "favorites": {}}
func content() -> bool: return not state.finds.is_empty() or not state.favorites.is_empty()
func capture() -> Dictionary: return state.duplicate(true)

static func valid(data: Variant, legacy := false) -> bool:
	if not data is Dictionary or data.size() != 3 or data.get("v") != 1: return false
	var finds: Variant = data.get("finds")
	var favorites: Variant = data.get("favorites")
	if not finds is Dictionary or not favorites is Dictionary: return false
	if finds.size() > FINDS.size() or favorites.size() > FINDS.size() + TRADE.size() + Armory.GENESIS.size() + HeroKit.GEAR.size() + (HeroKit.RETIRED_SLOTS.size() if legacy else 0): return false
	for id in finds:
		var amount: Variant = finds[id]
		if not FINDS.has(id) or not amount is int or amount < 1 or (id in UNIQUE and amount != 1): return false
	for id in favorites:
		if not (known(id) or (legacy and HeroKit.RETIRED_SLOTS.has(id))) or favorites[id] != true or not favorites[id] is bool: return false
	return true

static func known(id: Variant) -> bool:
	return Armory.GENESIS.has(id) or TRADE.has(id) or FINDS.has(id) or HeroKit.GEAR.has(id)

func mark(id: StringName) -> bool:
	if not known(id): return false
	if state.favorites.has(id): state.favorites.erase(id)
	else: state.favorites[id] = true
	return true

func protected_from_sale(id: StringName) -> bool:
	return state.favorites.has(id) or (FINDS.has(id) and FINDS[id][0] == &"quests")

func _award(id: StringName) -> bool:
	if not FINDS.has(id) or (id in UNIQUE and state.finds.has(id)): return false
	state.finds[id] = int(state.finds.get(id, 0)) + 1
	return true

func record_inscription() -> bool: return _award(&"traveler_rubbing")
func record_river_votive() -> bool: return _award(&"river_votive")
func record_west_tally() -> bool: return _award(WestLayout.TALLY)

# Both the view and the transfer read the same deterministic life and unique flag.
func corpse_find(id: StringName, kind: StringName, region: StringName, generation: int) -> StringName:
	if generation < 0 or region != &"forest": return &""
	if id == &"slime_spring" and kind == &"slime" and not state.finds.has(&"spring_pearl"):
		return &"spring_pearl"
	if kind == &"wolf" and ("%s:%d" % [id, generation]).sha256_buffer()[0] < 128:
		return &"wolf_fang"
	return &""

func record_corpse(id: StringName, kind: StringName, region: StringName, generation: int) -> StringName:
	var find := corpse_find(id, kind, region, generation)
	return find if find != &"" and _award(find) else &""

func rows(category: StringName, armory: RefCounted, player: Dictionary, favorite_first := true) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if category == &"weapons":
		for id in armory.owned_items():
			result.append({"id": id, "label": Armory.base_profile(id).title, "count": 1, "favorite": state.favorites.has(id)})
	else:
		for table in [TRADE, FINDS]:
			for id in table:
				var definition: Array = table[id]
				var amount: int = player.get(id, 0) if table == TRADE else state.finds.get(id, 0)
				if amount > 0 and category == definition[0]:
					result.append({"id": id, "label": definition[1], "count": amount, "favorite": state.favorites.has(id)})
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if favorite_first and a.favorite != b.favorite: return a.favorite
		if a.label != b.label: return a.label < b.label
		return String(a.id) < String(b.id))
	return result
