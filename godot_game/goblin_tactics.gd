extends RefCounted
## Observe space/facing once after recovery, never input, attack buffers or
## future motion. Persist the commitment using the species-specific mode.
## Old 0/1/2 retain their attack profiles. Odd=quick, even=heavy.
const VETERAN_KIND:=&"goblin_veteran"

static func is_melee_kind(kind: StringName) -> bool:
	return kind==&"goblin" or kind==VETERAN_KIND

static func rush_pressure(kind: StringName,closing_speed: float) -> bool:
	# The ordinary goblin keeps its established retreat-only decision.
	return closing_speed<=0.0 if kind==VETERAN_KIND else closing_speed< -24.0

const LEGACY:=0.0
const QUICK:=1.0
const HEAVY:=2.0
const QUICK_SKIP:=3.0
const HEAVY_SKIP:=4.0
const QUICK_PRESS:=5.0
const HEAVY_PRESS:=6.0
const QUICK_GUARD:=7.0
const HEAVY_GUARD:=8.0
const QUICK_EVADE:=9.0
const HEAVY_EVADE:=10.0
const QUICK_REACTIVE_GUARD:=11.0
const HEAVY_REACTIVE_GUARD:=12.0
# New recovery maneuvers reuse the persisted mode, locked unit aim and
# existing cooldown. No extra clock or save extension.
const QUICK_FLANK:=13.0
const HEAVY_FLANK:=14.0
const QUICK_WITHDRAW:=15.0
const HEAVY_WITHDRAW:=16.0
# Bounded movement, a two-hit promise, and the actual second tell.
const RUSH:=17.0
const CHAIN_PENDING:=19.0
const FOLLOWUP:=21.0
const MODES:=[0.0,1.0,2.0,3.0,4.0,5.0,6.0,7.0,8.0,9.0,10.0,11.0,12.0,13.0,14.0,15.0,16.0,17.0,19.0,21.0]
const RUSH_COOLDOWN:=0.72
const RUSH_START:=0.10
const RUSH_END:=0.42
const RUSH_SPEED:=150.0
const RUSH_DISTANCE:=48.0
const CHAIN_GAP:=0.34
const FOLLOW_TELL:=0.40
const FOLLOW_COOLDOWN:=1.12
const FOLLOW_REACH:=40.0
const MANEUVER_END:=0.58
const FLANK_SPEED:=70.0
const WITHDRAW_SPEED:=72.0
const HEAVY_TELL:=0.64
const QUICK_COOLDOWN:=0.96
const HEAVY_COOLDOWN:=1.24
const RECOVERY_REST:=0.24
const HEAVY_DISTANCE:=34.0
const RETREAT_DISTANCE:=18.0
const ORBIT_DISTANCE:=51.0
const GROUP_DISTANCE:=104.0
const CHASE_SPEED:=86.0
const RETREAT_SPEED:=82.0
const ORBIT_SPEED:=42.0
const GUARD_END:=0.54
const GUARD_CONE:=0.65
# Pursuit uses cooldown, not the species-specific lunge field, which is
# a bounded recent-hit memory, or the reactive guard clock while in
# mode 11/12. A hit can inform a later decision, not prevent itself.
const HIT_MEMORY:=1.10
const REACTIVE_GUARD_TIME:=0.48
const REACTIVE_RAISE:=0.10
const REACTIVE_DISTANCE:=50.0
const PURSUIT_DISTANCE:=32.0
const PURSUIT_SPEED:=24.0
# Timings relative to the completed attack impact, not extra cooldowns.
const EVADE_START:=RECOVERY_REST
const EVADE_MOVE_START:=0.34
const EVADE_MOVE_END:=0.48
const EVADE_END:=0.58
const EVADE_SPEED:=120.0
const EVADE_DISTANCE:=16.8
const EPS:=0.000001

static func attack_mode(mode: float) -> float:
	if mode==LEGACY: return LEGACY
	return HEAVY if int(mode)%2==0 else QUICK

