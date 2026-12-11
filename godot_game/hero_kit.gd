extends RefCounted
## Additive P7 progression. Legacy combat XP, mastery and weapon custody
## retain their original conservation checks and identifiers.
const Armory = preload("res://armory.gd")
const GEAR := {
	&"linen": {"name":"سترة كتانية","slot":&"torso","mass":0,"tier":"عادي","price":2,"resist":&"fire"},
	&"leather": {"name":"سترة جلدية","slot":&"torso","mass":1,"tier":"مميز","price":4,"resist":&"pierce"},
	&"iron_coat": {"name":"صدرية حديدية","slot":&"torso","mass":2,"tier":"نادر","price":6,"resist":&"cut"},
	&"guards": {"name":"واقي الساق","slot":&"legs","mass":1,"tier":"عادي","price":2,"resist":&"crush"},
	&"buckler": {"name":"ترس المسافر","slot":&"shield","mass":1,"tier":"مميز","price":3},
	&"ring": {"name":"خاتم النفس","slot":&"ring","mass":0,"tier":"نادر","price":2},
	&"pendant": {"name":"قلادة الرحّال","slot":&"neck","mass":0,"tier":"أسطوري","price":4}
}
const MERITS := {&"inscription": 60, &"wind_cache": 60, &"guardian": 90}
var enabled := false
var state := initial()

static func initial() -> Dictionary:
	return {"v":1,"intellect":0,"merits":{},"owned":{},"slots":{},"weapon_ranks":{},"gear_ranks":{}}

static func valid(data: Variant) -> bool:
	if not data is Dictionary or data.size()!=7 or data.get("v")!=1 or not data.get("intellect") is int or data.intellect<0 or data.intellect>5: return false
	for k in ["merits","owned","slots","weapon_ranks","gear_ranks"]:
		if not data.get(k) is Dictionary: return false
	for k in data.merits:
		if not MERITS.has(k) or data.merits[k]!=true or not data.merits[k] is bool: return false
	for id in data.owned:
		if not GEAR.has(id) or data.owned[id]!=true or not data.owned[id] is bool: return false
	for slot in data.slots:
		var id: Variant=data.slots[slot]
		if not data.owned.has(id) or GEAR[id].slot!=slot: return false
	for id in data.weapon_ranks:
		if not Armory.GENESIS.has(id) or not data.weapon_ranks[id] is int or data.weapon_ranks[id]!=1: return false
	for id in data.gear_ranks:
		if not data.owned.has(id) or not data.gear_ranks[id] is int or data.gear_ranks[id]!=1: return false
	return true

static func reward_xp(data: Dictionary) -> int:
	var total:=0
	for id in data.get("merits",{}): total += MERITS.get(id,0)
	return total

func claim(id: StringName) -> bool:
	if not enabled or not MERITS.has(id) or state.merits.has(id): return false
	state.merits[id]=true
	return true

static func caps(data: Dictionary, attributes: Dictionary) -> Vector2:
	var slots: Dictionary=data.get("slots",{})
	return Vector2(100.0+5.0*attributes.get(&"endurance",0)+(5.0 if slots.has(&"ring") else 0.0),100.0+6.0*data.get("intellect",0)+(6.0 if slots.has(&"neck") else 0.0))
