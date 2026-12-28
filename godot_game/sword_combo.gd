extends RefCounted
## GODOT-08D3 authoritative sword timeline for normal and focused strokes.
## The existing resource pool is the only authority for spending stamina.
## One elapsed clock drives contact, recovery and the sampled visual pose.
const Resources = preload("res://combat_resources.gd")
const Sweep = preload("res://sword_sweep.gd")
const AttackContract = preload("res://attack_contract.gd")
const BUFFER_SECONDS := 0.16
const FOCUS := 4
# Provisional recovery-only cancel windows. Contact has already happened.
const ROLL_CANCEL_NORMAL := 0.78
const ROLL_CANCEL_FOCUS := 0.82
const MOVES := [
	{"duration":1.0,"contact":0.25,"speed":0.78,"damage":1.0,"sweep":-1.0,"extension":4.0},
	{"duration":1.10,"contact":0.30,"speed":0.74,"damage":1.0,"sweep":1.0,"extension":4.8},
	{"duration":1.30,"contact":0.38,"speed":0.68,"damage":1.25,"sweep":-0.45,"extension":7.0},
	{"duration":2.0,"contact":0.55,"speed":0.42,"damage":1.75,"sweep":-1.55,"extension":9.0},
]
var state := idle()
var _buffered := false
var _next_aim := Vector2.ZERO

static func idle() -> Dictionary:
	return {"version":1,"move":0,"elapsed":0.0,"period":0.0,"aim":Vector2.ZERO}

static func duration(move: int, period: float) -> float:
	if move<1 or move>FOCUS: return 0.0
	return float(MOVES[move-1].duration)*period

static func contact_time(move: int, period: float) -> float:
	if move<1 or move>FOCUS: return 0.0
	return duration(move,period)*float(MOVES[move-1].contact)

static func cost(move: int, load:=0) -> float:
	return Resources.focused_attack_cost(&"sword",load) if move==FOCUS else Resources.normal_attack_cost(&"sword",load)

static func movement_factor(move: int,progress_value:=0.0) -> float:
	if move<1 or move>FOCUS: return 1.0
	var definition: Dictionary=MOVES[move-1]
	var base: float=definition.speed
	# Return walking freedom after ordinary contact without shortening
	# the existing damage, buffer or roll-cancel timeline. Keep Q unchanged.
	if move==FOCUS: return base
	var contact: float=definition.contact
	return lerpf(base,1.0,smoothstep(contact,contact+0.30,progress_value))

static func damage_factor(move: int) -> float:
	return float(MOVES[move-1].damage) if move>=1 and move<=FOCUS else 1.0

func active() -> bool:
	return state.move!=0

func progress() -> float:
	return float(state.elapsed)/duration(state.move,state.period) if active() else 0.0

func remaining() -> float:
	return maxf(0.0,duration(state.move,state.period)-float(state.elapsed)) if active() else 0.0

func phase() -> StringName:
	if not active(): return AttackContract.IDLE
	# Sword execution is the instantaneous contact event, not another
	# duration. On either side of it derive phase from the saved clock.
	return AttackContract.phase(maxf(0.0,contact_time(state.move,state.period)-float(state.elapsed)),0.0,remaining())

func can_roll_cancel() -> bool:
	if not active(): return false
	var threshold:=ROLL_CANCEL_FOCUS if state.move==FOCUS else ROLL_CANCEL_NORMAL
	return progress()>=threshold and AttackContract.permits_interruption(phase(),AttackContract.RECOVERY)

func discard_buffer() -> void:
	_buffered=false
	_next_aim=Vector2.ZERO

func reset() -> void:
	state=idle()
	discard_buffer()

static func _aim_ok(aim: Vector2) -> bool:
	return aim.is_finite() and not aim.is_zero_approx()

static func _period_ok(period: float) -> bool:
	return is_finite(period) and period>0.0 and period<=1.0

func _begin(move: int, aim: Vector2, period: float,version:=1) -> void:
	state={"version":version,"move":move,"elapsed":0.0,"period":period,"aim":aim.normalized()}
	_buffered=false
	_next_aim=Vector2.ZERO

func buffer_open() -> bool:
	if not active() or state.move>=3 or _buffered: return false
	var total:=duration(state.move,state.period)
	var opening:=maxf(contact_time(state.move,state.period),total-BUFFER_SECONDS)
	return state.elapsed>=opening and state.elapsed<total

func request_normal(aim: Vector2, period: float, pool: Resources, load:=0) -> StringName:
	if not _aim_ok(aim) or not _period_ok(period): return &"invalid"
	if active():
		if not buffer_open(): return &"busy"
		# An intent is not a committed attack; no spend until the next starts.
		_buffered=true
		_next_aim=aim.normalized()
		return &"buffered"
	if not pool.spend_stamina(cost(1,load)): return &"stamina_low"
	_begin(1,aim,period)
	return &"started"

func request_focus(aim: Vector2, period: float, pool: Resources, load:=0) -> StringName:
	# The game-level Q cooldown and action exclusions remain outside this model.
	if not _aim_ok(aim) or not _period_ok(period): return &"invalid"
	if active(): return &"busy"
	if not pool.spend_stamina(cost(FOCUS,load)): return &"stamina_low"
	_begin(FOCUS,aim,period,Sweep.VERSION)
	return &"started"

