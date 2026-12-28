extends RefCounted
## Visual poses sampled from authoritative action clocks, never a second hit clock.
## Offsets are in the original small pixel-art scale.
const Spear=preload("res://spear_action.gd")
const Dagger=preload("res://dagger_action.gd")
const IDLE := &"idle"
const SWORD := &"sword"
const ROLL := &"roll"
const GUARD := &"guard"
const SPECIAL := &"special"
const GOBLIN := &"goblin"
const GOBLIN_HEAVY := &"goblin_heavy"
const GOBLIN_HEAVY_IMPACT := &"goblin_heavy_impact"
const GOBLIN_EVADE := &"goblin_evade"
const ARCHER_IDLE:=&"archer_idle"
const ARCHER_DRAW:=&"archer_draw"
const ARCHER_RELEASE:=&"archer_release"
const ARCHER_RED_DRAW:=&"archer_red_draw"
const ARCHER_RED_RELEASE:=&"archer_red_release"
const BOW_THIRD_DRAW:=&"bow_third_draw"
const BOW_THIRD_RELEASE:=&"bow_third_release"
const BOW_RELOAD:=&"bow_reload"
const BOW_PIERCE_DRAW:=&"bow_pierce_draw"
const BOW_PIERCE_RELEASE:=&"bow_pierce_release"
const ARCHER_KICK:=&"archer_kick"
const ARCHER_KICK_IMPACT:=&"archer_kick_impact"
const ARCHER_EVADE:=&"archer_evade"

# Bow limbs, string, both hands and the nocked arrow share one aim.
# Visual sampling uses the existing tell/swing, not an extra shot clock.
static func archer(action: StringName,aim: Vector2,progress: float) -> Dictionary:
	var d:=aim.normalized() if aim.is_finite() and not aim.is_zero_approx() else Vector2.DOWN
	var t:=clampf(progress,0.0,1.0)
	var side:=d.orthogonal()
	var kneel:=smoothstep(0.0,0.36,t) if action==BOW_PIERCE_DRAW else (1.0-smoothstep(0.0,1.0,t) if action==BOW_PIERCE_RELEASE else 0.0)
	var center:=Vector2(0,-12+3.0*kneel)
	var third:=action in [BOW_THIRD_DRAW,BOW_THIRD_RELEASE]
	var red:=third or action in [ARCHER_RED_DRAW,ARCHER_RED_RELEASE,BOW_PIERCE_DRAW,BOW_PIERCE_RELEASE]
	var drawing:=action in [ARCHER_DRAW,ARCHER_RED_DRAW,BOW_PIERCE_DRAW,BOW_THIRD_DRAW]
	var release:=action in [ARCHER_RELEASE,ARCHER_RED_RELEASE,BOW_PIERCE_RELEASE,BOW_THIRD_RELEASE]
	var kicking:=action in [ARCHER_KICK,ARCHER_KICK_IMPACT]
	var evading:=action==ARCHER_EVADE
	var pull:=smoothstep(0.0,0.84,t) if drawing else 0.0
	var bow:=center+d*(10.0 if drawing or release else 7.0)
	if kicking or evading: bow=center-d*4.0+side*8.0
	var string:=bow-d*(3.0+(14.0 if third else 11.0)*pull)
	var hand:=center-d*lerpf(7.0,2.0,t) if release else string
	var foot:=Vector2(2,-1)
	if action==ARCHER_KICK: foot=Vector2(2,-5)+d*lerpf(3.0,7.0,smoothstep(0.0,1.0,t))
	elif action==ARCHER_KICK_IMPACT: foot=Vector2(2,-4)+d*lerpf(19.0,4.0,smoothstep(0.0,1.0,t))
	var crouch:=sin(PI*t) if evading else kneel
	if third: crouch=0.35*pull if drawing else 0.28*(1.0-t)
	return {"action":action,"aim":d,"bow":bow,"string":string,"hand":hand,"tip_a":bow-d*4.0+side*10.0,"tip_b":bow-d*4.0-side*10.0,"arrow_tip":bow+d*(10.0 if red else 6.0),"progress":t,"nocked":drawing,"red":red,"kick":kicking,"foot":foot,"body":Vector2(0,3.0*crouch),"angle":-d.x*0.20*crouch,"scale":Vector2(1.0,1.0-0.13*crouch)}


