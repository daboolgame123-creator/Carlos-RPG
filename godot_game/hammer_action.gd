extends RefCounted
## The new hammer Q keeps historical axe identifiers and one committed clock.
const VERSION:=2
const LOAD:=0.42
const LEAP:=0.28
const WINDUP:=LOAD+LEAP
const SPEED:=100.0
const DISTANCE:=SPEED*LEAP
const RADIUS:=44.0
const RECOVERY:=0.45
const PLANTED:=0.12
const SMALL_STUN:=1.50
const HEAVY_STUN:=0.60
const EPS:=0.000001

# The finish's distinct effect duration identifies a committed second
# stroke in the existing effect/pending save fields. No saved input.
const FINISH_DURATION:=0.66
const FINISH_TELL:=0.32
const FINISH_COOLDOWN_FACTOR:=1.45
const FINISH_COST:=16.0
const FINISH_DAMAGE_FACTOR:=1.40
const FINISH_REACH_FACTOR:=0.88
const FINISH_CONE:=0.70
const FINISH_LOAD_MOVE:=0.38
const FINISH_RECOVER_MOVE:=0.50

static func finish_profile(base: Dictionary) -> Dictionary:
	var p:=base.duplicate()
	p.damage=preload("res://weapons.gd").hit_damage(base,FINISH_DAMAGE_FACTOR)
	p.range=float(base.range)*FINISH_REACH_FACTOR
	p.cone=FINISH_CONE
	p.single=true
	p.animation=FINISH_DURATION
	p.windup=FINISH_TELL*float(base.windup)/0.20
	p.cooldown=maxf(FINISH_DURATION,float(base.cooldown)*FINISH_COOLDOWN_FACTOR)
	return p

static func finish_effect(attack: StringName,duration: float) -> bool:
	return attack==&"axe" and is_equal_approx(duration,FINISH_DURATION)

static func valid_finish(combat: Dictionary) -> bool:
	var e: Dictionary=combat.effect
	if not finish_effect(e._attack,e._duration): return true
	if e.time_left<=0.0: return combat.pending_weapon!=&"axe"
	if combat.weapon_id!=&"axe" or e._weapon!=&"axe" or e.time_left>FINISH_DURATION+EPS or e._tell<FINISH_TELL*0.85-EPS or e._tell>FINISH_TELL+EPS: return false
	if combat.attack_cooldown+EPS<e.time_left or combat.attack_cooldown>0.62*FINISH_COOLDOWN_FACTOR+EPS: return false
	if combat.pending_weapon==&"axe":
		return combat.pending_direction==e._direction and combat.pending_time>0.0 and absf(combat.pending_time-(e.time_left-(FINISH_DURATION-e._tell)))<0.00001
	return combat.pending_weapon==&"" and e.time_left<=FINISH_DURATION-e._tell+0.00001


static func leap_time(previous: float,current: float) -> float:
	return maxf(0.0,minf(previous,LEAP)-maxf(0.0,current))

static func stun_duration(kind: StringName) -> float:
	match kind:
		&"wolf",&"slime",&"goblin",&"archer": return SMALL_STUN
		&"bear",&"armored": return HEAVY_STUN
	return 0.0

static func valid_stuns(data: Variant,threats: Array) -> bool:
	if not data is Dictionary or data.is_empty() or data.size()>threats.size(): return false
	for id in data:
		if not id is StringName: return false
		var t: Dictionary={}
		for candidate in threats:
			if candidate.id==id:
				t=candidate
				break
		if t.is_empty() or t.hp<=0 or t.pose.is_empty(): return false
		var left: Variant=data[id]
		if typeof(left) not in [TYPE_INT,TYPE_FLOAT] or not is_finite(float(left)) or left<=0.0 or left>stun_duration(t.kind): return false
		if t.windup!=0.0 or t.cooldown!=0.0 or t.lunge!=0.0 or t.step_clock!=0.0 or not t.engaged or t.pose.warning.time!=0.0 or t.pose.swing!=0.0 or not t.pose.velocity.is_zero_approx(): return false
	return true
