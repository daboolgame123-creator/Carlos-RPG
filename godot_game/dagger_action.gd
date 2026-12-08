extends RefCounted
## One physical, committed approach and two independent short contacts.
## Historical version 1 dagger specials still use their original clock.
const VERSION:=5
const PREPARE:=0.12
const APPROACH:=0.16
const FIRST:=0.28
const DURATION:=0.42
const SPEED:=150.0
const MAX_TRAVEL:=SPEED*APPROACH
const RECOVERY:=0.24
const EPS:=0.000001

static func approach_time(previous: float,current: float) -> float:
	return maxf(0.0,minf(previous,DURATION-PREPARE)-maxf(current,DURATION-FIRST))

static func contacts(previous: float,current: float) -> Array[int]:
	var result: Array[int]=[]
	for index in [1,2]:
		var boundary:=DURATION-FIRST if index==1 else 0.0
		if previous>boundary+EPS and current<=boundary+EPS: result.append(index)
	return result

# Split the existing unmitigated focused damage between two contacts.
# The actual rear-position bonus remains on the second contact only.
static func damage_part(total: int,index: int) -> int:
	var first:=maxi(1,floori(total*0.5))
	return first if index==1 else maxi(1,total-first)

# Ordinary three-stroke chain, independent of the focused rush.
# The committed effect duration identifies the active physical hand.
# The old immediate .15 first contact remains a valid saved strike.
const NORMAL_REACH_BONUS:=7.0
const FIRST_DURATION:=0.15
const SECOND_DURATION:=0.19
const THIRD_DURATION:=0.29
const THIRD_TELL:=0.08
const THIRD_COST:=6.0
const BUFFER_FRACTION:=0.60
const LINK_TAIL:=0.18
const MOVE_FACTOR:=0.86
const THIRD_MOVE:=0.72

static func stroke(attack: StringName,duration_value: float) -> int:
	if attack!=&"dagger": return 0
	if is_equal_approx(duration_value,FIRST_DURATION): return 1
	if is_equal_approx(duration_value,SECOND_DURATION): return 2
	if is_equal_approx(duration_value,THIRD_DURATION): return 3
	return 0

static func normal_profile(base: Dictionary,index:=1) -> Dictionary:
	var p:=base.duplicate()
	p.range=float(base.range)+NORMAL_REACH_BONUS
	p.animation=FIRST_DURATION if index==1 else (SECOND_DURATION if index==2 else THIRD_DURATION)
	p.windup=THIRD_TELL if index==3 else 0.0
	p.cooldown=maxf(float(base.cooldown),float(p.animation))
	if index==3:
		# Both blades form one committed contact and one momentum award.
		p.damage=int(base.damage)+1
	return p

static func valid_combo(combat: Dictionary) -> bool:
	var e: Dictionary=combat.effect
	var index:=stroke(e._attack,e._duration)
	if index<2: return true
	if e.time_left<=0.0: return combat.pending_weapon!=&"dagger"
	if combat.weapon_id!=&"dagger" or e._weapon!=&"dagger" or e.time_left>e._duration+EPS: return false
	if combat.attack_cooldown+EPS<e.time_left or combat.attack_cooldown>e._duration+EPS: return false
	var tell:=THIRD_TELL if index==3 else 0.0
	if not is_equal_approx(e._tell,tell): return false
	if combat.pending_weapon==&"dagger":
		return index==3 and combat.pending_direction==e._direction and combat.pending_time>0.0 and absf(combat.pending_time-(e.time_left-(e._duration-tell)))<0.00001
	return combat.pending_weapon==&"" and e.time_left<=e._duration-tell+0.00001