# Species-specific two-handed club silhouette; the player sword guard
# and its directional/collision contract remain unchanged.
static func goblin_brace(aim: Vector2) -> Dictionary:
	var d:=aim.normalized() if not aim.is_zero_approx() and aim.is_finite() else Vector2.DOWN
	var side:=d.orthogonal()
	var result:=sample(GUARD,d,0.0)
	result.hand=Vector2(0,-14)+d*11.0-side*6.0
	result.support_hand=result.hand+side*9.0
	result.weapon_angle=side.angle()
	return result

# Two-handed physical bracing pose. No circle, attack or hit geometry.
static func hammer_brace(aim: Vector2) -> Dictionary:
	var result:=sample(GUARD,aim,0.0)
	var d:=Vector2.from_angle(float(result.weapon_angle)-PI*0.5)
	var side:=d.orthogonal()
	result.action=&"hammer_brace"
	result.body=-d*3.0+Vector2(0,2)
	result.scale=Vector2(1.1,0.87)
	result.hand=Vector2(0,-12)+d*9.0
	result.support_hand=result.hand-side*7.0
	return result

# The active window is already live from its first tick. These are
# presentation poses only: draw the shaft forward into a planted grip,
# hold it on the locked axis, then ease back toward carry. The physical
# reach/tell never depend on these keyframes.
const SPEAR_INTERCEPT_CONTACT_TIME:=0.18

static func spear_intercept(aim: Vector2,progress:=0.0) -> Dictionary:
	var d:=aim.normalized() if aim.is_finite() and not aim.is_zero_approx() else Vector2.DOWN
	var t:=clampf(progress,0.0,1.0)
	var plant:=smoothstep(0.0,0.24,t)
	var relax:=smoothstep(0.74,1.0,t)
	var load:=plant*(1.0-relax)
	var p:=sample(IDLE,d,0.0)
	p.action=&"spear_intercept"
	p.spear_focused=false
	p.body=-d*3.0*load+Vector2(0,2.0*load)
	p.scale=Vector2(1.0+0.04*load,1.0-0.10*load)
	var extension:=lerpf(lerpf(4.0,11.0,plant),9.0,relax)
	p.hand=Vector2(0,lerpf(-14.0,-11.0,plant))+d*extension
	p.weapon_angle=d.angle()
	p.support_hand=p.hand-d*8.0
	return p

# Only confirmed interception selects this pose, using the existing
# impact age. Compress the shaft into the hands, rebound once, then
# return to the normal carry. No translation of the collision body.
static func spear_intercept_contact(aim: Vector2,progress: float) -> Dictionary:
	var d:=aim.normalized() if aim.is_finite() and not aim.is_zero_approx() else Vector2.DOWN
	var t:=clampf(progress,0.0,1.0)
	var p:=sample(IDLE,d,0.0)
	p.action=&"spear_intercept_contact"
	p.spear_focused=false
	var release:=smoothstep(0.0,0.38,t)
	var settle:=smoothstep(0.38,1.0,t)
	var extension:=lerpf(lerpf(3.0,11.0,release),9.0,settle)
	var compression:=1.0-smoothstep(0.0,0.70,t)
	var flex:=0.10*sin(TAU*t)*(1.0-t)
	p.body=-d*4.0*compression+Vector2(0,2.0*compression)
	p.scale=Vector2(1.0+0.07*compression,1.0-0.12*compression)
	p.hand=Vector2(0,-11)+d*extension
	p.weapon_angle=d.angle()+flex
	p.support_hand=p.hand-Vector2.from_angle(p.weapon_angle)*8.0
	return p