static func cooldown_for(mode: float) -> float:
	if mode==RUSH: return RUSH_COOLDOWN
	if mode==CHAIN_PENDING: return CHAIN_GAP
	if mode==FOLLOWUP: return FOLLOW_COOLDOWN
	return HEAVY_COOLDOWN if attack_mode(mode)==HEAVY else QUICK_COOLDOWN

static func rush_time(previous: float,current: float) -> float:
	return maxf(0.0,minf(RUSH_COOLDOWN-current,RUSH_END)-maxf(RUSH_COOLDOWN-previous,RUSH_START))

static func elapsed(mode: float,cooldown: float) -> float:
	return cooldown_for(mode)-cooldown

static func pending(mode: float) -> bool:
	return mode in [QUICK,HEAVY]

static func can_remember_hit(mode: float) -> bool:
	return mode in [LEGACY,QUICK,HEAVY,QUICK_PRESS,HEAVY_PRESS]

static func reactive_mode(mode: float) -> bool:
	return mode in [QUICK_REACTIVE_GUARD,HEAVY_REACTIVE_GUARD]

static func can_react_to_hit(threat: Dictionary,distance: float) -> bool:
	return can_remember_hit(threat.step_clock) and threat.windup<=0.0 and float(threat.get("lunge",0.0))>0.0 and threat.cooldown<=cooldown_for(threat.step_clock)-RECOVERY_REST+EPS and distance<=REACTIVE_DISTANCE

static func reactive_guard_mode(mode: float) -> float:
	return HEAVY_REACTIVE_GUARD if attack_mode(mode)==HEAVY else QUICK_REACTIVE_GUARD

static func escape_distance(closing_pressure: bool) -> float:
	return PURSUIT_DISTANCE if closing_pressure else 23.0

static func choose_defense(mode: float, cooldown: float, distance: float, facing_pressure: bool, clear_escape: bool, closing_pressure:=false) -> float:
	# One observation after the original punishable opening. Never begin
	# halfway through a motion when resuming a historical recovery save.
	if not pending(mode) or cooldown<=0.0 or elapsed(mode,cooldown)<RECOVERY_REST-EPS: return mode
	var kind:=attack_mode(mode)
	if elapsed(mode,cooldown)>RECOVERY_REST+0.04: return kind+4.0
	if distance<=escape_distance(closing_pressure) and clear_escape: return kind+8.0
	if distance<=43.0 and facing_pressure: return kind+6.0
	return kind+4.0

static func evade_progress(threat: Dictionary) -> float:
	if not is_melee_kind(threat.kind) or threat.hp<=0 or not threat.engaged or threat.step_clock not in [QUICK_EVADE,HEAVY_EVADE] or threat.windup>0.0: return -1.0
	var age:=elapsed(threat.step_clock,threat.cooldown)
	if age<EVADE_START-EPS or age>=EVADE_END: return -1.0
	return clampf((age-EVADE_START)/(EVADE_END-EVADE_START),0.0,1.0)

static func evade_direction(aim: Vector2) -> Vector2:
	return (-aim+aim.orthogonal()*1.2).normalized()

static func evade_motion_time(mode: float,previous: float,current: float) -> float:
	return maxf(0.0,minf(elapsed(mode,current),EVADE_MOVE_END)-maxf(elapsed(mode,previous),EVADE_MOVE_START))

static func guard_window(threat: Dictionary) -> bool:
	if not is_melee_kind(threat.kind) or threat.hp<=0 or not threat.engaged or threat.windup>0.0: return false
	if reactive_mode(threat.step_clock): return float(threat.get("lunge",0.0))>0.0
	if threat.step_clock not in [QUICK_GUARD,HEAVY_GUARD]: return false
	var age:=elapsed(threat.step_clock,threat.cooldown)
	return age>=RECOVERY_REST-EPS and age<GUARD_END

