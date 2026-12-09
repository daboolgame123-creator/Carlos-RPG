extends RefCounted
## Transient render-only response to confirmed damage. No collision, HP, AI,
## hit timers, global time scale or persistence changes.
const NORMAL:=&"normal"
const HEAVY:=&"heavy"
const ARMOR:=&"armor"
const PROFILES:={
	NORMAL:{"duration":0.24,"recoil_duration":0.14,"recoil":3.0,"tint":Color("#ffe2c9"),"spark":Color("#ffda98"),"particles":5},
	HEAVY:{"duration":0.30,"recoil_duration":0.20,"recoil":6.0,"tint":Color("#fff0c8"),"spark":Color("#fff1b9"),"particles":7},
	ARMOR:{"duration":0.22,"recoil_duration":0.12,"recoil":1.5,"tint":Color("#d8e8eb"),"spark":Color("#d2edff"),"particles":6},
}
var kind: StringName=&""
var direction:=Vector2.ZERO
var elapsed:=0.0
var mass_factor:=1.0
var seen:=false
# Only the normal sword pilot requests the additional goblin body reaction.
var sword_reaction:=false
# Set only on confirmed spear interception; never serialized.
var spear_intercept_aim:=Vector2.ZERO

func active() -> bool: return kind!=&""

func begin(away: Vector2, style: StringName, mass:=1.0) -> void:
	seen=true
	sword_reaction=false
	spear_intercept_aim=Vector2.ZERO
	kind=style if PROFILES.has(style) else NORMAL
	direction=away.normalized() if away.is_finite() and not away.is_zero_approx() else Vector2.ZERO
	mass_factor=clampf(mass,0.0,1.0) if is_finite(mass) else 1.0
	elapsed=0.0

func clear() -> void:
	sword_reaction=false
	spear_intercept_aim=Vector2.ZERO
	kind=&""
	direction=Vector2.ZERO
	elapsed=0.0

func advance(delta: float) -> bool:
	if not active() or not is_finite(delta) or delta<=0.0: return false
	elapsed+=delta
	if elapsed>=float(PROFILES[kind].duration): clear()
	return true

func progress() -> float:
	return clampf(elapsed/float(PROFILES[kind].duration),0.0,1.0) if active() else 1.0

func offset() -> Vector2:
	if not active(): return Vector2.ZERO
	# Fast recoil, smooth return; purely a drawing translation.
	# Keep the previous short recoil envelope. Longer readability comes
	# from the tint and sparks, not a longer apparent displacement.
	var t:=clampf(elapsed/float(PROFILES[kind].recoil_duration),0.0,1.0)
	var weight:=lerpf(1.0,0.0,smoothstep(0.06,1.0,t))
	return direction*float(PROFILES[kind].recoil)*mass_factor*weight

func sword_lean() -> float:
	# The target's existing hit recoil drives a short visible lean.
	# Its collision body and attack state are untouched.
	return clampf(offset().x*0.045,-0.22,0.22) if sword_reaction else 0.0

func color(base: Color, legacy_flash:=0.0) -> Color:
	if not active():
		return base.lerp(Color("#ffe2c9"),clampf(legacy_flash/0.20,0.0,1.0)*0.7) if not seen else base
	# A brief stable onset, then one smooth fade, not repeated blinking.
	var weight:=0.85*(1.0-smoothstep(0.15,0.86,progress()))
	return base.lerp(PROFILES[kind].tint,weight)

func sparks() -> Array[Dictionary]:
	var result: Array[Dictionary]=[]
	if not active() or direction.is_zero_approx(): return result
	var t:=progress()
	var count: int=PROFILES[kind].particles
	var side:=direction.orthogonal()
	for i in count:
		var spread:=float(i)-float(count-1)*0.5
		var point:=Vector2(0,-12)+direction*(5.0+t*(9.0+float(i%2)*5.0))+side*spread*(2.0+3.0*t)
		var tint: Color=PROFILES[kind].spark
		tint.a=1.0-smoothstep(0.30,1.0,t)
		result.append({"position":point.round(),"color":tint,"size":3 if kind==HEAVY and i%2==0 else 2})
	return result