# Two distinct axe arcs: an ordinary lateral swing and a focused
# overhead blow. The preparation ends at the actual combat contact;
# recovery samples the follow-through, never a second collision.
static func axe(action: StringName,aim: Vector2,progress: float) -> Dictionary:
	if action in [&"hammer_load",&"hammer_leap",&"hammer_land"]: return hammer(action,aim,progress)
	if action in [&"hammer_finish_load",&"hammer_finish_recover"]: return hammer_finish(action,aim,progress)
	var t:=clampf(progress,0.0,1.0)
	var d:=aim.normalized() if aim.is_finite() and not aim.is_zero_approx() else Vector2.DOWN
	var heavy:=action in [&"axe_focus_load",&"axe_focus_recover"]
	var loading:=action in [&"axe_load",&"axe_focus_load"]
	var ease:=smoothstep(0.0,1.0,t)
	var p:=sample(IDLE,d,0.0)
	p.action=action
	p.aim=d
	p.progress=t
	p.preparing=loading
	p.axe_heavy=heavy
	var arc: float
	if loading:
		if heavy:
			arc=lerpf(0.0,-2.15,ease)
			p.body=-d*4.0*ease
			p.hand=Vector2(0,-12)+Vector2.from_angle(d.angle()+arc)*9.0+Vector2(0,-5.0*ease)
		else:
			# Wind up, then actually sweep through the contact direction.
			# End at the exact first recovery pose rather than snapping.
			var load:=smoothstep(0.0,0.65,t)
			var release:=smoothstep(0.65,1.0,t)
			arc=lerpf(-1.65*load,0.0,release)
			p.body=(-d*2.5*load).lerp(d*2.0,release)
			p.hand=Vector2(0,-11.0-load*(1.0-release))+Vector2.from_angle(d.angle()+arc)*lerpf(9.0,11.0,release)
	else:
		# First rendered frame after contact points through the target.
		# Follow through and settle naturally back into the idle silhouette.
		arc=sin(PI*t)*(1.20 if heavy else 1.05)
		p.body=d*(3.5 if heavy else 2.0)*(1.0-ease)+Vector2(0,2.0*sin(PI*t))
		p.hand=Vector2(0,-11)+Vector2.from_angle(d.angle()+arc)*(9.0+(4.0 if heavy else 2.0)*(1.0-ease))
	p.angle=arc*0.10
	p.weapon_angle=d.angle()+arc
	p.support_hand=p.hand-Vector2.from_angle(p.weapon_angle)*5.0
	return p

# The normal second stroke has its own overhead lift and low follow-through.
# It never samples the Q landing ring or leap.
static func hammer_finish(action: StringName,aim: Vector2,progress: float) -> Dictionary:
	var d:=aim.normalized() if aim.is_finite() and not aim.is_zero_approx() else Vector2.DOWN
	var t:=clampf(progress,0.0,1.0)
	var p:=sample(IDLE,d,0.0)
	p.action=action
	p.axe_heavy=true
	p.aim=d
	p.progress=t
	p.preparing=action==&"hammer_finish_load"
	var arc:=0.0
	var grip:=5.0
	if action==&"hammer_finish_load":
		# Start from the first follow-through endpoint. Raise both hands
		# clearly overhead before a faster, weighty downward contact.
		var lift:=smoothstep(0.0,0.68,t)
		var fall:=smoothstep(0.68,1.0,t)
		arc=lerpf(-2.0*lift,0.25,fall)
		p.body=-d*3.0*lift+d*7.0*fall+Vector2(0,4.0*fall)
		p.hand=Vector2(0,-11)+d*lerpf(9.0,3.0,lift)+Vector2(0,-14.0*lift)+d*11.0*fall+Vector2(0,21.0*fall)
		grip=5.0+2.0*lift
	else:
		var settle:=smoothstep(0.12,1.0,t)
		arc=0.25*(1.0-settle)
		p.body=(d*4.0+Vector2(0,4.0))*(1.0-settle)
		p.hand=Vector2(0,-11)+d*lerpf(14.0,9.0,settle)+Vector2(0,7.0*(1.0-settle))
		grip=7.0-2.0*settle
	p.weapon_angle=d.angle()+arc
	p.angle=arc*0.10
	p.support_hand=p.hand-Vector2.from_angle(p.weapon_angle)*grip
	return p

