extends RefCounted
## Real-time player resources. Never advances on accelerated world ticks.
## No magic spell or new economic resource is introduced in this batch.
const Weapons = preload("res://weapons.gd")
const MAX_STAMINA := 100.0
const MAX_MANA := 100.0
const STAMINA_DELAY := 0.60
const STAMINA_RATE := 20.0
const MANA_DELAY := 1.50
const MANA_RATE := 6.0
const SPRINT_PER_SECOND := 8.0
const ATTACK_COST := 8.0
const FOCUS_COST := 22.0
# One cost contract for input, combo, UI and diagnostics. The original
# constants remain the sword costs, including legacy test fixtures.
const NORMAL_ATTACK_COSTS := {&"sword":ATTACK_COST,&"axe":12.0,&"bow":8.0,&"spear":9.0,&"dagger":4.0}
const FOCUSED_ATTACK_COSTS := {&"sword":FOCUS_COST,&"axe":28.0,&"bow":20.0,&"spear":18.0,&"dagger":12.0}
const DODGE_COST := 18.0
const GUARD_COST := 10.0 # per point of incoming damage
const GUARD_SLOW_TIME := 1.60
const GUARD_STAMINA_RATE := 8.0
const EPS := 0.000001

var state := initial()
var capacity := Vector2(MAX_STAMINA,MAX_MANA)

func set_caps(caps: Vector2) -> void:
	capacity = caps
	for key in ["stamina","mana"]:
		var limit := capacity.x if key == "stamina" else capacity.y
		state[key] = minf(state[key],limit)
		if state[key] >= limit: state[key+"_delay"] = 0.0
	if state.stamina >= capacity.x: state.guard_slow = 0.0
var test_stamina:=false
var stamina_costs_paused := false
var test_mana:=false

func refill_test_pools() -> void:
	if test_stamina:
		state.stamina=capacity.x
		state.stamina_delay=0.0
		state.guard_slow=0.0
	if test_mana:
		state.mana=capacity.y
		state.mana_delay=0.0

static func initial(caps := Vector2(MAX_STAMINA,MAX_MANA)) -> Dictionary:
	return {"version":2,"stamina":caps.x,"mana":caps.y,"stamina_delay":0.0,"mana_delay":0.0,"guard_slow":0.0}

static func upgrade_save(data: Dictionary) -> Dictionary:
	var upgraded:=data.duplicate()
	if upgraded.version==1:
		upgraded.version=2
		upgraded.guard_slow=0.0
	return upgraded

func full() -> bool:
	return state==initial(capacity)

func reset() -> void:
	state=initial(capacity)

static func normal_attack_cost(family: StringName, load:=0) -> float:
	# Medium load affects travel, rolls and focused actions; basic
	# swings pay a premium only at the highest load in this slice.
	return Weapons.action_cost(float(NORMAL_ATTACK_COSTS.get(family,0.0)),2 if load>=2 and family != &"dagger" else 0)

static func focused_attack_cost(family: StringName, load:=0) -> float:
	return Weapons.action_cost(float(FOCUSED_ATTACK_COSTS.get(family,0.0)),load)

func can_spend_stamina(cost: float) -> bool:
	return is_finite(cost) and cost>0.0 and (stamina_costs_paused or test_stamina or state.stamina+EPS>=cost)

func spend_stamina(cost: float) -> bool:
	if not can_spend_stamina(cost): return false
	if stamina_costs_paused: return true
	if test_stamina:
		refill_test_pools()
		return true
	state.stamina=maxf(0.0,state.stamina-cost)
	state.stamina_delay=STAMINA_DELAY
	return true

# Charge only at a real directional impact. An unaffordable hit drains
# what remains and breaks the guard; no negative stamina or free block.
func spend_block(amount: int) -> bool:
	return spend_guard_contact(GUARD_COST*amount)

func spend_guard_contact(cost: float) -> bool:
	if not is_finite(cost) or cost<=0.0: return false
	if stamina_costs_paused: return true
	if test_stamina:
		refill_test_pools()
		return true
	var funded:=can_spend_stamina(cost)
	state.stamina=maxf(0.0,float(state.stamina)-cost)
	state.stamina_delay=STAMINA_DELAY
	state.guard_slow=GUARD_SLOW_TIME
	return funded

func can_spend_mana(cost: float) -> bool:
	return is_finite(cost) and cost>0.0 and (test_mana or state.mana+EPS>=cost)

func spend_mana(cost: float) -> bool:
	if not can_spend_mana(cost): return false
	if test_mana:
		refill_test_pools()
		return true
	state.mana=maxf(0.0,state.mana-cost)
	state.mana_delay=MANA_DELAY
	return true

func advance(delta: float) -> void:
	if delta<=0.0 or not is_finite(delta): return
	refill_test_pools()
	var slow:=minf(delta,float(state.guard_slow))
	state.guard_slow=maxf(0.0,float(state.guard_slow)-delta)
	if state.guard_slow<=EPS: state.guard_slow=0.0
	if state.stamina<capacity.x:
		if slow>0.0: _recover("stamina","stamina_delay",capacity.x,GUARD_STAMINA_RATE,slow)
		if delta>slow and state.stamina<capacity.x: _recover("stamina","stamina_delay",capacity.x,STAMINA_RATE,delta-slow)
	if state.stamina==capacity.x: state.guard_slow=0.0
	if state.mana<capacity.y:
		_recover("mana","mana_delay",capacity.y,MANA_RATE,delta)

func _recover(pool: String, delay: String, maximum: float, rate: float, delta: float) -> void:
	var waiting: float=state[delay]
	state[delay]=maxf(0.0,waiting-delta)
	if state[delay]<=EPS: state[delay]=0.0
	var usable:=maxf(0.0,delta-waiting)
	if usable>0.0:
		state[pool]=minf(maximum,float(state[pool])+rate*usable)
		if maximum-state[pool]<=EPS:
			state[pool]=maximum
			state[delay]=0.0

static func _bounded(value: Variant, high: float) -> bool:
	return typeof(value) in [TYPE_FLOAT,TYPE_INT] and is_finite(float(value)) and value>=0.0 and value<=high

static func validate(data: Variant, caps := Vector2(MAX_STAMINA,MAX_MANA)) -> bool:
	if not data is Dictionary or typeof(data.get("version"))!=TYPE_INT or data.version not in [1,2]: return false
	if data.size()!=(5 if data.version==1 else 6): return false
	if data.version==2 and not _bounded(data.get("guard_slow"),GUARD_SLOW_TIME): return false
	if not _bounded(data.get("stamina"),caps.x) or not _bounded(data.get("mana"),caps.y): return false
	if not _bounded(data.get("stamina_delay"),STAMINA_DELAY) or not _bounded(data.get("mana_delay"),MANA_DELAY): return false
	if data.stamina==caps.x and data.stamina_delay!=0.0: return false
	if data.mana==caps.y and data.mana_delay!=0.0: return false
	# Fully recovered state is represented by absence of the optional extension.
	if data.stamina==caps.x and data.get("guard_slow",0.0)!=0.0: return false
	return upgrade_save(data)!=initial(caps)
