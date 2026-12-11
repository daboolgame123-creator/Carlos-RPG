extends RefCounted

const LEGACY_IDS: Array[StringName] = [&"sword", &"axe", &"bow"]
const IDS: Array[StringName] = [&"sword", &"axe", &"bow", &"spear", &"dagger"]
const DATA := {
	&"sword": {"title": "سيف", "style": "ضربة قريبة وسريعة", "damage": 2,
		"range": 39.0, "cone": 0.15, "windup": 0.0, "animation": 0.24, "cooldown": 0.32},
	# Keep the historical family/item identifiers on disk. Player-facing
	# identity is now a hammer; ownership and mastery require no rewrite.
	&"axe": {"title": "مطرقة", "style": "ضربة ثقيلة ساحقة", "damage": 3,
		"range": 48.0, "cone": -0.10, "windup": 0.20, "animation": 0.40, "cooldown": 0.62},
	&"bow": {"title": "قوس", "style": "سهم يقطعه أول حاجز", "damage": 2,
		"range": 254.0, "speed": 340.0, "windup": 0.18, "animation": 0.28, "cooldown": 0.47},
	&"spear": {"title": "رمح", "style": "طعنة طويلة ضيقة لهدف واحد", "damage": 2,
		"range": 70.0, "cone": 0.94, "windup": 0.12, "animation": 0.30, "cooldown": 0.50, "single": true},
	&"dagger": {"title": "خنجران", "style": "مناورة قريبة وضربات خاطفة لهدف واحد", "damage": 1,
		"range": 25.0, "cone": 0.40, "windup": 0.0, "animation": 0.15, "cooldown": 0.18, "single": true},
}

# Definitions are not possessions. More definitions can share one family.
const CATALOG := {
	&"sword_basic": {"family": &"sword", "title": "سيف أساسي", "buy": 6, "sell": 3, "overrides": {}},
	&"sword_long": {"family": &"sword", "load": 1, "title": "سيف طويل", "buy": 12, "sell": 6, "overrides": {"damage": 3, "range": 46.0, "cooldown": 0.44}},
	&"sword_wayfarer": {"family": &"sword", "title": "نصل الرحّال", "buy": 14, "sell": 7, "overrides": {"damage": 3, "range": 42.0, "cooldown": 0.40}},
	&"axe_basic": {"family": &"axe", "title": "مطرقة حديدية", "buy": 6, "sell": 3, "overrides": {}},
	&"axe_miner": {"family": &"axe", "load": 2, "title": "مطرقة المنجمي", "buy": 6, "sell": 3, "overrides": {}},
	&"bow_basic": {"family": &"bow", "title": "قوس صيد", "buy": 8, "sell": 4, "overrides": {}},
	&"spear_basic": {"family": &"spear", "title": "رمح حديدي", "buy": 7, "sell": 3, "overrides": {}},
	# A modest reach variant, not a new combat family or damage tier.
	&"spear_watchman": {"family": &"spear", "title": "رمح المراقب", "buy": 12, "sell": 6, "overrides": {"range": 76.0}},
	&"dagger_basic": {"family": &"dagger", "title": "خنجران حديديان", "buy": 4, "sell": 2, "overrides": {}},
	&"dagger_hidden": {"family": &"dagger", "title": "ناب الظل", "buy": 8, "sell": 4, "overrides": {"range": 29.0}},
}

static func definition_profile(id: StringName) -> Dictionary:
	if not CATALOG.has(id):
		return {}
	var definition: Dictionary = CATALOG[id]
	var result: Dictionary = DATA[definition.family].duplicate()
	result.merge(definition.overrides, true)
	result.title = definition.title
	result.family = definition.family
	result.load = definition_load(id)
	return result


# P6B: normalized extra equipment load, not kilograms or a family rule.
# Default definitions/unarmed keep the original movement and resource costs.
static func definition_load(id: StringName) -> int:
	return int(CATALOG.get(id, {}).get("load", 0))

static func ground_speed_factor(load: int) -> float:
	return 1.0 - 0.04 * clampi(load, 0, 2)

static func roll_speed_factor(load: int) -> float:
	return 1.0 - 0.06 * clampi(load, 0, 2)

static func action_cost(base: float, load: int) -> float:
	return base + roundf(base * 0.125 * clampi(load, 0, 2))

# The heavier hammer extends ordinary follow-through, not the pre-contact
# tell or the distinct second stroke/Q. The original effect owns its clock.
static func hammer_first_profile(base: Dictionary) -> Dictionary:
	var result:=base.duplicate()
	var extension:=0.045 * clampi(int(result.get("load", 0)), 0, 2)
	result.animation+=extension
	result.cooldown+=extension
	return result

# Runtime profiles can carry a half-point rating. Keep health, confirmed
# damage, projectiles and save ledgers integer-valued; round once after the
# move's multiplier rather than rounding a provisional normal strike twice.
static func hit_damage(profile: Dictionary,factor:=1.0) -> int:
	return maxi(1,roundi(float(profile.get("damage_rating",profile.damage))*factor))