# New hammer pose phases, sampled from the same committed Q clock.
static func hammer(action: StringName,aim: Vector2,progress: float) -> Dictionary:
	var d:=aim.normalized() if aim.is_finite() and not aim.is_zero_approx() else Vector2.DOWN
	var t:=clampf(progress,0.0,1.0)
	var p:=sample(IDLE,d,0.0)
	p.action=action
	p.axe_heavy=true
	p.aim=d
	p.progress=t
	p.preparing=action!=&"hammer_land"
	var arc:=0.0
	if action==&"hammer_load":
		var load:=smoothstep(0.0,1.0,t)
		p.body=-d*3.0*load+Vector2(0,3.0*load)
		p.scale=Vector2(1.0,1.0-0.08*load)
		arc=-2.05*load
		p.hand=Vector2(0,-12)-d*4.0*load+Vector2(0,-8.0*load)
	elif action==&"hammer_leap":
		var height:=12.0*sin(PI*t)
		var land:=smoothstep(0.55,1.0,t)
		p.body=Vector2(0,-height)+d*2.0
		arc=lerpf(-2.05,0.35,land)
		p.hand=Vector2(0,-20-height)+d*lerpf(-4.0,12.0,land)+Vector2(0,16.0*land)
	else:
		var settle:=smoothstep(0.0,1.0,t)
		arc=0.35*(1.0-settle)
		p.body=d*3.0*(1.0-settle)+Vector2(0,4.0*(1.0-settle))
		p.hand=Vector2(0,-11)+d*lerpf(14.0,9.0,settle)+Vector2(0,7.0*(1.0-settle))
		p.hammer_landing=t
	p.weapon_angle=d.angle()+arc
	p.angle=arc*0.09
	p.support_hand=p.hand-Vector2.from_angle(p.weapon_angle)*7.0
	return p

# The spear is a linear two-handed thrust, rather than a sword sweep.
# Contact is the first frame of the recovery phase. The longer focused
# extension is visual only; combat supplies the true range and hit.
static func spear(action: StringName,aim: Vector2,progress: float) -> Dictionary:
	if action==&"spear_flurry": return spear_flurry(aim,progress)
	if action in [&"spear_finish_load",&"spear_finish_recover"]: return spear_finish(action,aim,progress)
	var t:=clampf(progress,0.0,1.0)
	var d:=aim.normalized() if aim.is_finite() and not aim.is_zero_approx() else Vector2.DOWN
	var focused:=action in [&"spear_focus_load",&"spear_focus_recover"]
	var loading:=action in [&"spear_load",&"spear_focus_load"]
	var p:=sample(IDLE,d,0.0)
	p.action=action
	p.aim=d
	p.progress=t
	p.preparing=loading
	p.spear_focused=focused
	var contact_reach := 34.0 if focused else 23.0
	var contact_shift := 4.0 if focused else 2.5
	var extension: float
	if loading:
		var loaded := smoothstep(0.0, 0.58, t)
		var thrust := smoothstep(0.64, 1.0, t)
		extension = lerpf(lerpf(9.0, -3.0 if focused else 2.0, loaded), contact_reach, thrust)
		p.body = d * lerpf(-loaded * (3.0 if focused else 1.5), contact_shift, thrust)
	else:
		var settle:=smoothstep(0.12,1.0,t)
		extension = lerpf(contact_reach, 9.0, settle)
		p.body = d * contact_shift * (1.0 - settle)
	p.hand=Vector2(0,-11)+d*extension
	p.support_hand=p.hand-d*8.0
	p.weapon_angle=d.angle()
	return p

# Normal follow-up starts at the previous neutral recovery pose, draws
# back and fully extends at committed contact. No movement of collision body.
static func spear_finish(action: StringName,aim: Vector2,progress: float) -> Dictionary:
	var d:=aim.normalized() if aim.is_finite() and not aim.is_zero_approx() else Vector2.DOWN
	var t:=clampf(progress,0.0,1.0)
	var p:=sample(IDLE,d,0.0)
	p.action=action
	p.aim=d
	p.progress=t
	p.preparing=action==&"spear_finish_load"
	p.spear_focused=false
	var extension:=9.0
	var shift:=0.0
	if action==&"spear_finish_load":
		var pull:=smoothstep(0.0,0.55,t)
		var thrust:=smoothstep(0.55,1.0,t)
		extension=lerpf(lerpf(9.0,-5.0,pull),35.0,thrust)
		shift=lerpf(-3.0*pull,5.0,thrust)
	else:
		var settle:=smoothstep(0.10,1.0,t)
		extension=lerpf(35.0,9.0,settle)
		shift=5.0*(1.0-settle)
	p.hand=Vector2(0,-11)+d*extension
	p.body=d*shift
	p.support_hand=p.hand-d*8.0
	p.weapon_angle=d.angle()
	return p

