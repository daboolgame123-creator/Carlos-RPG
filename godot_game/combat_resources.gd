extends RefCounted
## Real-time player resources. Never advances on accelerated world ticks.
## No magic spell or new economic resource is introduced in this batch.
const MAX_STAMINA := 100.0
const MAX_MANA := 100.0
const STAMINA_DELAY := 0.60
const STAMINA_RATE := 20.0
const MANA_DELAY := 1.50
const MANA_RATE := 6.0
const SPRINT_PER_SECOND := 8.0
const ATTACK_COST := 8.0
const FOCUS_COST := 22.0
const DODGE_COST := 18.0
const GUARD_COST := 10.0
const EPS := 0.000001

var state := initial()

static func initial() -> Dictionary:
	return {"version":1,"stamina":MAX_STAMINA,"mana":MAX_MANA,"stamina_delay":0.0,"mana_delay":0.0}

func full() -> bool:
	return state.stamina==MAX_STAMINA and state.mana==MAX_MANA and state.stamina_delay==0.0 and state.mana_delay==0.0

func reset() -> void:
	state=initial()

func can_spend_stamina(cost: float) -> bool:
	return is_finite(cost) and cost>0.0 and state.stamina+EPS>=cost

func spend_stamina(cost: float) -> bool:
	if not can_spend_stamina(cost): return false
	state.stamina=maxf(0.0,state.stamina-cost)
	state.stamina_delay=STAMINA_DELAY
	return true

func can_spend_mana(cost: float) -> bool:
	return is_finite(cost) and cost>0.0 and state.mana+EPS>=cost

func spend_mana(cost: float) -> bool:
	if not can_spend_mana(cost): return false
	state.mana=maxf(0.0,state.mana-cost)
	state.mana_delay=MANA_DELAY
	return true

func advance(delta: float) -> void:
	if delta<=0.0 or not is_finite(delta): return
	if state.stamina<MAX_STAMINA:
		_recover("stamina","stamina_delay",MAX_STAMINA,STAMINA_RATE,delta)
	if state.mana<MAX_MANA:
		_recover("mana","mana_delay",MAX_MANA,MANA_RATE,delta)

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

static func validate(data: Variant) -> bool:
	if not data is Dictionary or data.size()!=5 or typeof(data.get("version"))!=TYPE_INT or data.version!=1: return false
	if not _bounded(data.get("stamina"),MAX_STAMINA) or not _bounded(data.get("mana"),MAX_MANA): return false
	if not _bounded(data.get("stamina_delay"),STAMINA_DELAY) or not _bounded(data.get("mana_delay"),MANA_DELAY): return false
	if data.stamina==MAX_STAMINA and data.stamina_delay!=0.0: return false
	if data.mana==MAX_MANA and data.mana_delay!=0.0: return false
	# Fully recovered state is represented by absence of the optional extension.
	return data!=initial()
