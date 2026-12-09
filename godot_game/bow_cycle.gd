extends RefCounted
## Three ordinary arrows; the focused ability remains independent.
## Only an actual release spends a slot, including misses.
const CAPACITY:=3
const EXTRA_DRAW:=0.12
const THIRD_ANIMATION:=0.40
const BONUS:=1
const RELOAD:=1.10
const EPS:=0.000001
var remaining:=CAPACITY
var reload_left:=0.0

func ready() -> bool:
	return remaining>0

func third_next() -> bool:
	return remaining==1

func normal_profile(base: Dictionary) -> Dictionary:
	if not third_next(): return base
	var result:=base.duplicate()
	result.windup+=EXTRA_DRAW
	result.animation=THIRD_ANIMATION
	result.cooldown+=EXTRA_DRAW
	result.damage+=BONUS
	return result

static func third_effect(attack: StringName,duration: float,tell: float) -> bool:
	return attack==&"bow" and tell>0.0 and is_equal_approx(duration,THIRD_ANIMATION)

func release() -> bool:
	if not ready(): return false
	remaining-=1
	if remaining==0: reload_left=RELOAD
	return true

func advance(delta: float) -> void:
	if remaining!=0: return
	reload_left=maxf(0.0,reload_left-delta)
	if reload_left<=EPS: reset()

func reset() -> void:
	remaining=CAPACITY
	reload_left=0.0

func capture() -> Dictionary:
	return {} if remaining==CAPACITY else {"version":1,"remaining":remaining,"reload":reload_left}

func restore(data: Dictionary) -> void:
	reset()
	if not data.is_empty():
		remaining=data.remaining
		reload_left=float(data.reload)

static func valid(data: Variant) -> bool:
	if not data is Dictionary or data.size()!=3 or not data.has_all(["version","remaining","reload"]): return false
	if typeof(data.version)!=TYPE_INT or data.version!=1 or typeof(data.remaining)!=TYPE_INT: return false
	if data.remaining<0 or data.remaining>=CAPACITY: return false
	if typeof(data.reload) not in [TYPE_INT,TYPE_FLOAT] or not is_finite(float(data.reload)): return false
	return (data.reload>0.0 and data.reload<=RELOAD+EPS) if data.remaining==0 else data.reload==0.0