# Three readable extensions on the same contact timeline as damage.
static func spear_flurry(aim: Vector2,progress: float) -> Dictionary:
	var d:=aim.normalized() if aim.is_finite() and not aim.is_zero_approx() else Vector2.DOWN
	var time:=clampf(progress,0.0,1.0)*Spear.DURATION
	var p:=sample(IDLE,d,0.0)
	p.action=&"spear_flurry"
	p.spear_focused=true
	var extension:=9.0
	var shift:=0.0
	var previous_contact:=0.0
	var previous_peak:=9.0
	var previous_shift:=0.0
	for i in range(3):
		var contact: float=Spear.CONTACTS[i]
		var peak:=26.0+4.0*i
		var impact_shift:=2.0+float(i)
		if time<=contact+Spear.EPS or i==2:
			var elapsed:=maxf(0.0,time-previous_contact)
			var pull_time:=0.16 if i==0 else 0.065
			var pull:=smoothstep(0.0,pull_time,elapsed)
			var thrust:=smoothstep(pull_time,contact-previous_contact,elapsed)
			extension=lerpf(lerpf(previous_peak,-3.0,pull),peak,thrust)
			shift=lerpf(lerpf(previous_shift,-2.5,pull),impact_shift,thrust)
			break
		previous_contact=contact
		previous_peak=peak
		previous_shift=impact_shift
	p.hand=Vector2(0,-11)+d*extension
	p.body=d*shift
	p.support_hand=p.hand-d*8.0
	p.weapon_angle=d.angle()
	return p

# A compact one-hand attack. Ordinary contact is immediate; the focused
# pose pulls the elbow back before its committed contact. No visual timer
# decides damage or moves the collision body.
static func dagger(action: StringName,aim: Vector2,progress: float) -> Dictionary:
	if action in [&"dagger_rush",&"dagger_pair_recover",&"dagger_strike",&"dagger_left_strike",&"dagger_crosscut",IDLE]: return dagger_pair(action,aim,progress)
	var t:=clampf(progress,0.0,1.0)
	var d:=aim.normalized() if aim.is_finite() and not aim.is_zero_approx() else Vector2.DOWN
	var p:=sample(IDLE,d,0.0)
	var focused:=action!=&"dagger_strike"
	var loading:=action==&"dagger_focus_load"
	var eased:=smoothstep(0.0,1.0,t)
	p.action=action
	p.dagger_focused=focused
	var arc:=0.0
	var reach: float
	if loading:
		reach=lerpf(9.0,-4.0,eased)
		arc=-0.45*eased
		p.body=-d*2.0*eased
	else:
		reach=lerpf(17.0 if focused else 13.0,9.0,eased)
		arc=sin(PI*t)*(0.32 if focused else 0.65)
		p.body=d*(2.4 if focused else 1.4)*(1.0-eased)
	p.hand=Vector2(0,-11)+Vector2.from_angle(d.angle()+arc)*reach
	p.weapon_angle=d.angle()+arc
	p.angle=arc*0.08
	return p

