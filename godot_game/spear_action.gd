extends RefCounted
## One committed three-thrust clock; no target lock or saved hit list.
const VERSION:=3 # historical 04C clock
const SLOW_VERSION:=4
const SLOW_SCALE:=1.30
const SLOW_DURATION:=0.78
const DURATION:=0.60
const CONTACTS: Array[float]=[0.28,0.44,0.60]
const MOVE_FACTOR:=0.60
const BLEED_DURATION:=1.50
const BLEED_INTERVAL:=0.75
const EPS:=0.000001

static func is_flurry_version(version: int) -> bool:
	return version in [VERSION,SLOW_VERSION]

static func duration(version: int) -> float:
	return SLOW_DURATION if version==SLOW_VERSION else DURATION

static func contacts(previous: float,current: float,version:=VERSION) -> Array[int]:
	var hits: Array[int]=[]
	for i in CONTACTS.size():
		var boundary: float=(DURATION-CONTACTS[i])*(SLOW_SCALE if version==SLOW_VERSION else 1.0)
		if previous>boundary+EPS and current<=boundary+EPS: hits.append(i+1)
	return hits

static func damage_factor(index: int) -> float:
	return 1.0 if index==3 else 0.55

static func can_bleed(kind: StringName) -> bool:
	return kind in [&"wolf",&"bear",&"goblin",&"archer"]

static func bleed_ticks(previous: float,current: float) -> int:
	var count:=0
	for boundary in [BLEED_INTERVAL,0.0]:
		if previous>boundary+EPS and current<=boundary+EPS: count+=1
	return count

static func valid_bleeds(data: Variant,threats: Array) -> bool:
	if not data is Dictionary or data.is_empty() or data.size()>threats.size(): return false
	for id in data:
		if not id is StringName: return false
		var t: Dictionary={}
		for candidate in threats:
			if candidate.id==id:
				t=candidate
				break
		if t.is_empty() or t.hp<=0 or t.pose.is_empty() or not can_bleed(t.kind): return false
		var left: Variant=data[id]
		if typeof(left) not in [TYPE_INT,TYPE_FLOAT] or not is_finite(float(left)) or left<=EPS or left>BLEED_DURATION: return false
	return true

# Optional ordinary second stroke. The existing effect/pending fields
# identify committed contact and recovery; never persist input intent.
const FINISH_DURATION:=0.48
const FINISH_TELL:=0.18
const FINISH_COST:=11.0
const FINISH_DAMAGE_FACTOR:=1.50
const FINISH_REACH_BONUS:=12.0
const FINISH_COOLDOWN_FACTOR:=1.24
const FINISH_MOVE:=0.70

static func finish_effect(attack: StringName,length: float) -> bool:
	return attack==&"spear" and is_equal_approx(length,FINISH_DURATION)

static func finish_profile(base: Dictionary) -> Dictionary:
	var result:=base.duplicate()
	result.damage=preload("res://weapons.gd").hit_damage(base,FINISH_DAMAGE_FACTOR)
	result.range=float(base.range)+FINISH_REACH_BONUS
	result.cone=0.98
	result.single=true
	result.windup=FINISH_TELL
	result.animation=FINISH_DURATION
	result.cooldown=maxf(FINISH_DURATION,float(base.cooldown)*FINISH_COOLDOWN_FACTOR)
	return result

static func valid_finish(combat: Dictionary) -> bool:
	var e: Dictionary=combat.effect
	if not finish_effect(e._attack,e._duration): return true
	if e.time_left<=0.0: return combat.pending_weapon!=&"spear"
	if combat.weapon_id!=&"spear" or e._weapon!=&"spear" or e.time_left>FINISH_DURATION+EPS or not is_equal_approx(e._tell,FINISH_TELL): return false
	if combat.attack_cooldown+EPS<e.time_left or combat.attack_cooldown>0.50*FINISH_COOLDOWN_FACTOR+EPS: return false
	if combat.pending_weapon==&"spear":
		return combat.pending_direction==e._direction and combat.pending_time>0.0 and absf(combat.pending_time-(e.time_left-(FINISH_DURATION-FINISH_TELL)))<0.00001
	return combat.pending_weapon==&"" and e.time_left<=FINISH_DURATION-FINISH_TELL+0.00001