func advance(delta: float, pool: Resources, load:=0) -> Array[Dictionary]:
	var events: Array[Dictionary]=[]
	if not is_finite(delta) or delta<=0.0: return events
	var left:=delta
	while active() and left>0.0:
		var move: int=state.move
		var period: float=state.period
		var total:=duration(move,period)
		var contact:=contact_time(move,period)
		var before: float=state.elapsed
		var consumed:=minf(left,total-before)
		var after:=minf(total,before+consumed)
		# Snap the end to the exact boundary when the remaining duration is used.
		if consumed>=total-before: after=total
		state.elapsed=after
		left=maxf(0.0,left-consumed)
		if AttackContract.crosses_contact(before,after,contact):
			events.append({"type":AttackContract.IMPACT,"move":move,"aim":state.aim,"version":state.version})
		if after<total: break
		var queued:=_buffered
		var aim:=_next_aim
		reset()
		if queued and move<3:
			var next:=move+1
			if pool.spend_stamina(cost(next,load)):
				_begin(next,aim,period)
				events.append({"type":&"started","move":next,"aim":aim})
			else:
				events.append({"type":&"rejected","reason":&"stamina_low"})
	return events

func capture() -> Dictionary:
	# Uncommitted input is deliberately not restored across sessions.
	return state.duplicate()

func restore(data: Variant) -> bool:
	if not validate(data): return false
	state=data.duplicate()
	_buffered=false
	_next_aim=Vector2.ZERO
	return true

static func validate(data: Variant) -> bool:
	if not data is Dictionary or data.size()!=5 or typeof(data.get("version"))!=TYPE_INT or data.version not in [1,Sweep.VERSION]: return false
	if typeof(data.get("move"))!=TYPE_INT or data.move<0 or data.move>FOCUS: return false
	if data.version==Sweep.VERSION and data.move!=FOCUS: return false
	for key in ["period","elapsed"]:
		if typeof(data.get(key)) not in [TYPE_FLOAT,TYPE_INT] or not is_finite(float(data[key])): return false
	if not data.get("aim") is Vector2 or not data.aim.is_finite(): return false
	if data.move==0: return data==idle()
	return _period_ok(float(data.period)) and data.elapsed>=0.0 and data.elapsed<duration(data.move,data.period) and absf(data.aim.length()-1.0)<0.001

static func sample_pose(move: int, aim: Vector2, progress_value: float,version:=1) -> Dictionary:
	if move==FOCUS and version==Sweep.VERSION:
		return Sweep.sample(aim,clampf(progress_value,0.0,1.0),float(MOVES[FOCUS-1].contact))
	# Same contact fraction as advance(). Draw actual body/hand/weapon offsets;
	# no circles, ground telegraphs, extra hit clock or collision transform.
	var d:=aim.normalized() if _aim_ok(aim) else Vector2.DOWN
	var result: Dictionary={"action":&"idle","body":Vector2.ZERO,"scale":Vector2.ONE,"angle":0.0,"hand":Vector2(0,-11)+d*9.0,"weapon_angle":d.angle(),"roll":false}
	if move<1 or move>FOCUS: return result
	var definition: Dictionary=MOVES[move-1]
	var t:=clampf(progress_value,0.0,1.0)
	var contact: float=definition.contact
	var sweep: float=definition.sweep
	var extension: float=definition.extension
	var angle_offset:=0.0
	var reach:=0.0
	if t<=contact:
		var u:=t/contact
		angle_offset=sweep*sin(PI*u)
		reach=extension*smoothstep(0.35,1.0,u)-extension*0.25*sin(PI*u)
	else:
		var u: float=(t-contact)/(1.0-contact)
		angle_offset=-sweep*0.85*sin(PI*u)
		reach=extension*(1.0-smoothstep(0.0,1.0,u))
	var side:=d.orthogonal()
	var load:=0.0
	if move<FOCUS:
		# Same authoritative contact instant. Hold a readable loaded
		# silhouette, accelerate through contact, then let the blade settle.
		if t<=contact:
			var u:=t/contact
			load=smoothstep(0.0,0.40,u)*(1.0-smoothstep(0.55,1.0,u))
			angle_offset=sweep*1.35*load
			reach=extension*smoothstep(0.55,1.0,u)-2.2*load
		else:
			var u: float=(t-contact)/(1.0-contact)
			angle_offset=-sweep*1.05*smoothstep(0.0,0.23,u)*(1.0-smoothstep(0.23,1.0,u))
			reach=extension*(1.0-smoothstep(0.12,1.0,u))
	result.action=StringName("sword_combo_%d"%move)
	result.aim=d
	result.progress=t
	if move<FOCUS:
		# The blade passes through contact whether or not anything was struck.
		var passage := smoothstep(contact - 0.06, contact, t) * (1.0 - smoothstep(contact + 0.04, contact + 0.26, t))
		result.blade_trail = Vector2(signf(sweep) * 0.75 * passage, 0.62 * passage)
	result.body=d*(reach*0.38-2.0*load)+side*(angle_offset*1.6)
	result.angle=angle_offset*0.12
	result.hand=Vector2(0,-11)+Vector2.from_angle(d.angle()+angle_offset)*(9.0+reach)
	result.weapon_angle=d.angle()+angle_offset
	return result