# Two actual hand anchors drive both blades. For new Q, the first and
# second extensions peak at the authoritative contact boundaries.
static func dagger_pair(action: StringName,aim: Vector2,progress: float) -> Dictionary:
	var t:=clampf(progress,0.0,1.0)
	var d:=aim.normalized() if aim.is_finite() and not aim.is_zero_approx() else Vector2.DOWN
	var side:=d.orthogonal()
	var p:=sample(IDLE,d,0.0)
	p.action=action
	p.dagger_pair=true
	p.dagger_focused=action in [&"dagger_rush",&"dagger_pair_recover"]
	var first:=8.0
	var second:=5.0
	var first_side:=5.0
	var second_side:=-6.0
	var shift:=0.0
	var angle1:=0.15
	var angle2:=-0.55
	if action==&"dagger_strike":
		var settle:=smoothstep(0.0,1.0,t)
		first=lerpf(18.0,8.0,settle)
		angle1=lerpf(0.0,0.15,settle)+sin(PI*t)*0.5
		shift=2.0*(1.0-settle)
	elif action==&"dagger_left_strike":
		var settle:=smoothstep(0.0,1.0,t)
		first=lerpf(5.0,8.0,settle)
		second=lerpf(19.0,5.0,settle)
		angle2=lerpf(0.0,-0.55,settle)-sin(PI*t)*0.5
		shift=2.0*(1.0-settle)
	elif action==&"dagger_crosscut":
		var time:=t*Dagger.THIRD_DURATION
		if time<Dagger.THIRD_TELL:
			# Show the actual short load and then both blades cutting
			# inward; the inward crossing peaks at the contact clock.
			var load_weight:=smoothstep(0.0,Dagger.THIRD_TELL*0.5,time)
			var strike_weight:=smoothstep(Dagger.THIRD_TELL*0.5,Dagger.THIRD_TELL,time)
			first=lerpf(lerpf(8.0,-1.0,load_weight),17.0,strike_weight)
			second=lerpf(lerpf(5.0,-1.0,load_weight),17.0,strike_weight)
			first_side=lerpf(lerpf(5.0,10.0,load_weight),-3.0,strike_weight)
			second_side=lerpf(lerpf(-6.0,-10.0,load_weight),3.0,strike_weight)
			angle1=lerpf(lerpf(0.15,0.8,load_weight),-0.55,strike_weight)
			angle2=lerpf(lerpf(-0.55,-0.8,load_weight),0.55,strike_weight)
			shift=lerpf(-2.0*load_weight,3.0,strike_weight)
		else:
			var settle:=smoothstep(Dagger.THIRD_TELL,Dagger.THIRD_DURATION,time)
			first=lerpf(17.0,8.0,settle)
			second=lerpf(17.0,5.0,settle)
			first_side=lerpf(-3.0,5.0,settle)
			second_side=lerpf(3.0,-6.0,settle)
			angle1=lerpf(-0.55,0.15,settle)
			angle2=lerpf(0.55,-0.55,settle)
			shift=3.0*(1.0-settle)
	elif action==&"dagger_rush":
		var time:=t*Dagger.DURATION
		if time<=Dagger.PREPARE:
			var pull:=smoothstep(0.0,Dagger.PREPARE,time)
			first=lerpf(8.0,-3.0,pull)
			second=lerpf(5.0,-2.0,pull)
			shift=-2.0*pull
			angle1=lerpf(0.15,0.7,pull)
			angle2=lerpf(-0.55,-0.9,pull)
		elif time<=Dagger.FIRST:
			var thrust:=smoothstep(Dagger.PREPARE,Dagger.FIRST,time)
			first=lerpf(-3.0,18.0,thrust)
			second=lerpf(-2.0,2.0,thrust)
			shift=lerpf(-2.0,4.0,thrust)
			angle1=lerpf(0.7,0.0,thrust)
			angle2=lerpf(-0.9,-0.6,thrust)
		else:
			var follow:=smoothstep(Dagger.FIRST,Dagger.DURATION,time)
			first=lerpf(18.0,4.0,follow)
			second=lerpf(2.0,19.0,follow)
			shift=lerpf(4.0,5.0,follow)
			angle1=lerpf(0.0,0.5,follow)
			angle2=lerpf(-0.6,0.0,follow)
	elif action==&"dagger_pair_recover":
		var settle:=smoothstep(0.0,1.0,t)
		first=lerpf(4.0,8.0,settle)
		second=lerpf(19.0,5.0,settle)
		shift=5.0*(1.0-settle)
		angle1=lerpf(0.5,0.15,settle)
		angle2=lerpf(0.0,-0.55,settle)
	p.body=d*shift
	p.hand=Vector2(0,-11)+d*first+side*first_side
	p.support_hand=Vector2(0,-11)+d*second+side*second_side
	p.weapon_angle=d.angle()+angle1
	p.offhand_angle=d.angle()+angle2
	return p

# Upright, low lateral footwork: both blades remain ready. The actual
# collision body is driven by the shared physical evade timeline.
static func dagger_sidestep(aim: Vector2,lateral: Vector2,progress: float) -> Dictionary:
	var d:=aim.normalized() if aim.is_finite() and not aim.is_zero_approx() else Vector2.DOWN
	var side:=lateral.normalized() if lateral.is_finite() else Vector2.ZERO
	var t:=clampf(progress,0.0,1.0)
	var lean:=sin(PI*t)
	var p:=dagger_pair(IDLE,d,0.0)
	p.action=&"dagger_sidestep"
	p.body=side*3.0*lean+Vector2(0,2.0*lean)
	p.scale=Vector2(1.0+0.10*lean,1.0-0.15*lean)
	p.angle=side.x*0.12*lean
	p.hand=Vector2(0,-11)+d*8.0+d.orthogonal()*7.0
	p.support_hand=Vector2(0,-11)+d*5.0-d.orthogonal()*7.0
	return p