static func mitigates(threat: Dictionary,toward_source: Vector2,heavy: bool) -> bool:
	# The raised club must be visible for 100ms before a reactive brace
	# can mitigate damage. Do not catch the hit that caused this choice.
	if reactive_mode(threat.step_clock) and float(threat.get("lunge",0.0))>REACTIVE_GUARD_TIME-REACTIVE_RAISE+EPS: return false
	return not heavy and guard_window(threat) and toward_source.is_finite() and not toward_source.is_zero_approx() and threat.aim.dot(toward_source.normalized())>=GUARD_CONE

static func profile(base: Dictionary, mode: float) -> Dictionary:
	var result:=base.duplicate()
	if mode==RUSH or mode==CHAIN_PENDING:
		result.cooldown=cooldown_for(mode)
	elif mode==FOLLOWUP:
		result.merge({"reach":FOLLOW_REACH,"cone":0.70,"tell":FOLLOW_TELL,"cooldown":FOLLOW_COOLDOWN,"damage":1},true)
	elif attack_mode(mode)==HEAVY:
		result.merge({"reach":38.0,"cone":0.40,"tell":HEAVY_TELL,"cooldown":HEAVY_COOLDOWN,"damage":2},true)
	return result

static func defended(mode: float) -> bool:
	return mode in [QUICK_GUARD,HEAVY_GUARD,QUICK_EVADE,HEAVY_EVADE,QUICK_REACTIVE_GUARD,HEAVY_REACTIVE_GUARD,QUICK_WITHDRAW,HEAVY_WITHDRAW,FOLLOWUP]

static func maneuver(mode: float) -> bool:
	return mode in [QUICK_FLANK,HEAVY_FLANK,QUICK_WITHDRAW,HEAVY_WITHDRAW]

static func maneuver_speed(mode: float) -> float:
	return WITHDRAW_SPEED if mode in [QUICK_WITHDRAW,HEAVY_WITHDRAW] else FLANK_SPEED

static func maneuver_active(mode: float,cooldown: float) -> bool:
	return maneuver(mode) and elapsed(mode,cooldown)>=RECOVERY_REST-EPS and elapsed(mode,cooldown)<MANEUVER_END

static func maneuver_time(mode: float,previous: float,current: float) -> float:
	return maxf(0.0,minf(elapsed(mode,current),MANEUVER_END)-maxf(elapsed(mode,previous),RECOVERY_REST))

static func next_mode(previous: float, distance: float) -> float:
	# Legacy deterministic reference policy, retained for existing tests.
	var kind:=HEAVY if attack_mode(previous)==QUICK and distance<=HEAVY_DISTANCE else QUICK
	return kind+2.0 if defended(previous) else kind

static func in_recovery(mode: float, cooldown: float, attack: Dictionary) -> bool:
	return mode!=LEGACY and cooldown>float(attack.cooldown)-RECOVERY_REST+EPS

static func motion(mode: float, cooldown: float, distance: float, group_busy: bool, attack: Dictionary) -> StringName:
	if in_recovery(mode,cooldown,attack): return &"rest"
	if not group_busy:
		if cooldown<=0.0 or distance>32.0: return &"chase"
		if distance<RETREAT_DISTANCE: return &"retreat"
		return &"orbit"
	if distance<RETREAT_DISTANCE: return &"retreat"
	if distance<ORBIT_DISTANCE: return &"orbit"
	if distance>58.0: return &"chase"
	return &"rest"

static func directions(intent: StringName, facing: Vector2, mode: float) -> Array[Vector2]:
	var side:=facing.orthogonal() * (-1.0 if attack_mode(mode)==HEAVY else 1.0)
	match intent:
		&"retreat": return [-facing,(-facing+side*0.65).normalized(),(-facing-side*0.65).normalized(),side,-side]
		&"orbit": return [side,-side]
		&"chase": return [facing,(facing+side*0.65).normalized(),(facing-side*0.65).normalized()]
	return []

static func speed(intent: StringName, distance: float, walk: float) -> float:
	match intent:
		&"retreat": return RETREAT_SPEED
		&"orbit": return ORBIT_SPEED
		&"chase": return CHASE_SPEED if distance>60.0 else walk
	return 0.0
