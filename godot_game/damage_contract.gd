extends RefCounted
## Typed direct impact. Status and interruption deliberately do not live here.
const TYPES: Array[StringName]=[&"cut",&"pierce",&"crush",&"fire",&"frost",&"lightning",&"poison",&"magic",&"neutral"]
const WEAPON_TYPES: Dictionary={&"sword":&"cut",&"dagger":&"cut",&"spear":&"pierce",&"bow":&"pierce",&"axe":&"crush"}
const RESISTANCE: Dictionary={&"guardian":{&"fire":0.75,&"frost":0.75},&"armored":{&"fire":0.75},&"slime":{&"poison":0.75}}

static func total(impact: Variant, kind: StringName=&"neutral", factors: Dictionary={}) -> int:
	# Fast path for the existing unit hits. Do not allocate a packet per hit.
	if impact is int: return _single(impact,kind,factors)
	if not impact is Dictionary or impact.is_empty() or impact.size()>TYPES.size(): return 0
	var raw:=0.0
	for type in impact:
		if not type is StringName or type not in TYPES or not impact[type] is int or int(impact[type])<=0 or int(impact[type])>10000:
			return 0
		raw+=int(impact[type])*_factor(type,factors)
	return maxi(1,roundi(raw))

static func _single(amount: int, kind: StringName, factors: Dictionary) -> int:
	if amount<=0 or amount>10000 or kind not in TYPES: return 0
	return maxi(1,roundi(amount*_factor(kind,factors)))

static func _factor(kind: StringName,factors: Dictionary) -> float:
	var value: Variant=factors.get(kind,1.0)
	return clampf(float(value),0.25,2.0) if (value is float or value is int) and is_finite(float(value)) else 1.0