static func sample(action: StringName, aim: Vector2, progress: float) -> Dictionary:
	var t:=clampf(progress,0.0,1.0)
	var d:=aim.normalized() if not aim.is_zero_approx() and aim.is_finite() else Vector2.DOWN
	var side:=d.orthogonal()
	var result:={"action":action,"body":Vector2.ZERO,"scale":Vector2.ONE,"angle":0.0,"hand":Vector2(0,-11)+d*9.0,"weapon_angle":d.angle(),"roll":false}
	match action:
		SWORD:
			# The existing immediate impact is the contact key, followed by a
			# fast follow-through and a slower return to the idle stance.
			var contact:=sin(PI*minf(t*1.6,1.0))
			var sweep:=lerpf(0.0,1.35,smoothstep(0.0,0.38,t))-1.35*smoothstep(0.38,1.0,t)
			result.body=d*(2.0*(1.0-t))+side*(contact*1.5)
			result.angle=sweep*0.13
			result.hand=Vector2(0,-11)+Vector2.from_angle(d.angle()+sweep)*(9.0+3.0*(1.0-t))
			result.weapon_angle=d.angle()+sweep
		GUARD:
			result.body=-d*2.0+Vector2(0,2)
			result.scale=Vector2(1.08,0.90)
			result.hand=Vector2(0,-12)+d*9.0
			result.weapon_angle=d.angle()+PI*0.5
		SPECIAL:
			var load_weight:=smoothstep(0.0,0.75,t)
			result.body=-d*(3.0*load_weight)+Vector2(0,2.0*load_weight)
			result.angle=-0.14*load_weight
			result.hand=Vector2(0,-12)-d*(4.0+6.0*load_weight)
			result.weapon_angle=d.angle()-1.85*load_weight
		ROLL:
			# Crouch, shoulder-led tumble, then extend the legs to stand.
			# Articulated limbs replace the old single rotating square body.
			result.roll=true
			var sign_x:=1.0 if d.x>=0.0 else -1.0
			result.angle=TAU*smoothstep(0.10,0.90,t)*sign_x
			var tuck:=sin(PI*t)
			result.body=Vector2(0,-10.0+2.0*tuck)
			result.scale=Vector2(1.0,lerpf(1.0,0.90,tuck))
			result.hand=Vector2(0,-8)
			result.roll_side=sign_x
			result.joints=roll_joints(t)
		GOBLIN:
			# Preparation pulls the club and shoulder back; contact and
			# follow-through are sampled separately from the actual swing.
			var load_weight:=smoothstep(0.0,0.9,t)
			result.body=-d*(3.0*load_weight)+Vector2(0,2.0*load_weight)
			result.angle=-0.13*load_weight
			result.scale=Vector2(1.0,1.0-0.08*load_weight)
			result.hand=Vector2(0,-12)+d*4.0-side*(5.0+5.0*load_weight)
			result.weapon_angle=d.angle()-1.65*load_weight
		GOBLIN_HEAVY:
			# Raise the club above the shoulder and shift body weight back.
			var load_weight:=smoothstep(0.0,0.75,t)
			result.body=-d*(4.0*load_weight)+Vector2(0,1.5*load_weight)
			result.scale=Vector2(1.0,1.0+0.06*load_weight)
			result.angle=-0.16*load_weight
			result.hand=Vector2(0,-12)-d*(3.0*load_weight)+Vector2(0,-9.0*load_weight)
			result.weapon_angle=d.angle()-2.15*load_weight
		GOBLIN_EVADE:
			# Bend the knees before the committed diagonal step; rise in
			# recovery. Club stays tucked rather than drawing a floor cue.
			var crouch:=sin(PI*t)
			result.body=-d*(2.0*crouch)+Vector2(0,3.0*crouch)
			result.scale=Vector2(1.0+0.07*crouch,1.0-0.18*crouch)
			result.angle=-0.18*crouch
			result.hand=Vector2(0,-10)-d*(4.0*crouch)+side*3.0
			result.weapon_angle=d.angle()-1.10*crouch
		GOBLIN_HEAVY_IMPACT:
			# Contact is forward; unwind without a second impact clock.
			var weight:=1.0-smoothstep(0.0,1.0,t)
			var sweep:=0.9*sin(PI*t)
			result.body=d*4.0*weight+side*sweep*2.0
			result.angle=sweep*0.16
			result.hand=Vector2(0,-11)+Vector2.from_angle(d.angle()+sweep)*(9.0+6.0*weight)
			result.weapon_angle=d.angle()+sweep
	return result

