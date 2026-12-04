extends RefCounted

const IDS: Array[StringName] = [&"sword", &"axe", &"bow"]
const DATA := {
	&"sword": {"title": "سيف", "style": "ضربة قريبة وسريعة", "damage": 2,
		"range": 39.0, "cone": 0.15, "windup": 0.0, "animation": 0.24, "cooldown": 0.32},
	&"axe": {"title": "فأس", "style": "ضربة ثقيلة واسعة", "damage": 3,
		"range": 48.0, "cone": -0.10, "windup": 0.20, "animation": 0.40, "cooldown": 0.62},
	&"bow": {"title": "قوس", "style": "سهم يقطعه أول حاجز", "damage": 2,
		"range": 254.0, "speed": 340.0, "windup": 0.18, "animation": 0.28, "cooldown": 0.47},
}
