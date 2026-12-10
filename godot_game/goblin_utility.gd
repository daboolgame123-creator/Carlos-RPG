extends RefCounted
## Pure decision layer. No scene, input, future motion or wall-clock access.
## Scores are preferences, not probabilities. Zero means unavailable.
const Tactics=preload("res://goblin_tactics.gd")
const QUICK:=&"quick"
const HEAVY:=&"heavy"
const PRESS:=&"press"
const GUARD:=&"guard"
const EVADE:=&"evade"
const FLANK:=&"flank"
const WITHDRAW:=&"withdraw"
const REACTIVE:=&"reactive_guard"
const RUSH:=&"rush"
const CHAIN:=&"chain"
const COUNTER:=&"counter"
const TIE:=0.025
const LABELS:={QUICK:"ضربة سريعة",HEAVY:"ضربة ثقيلة",PRESS:"ضغط واقتراب",GUARD:"صد",EVADE:"تفادٍ",FLANK:"مناورة جانبية",WITHDRAW:"انسحاب قصير",REACTIVE:"صد بعد إصابة",RUSH:"اندفاع اقتراب",CHAIN:"ضربة ثانية",COUNTER:"استغلال تعافي السيف"}

static func attack_scores(previous: float,distance: float,health: float,closing_speed: float,front: bool,opening:=false) -> Dictionary:
	var q:=0.62
	var h:=0.0
	# First engagement and post-stagger response remain the established quick
	# tell. Never select a heavy attack outside its actual physical reach.
	if previous!=Tactics.LEGACY and distance<=38.0:
		h=0.50+(0.20 if Tactics.attack_mode(previous)==Tactics.QUICK else 0.0)
		h+=0.13 if distance<=34.0 else -0.13
		if not front and absf(closing_speed)<20.0: h+=0.08
		if health<=0.43: h-=0.13
		if closing_speed< -20.0: h-=0.20
	if Tactics.attack_mode(previous)==Tactics.HEAVY: q+=0.10
	if closing_speed>Tactics.PURSUIT_SPEED: q+=0.10
	elif closing_speed< -20.0: q+=0.25
	if health<=0.43: q+=0.17
	var counter: bool=opening and distance<=Tactics.FOLLOW_REACH and previous!=Tactics.LEGACY and previous!=Tactics.RUSH and not Tactics.defended(previous)
	return {QUICK:clampf(q,0.0,1.0) if distance<=46.0 else 0.0,HEAVY:clampf(h,0.0,1.0),COUNTER:0.97 if counter else 0.0}

static func pursuit_scores(previous: float,distance: float,closing_speed: float,path_clear: bool,kind: StringName=&"goblin") -> Dictionary:
	var eligible: bool=previous!=Tactics.RUSH and distance>=56.0 and distance<=96.0 and Tactics.rush_pressure(kind,closing_speed) and path_clear
	return {PRESS:0.60,RUSH:0.92 if eligible else 0.0}

static func chain_scores(eligible: bool) -> Dictionary:
	return {PRESS:0.60,CHAIN:0.90 if eligible else 0.0}

static func recovery_scores(distance: float,health: float,closing: bool,front: bool,recent_ready: bool,clear_escape: bool,clear_flank: bool,clear_withdraw: bool,early: bool,opening:=false) -> Dictionary:
	var result:={PRESS:0.58 if distance>43.0 else 0.46,GUARD:0.0,EVADE:0.0,FLANK:0.0,WITHDRAW:0.0,REACTIVE:0.96 if recent_ready else 0.0,COUNTER:0.0}
	# The old late-save rule: never start an action halfway through its
	# committed movement window. A confirmed-hit brace has its own clock.
	if not early: return result
	var injury:=1.0-clampf(health,0.0,1.0)
	if front and distance<=43.0: result[GUARD]=0.72+0.09*injury
	if clear_escape and distance<=Tactics.escape_distance(closing): result[EVADE]=0.84+(0.06 if closing else 0.0)
	if clear_flank and not front and not closing and distance>=24.0 and distance<=44.0: result[FLANK]=0.78
	if clear_withdraw and health<=0.43 and front and distance>=24.0 and distance<=43.0: result[WITHDRAW]=0.83+0.13*injury
	if opening and not recent_ready and distance<=Tactics.FOLLOW_REACH: result[COUNTER]=0.97
	return result

static func select(scores: Dictionary,salt: String) -> StringName:
	var high:=0.0
	for value in scores.values(): high=maxf(high,float(value))
	if high<=0.0: return &""
	var ties: Array[StringName]=[]
	for id in scores:
		if float(scores[id])>0.0 and high-float(scores[id])<=TIE: ties.append(id)
	# Bounded deterministic variation among near-equal valid actions.
	# The salt is stable observed encounter data; no global RNG or new save.
	return ties[posmod(hash(salt),ties.size())]

static func attack_mode(previous: float,choice: StringName) -> float:
	if choice==COUNTER or choice==CHAIN: return Tactics.FOLLOWUP
	var mode:=Tactics.HEAVY if choice==HEAVY else Tactics.QUICK
	return mode+2.0 if Tactics.defended(previous) else mode

static func recovery_mode(previous: float,choice: StringName) -> float:
	var kind:=Tactics.attack_mode(previous)
	match choice:
		GUARD: return kind+6.0
		EVADE: return kind+8.0
		FLANK: return kind+12.0
		WITHDRAW: return kind+14.0
		REACTIVE: return Tactics.reactive_guard_mode(previous)
	return kind+4.0

static func summary(record: Dictionary) -> String:
	if record.is_empty(): return "الذكاء: بانتظار قرار."
	var action: StringName=record.action
	var scores: Dictionary=record.scores
	var runner: StringName=&""
	var second:=0.0
	for id in scores:
		if id!=action and float(scores[id])>second:
			second=float(scores[id])
			runner=id
	var first: String="%s %.0f" % [LABELS.get(action,str(action)),float(scores[action])*100.0]
	if runner!=&"": first+=" | %s %.0f" % [LABELS[runner],second*100.0]
	return "آخر قرار: "+first