# Side-view joints around the waist in the same pixel proportions as
# the ordinary standing character; geometry is visual-only.
static func roll_joints(progress: float) -> Dictionary:
	var t:=clampf(progress,0.0,1.0)
	var tuck:=smoothstep(0.0,0.30,t)*(1.0-smoothstep(0.70,1.0,t))
	return {
		"head":Vector2(0,-15).lerp(Vector2(6,-9),tuck),
		"shoulder":Vector2(0,-8).lerp(Vector2(3,-5),tuck),
		"hip":Vector2(0,1).lerp(Vector2(-3,1),tuck),
		"back_elbow":Vector2(-5,-4).lerp(Vector2(-1,-1),tuck),
		"back_hand":Vector2(-5,1).lerp(Vector2(5,1),tuck),
		"front_elbow":Vector2(5,-4).lerp(Vector2(8,-2),tuck),
		"front_hand":Vector2(5,1).lerp(Vector2(8,3),tuck),
		"back_knee":Vector2(-3,5).lerp(Vector2(3,7),tuck),
		"back_foot":Vector2(-3,10).lerp(Vector2(-2,8),tuck),
		"front_knee":Vector2(3,5).lerp(Vector2(8,6),tuck),
		"front_foot":Vector2(3,10).lerp(Vector2(4,10),tuck)
	}

# Hammer geometry is sampled from the same authoritative attack phase
# as combat. Hand, shaft and stone head remain connected in every pose.
static func guardian_attack(mode: float,action: StringName,aim: Vector2,progress: float) -> Dictionary:
	var d:=aim.normalized() if aim.is_finite() and not aim.is_zero_approx() else Vector2.DOWN
	var t:=clampf(progress,0.0,1.0)
	var hand:=Vector2(0,-15)+d*10.0
	var head:=Vector2(0,-28)+d*22.0
	var body:=Vector2.ZERO
	var lean:=0.0
	if action==&"prepare":
		if mode==2.0:
			hand=Vector2(0,-15-13.0*smoothstep(0.0,0.9,t))
			head=hand+Vector2(0,-20)
			body=Vector2(0,-2.0*t)
		elif mode in [3.0,4.0]:
			hand=Vector2(0,-12)+d*11.0
			head=hand+d*(16.0+3.0*t)
			body=Vector2(0,4.0*t)
			lean=-d.x*0.16*t
		else:
			var back:=d.rotated(-lerpf(0.50,1.50,smoothstep(0.0,0.9,t)))
			hand=Vector2(0,-15)+back*12.0
			head=hand+back*21.0
			lean=-d.x*0.12*t
	elif action==&"impact":
		if mode==2.0:
			hand=Vector2(0,-8)
			head=Vector2(0,0)+d*18.0
			body=Vector2(0,4.0*(1.0-t))
		elif mode in [3.0,4.0]:
			hand=Vector2(0,-12)+d*14.0
			head=hand+d*lerpf(21.0,12.0,t)
		else:
			var strike:=d.rotated(1.2*smoothstep(0.0,1.0,t))
			hand=Vector2(0,-13)+strike*13.0
			head=hand+strike*22.0
	elif action==&"charge":
		body=Vector2(0,4.0)
		lean=d.x*0.19
		hand=Vector2(0,-11)+d*12.0
		head=hand+d*21.0
	elif action==&"recover":
		var rest:=sin(PI*clampf(0.15+t*0.85,0.0,1.0))
		body=Vector2(0,3.0*rest)
		hand=Vector2(0,-11)+d*8.0
		head=hand+Vector2(0,14.0)+d*10.0
	var shaft:=(head-hand).normalized()
	if shaft.is_zero_approx(): shaft=Vector2.UP
	return {"action":action,"mode":mode,"aim":d,"progress":t,"body":body,"angle":lean,"hand":hand,"support":hand+shaft*8.0,"head":head,"shaft":shaft}
