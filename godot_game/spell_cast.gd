extends RefCounted
## A single bounded cast through the shared attack boundary. Mana is paid
## at accepted preparation; canceling a prepared cast does not restore it.
const Attack=preload("res://attack_contract.gd")
const DATA: Dictionary={
	&"spark":{"label":"شرارة","strategy":&"ray","mana":24.0,"tell":0.38,"recovery":0.24,"range":170.0,"damage":{&"fire":2,&"magic":1},"color":Color("#ffae64")},
	&"mend":{"label":"ترميم","strategy":&"self_heal","mana":28.0,"tell":0.45,"recovery":0.24,"range":0.0,"heal":2,"color":Color("#87efb8")},
}
var clock: Dictionary={}

func busy() -> bool: return not clock.is_empty()

func preparing() -> bool:
	return busy() and float(clock.age)<float(DATA[clock.id].tell)

func start(id: StringName, aim: Vector2, pool: RefCounted) -> bool:
	if busy() or not DATA.has(id) or not aim.is_finite() or aim.is_zero_approx(): return false
	if not pool.spend_mana(DATA[id].mana): return false
	clock={"id":id,"age":0.0,"aim":aim.normalized()}
	return true

func interrupt() -> bool:
	if not preparing(): return false
	clock.clear()
	return true

func clear() -> void: clock.clear()

func advance(delta: float) -> Dictionary:
	if not busy() or not is_finite(delta) or delta<=0.0: return {}
	var def: Dictionary=DATA[clock.id]
	var before: float=clock.age
	var after:=before+delta
	var event: Dictionary={}
	if Attack.crosses_contact(before,after,def.tell):
		event={"id":clock.id,"aim":clock.aim}
	if after>=def.tell+def.recovery: clear()
	else: clock.age=after
	return event

static func valid(data: Variant) -> bool:
	if not data is Dictionary or data.size()!=3 or not data.get("id") is StringName or not DATA.has(data.id): return false
	var def: Dictionary=DATA[data.id]
	return (data.get("age") is int or data.get("age") is float) and is_finite(float(data.age)) and data.age>=0.0 and data.age<def.tell+def.recovery \
		and data.get("aim") is Vector2 and data.aim.is_finite() and absf(data.aim.length()-1.0)<0.001
