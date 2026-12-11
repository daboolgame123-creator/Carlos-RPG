extends RefCounted
## Contact policy, not a new animation, defence clock, or resource pool.
const NONE:=&""
const SWORD:=&"sword"
const BRACE:=&"brace"
const SHIELD:=&"shield"
const PERFECT:=&"perfect"
const SHIELD_PERFECT_TIME:=0.12
const SHIELD_PERFECT_COST:=6.0
const SHIELD_COST_PER_POINT:=8.0

static func contact(mode: StringName, facing: Vector2, source: Vector2, unblockable: bool, melee: bool, fresh_shield: bool) -> StringName:
	if unblockable or not facing.is_finite() or not source.is_finite() or source.is_zero_approx() or facing.dot(source.normalized())<0.5:
		return NONE
	match mode:
		SWORD: return SWORD
		BRACE: return BRACE if melee else NONE
		SHIELD: return PERFECT if fresh_shield and melee else SHIELD
	return NONE

static func absorption(mode: StringName, amount: int) -> int:
	match mode:
		SWORD: return mini(1,amount)
		BRACE: return mini(2,amount)
		SHIELD: return mini(2,amount)
		PERFECT: return amount
	return 0

static func contact_cost(mode: StringName, amount: int, sword_cost: float) -> float:
	match mode:
		SWORD: return amount*sword_cost
		SHIELD: return amount*SHIELD_COST_PER_POINT
		PERFECT: return SHIELD_PERFECT_COST
	return 0.0
