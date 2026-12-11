extends RefCounted
const Cave = preload("res://cave_interior.gd")
const POINTS := {
	&"oak": {"position":Vector2(306,306),"label":"موقد عين السنديان"},
	&"willow": {"position":Vector2(2096,-270),"label":"موقد مرج الصفصاف"}
}
const SOURCES := {&"spring_pearl": 4, &"guardian": 6}
const ESSENCE_PENDANT := 4
var state := initial()

static func initial() -> Dictionary:
	return {"v":1,"last":&"oak","visited":{},"sources":{},"essence":0,"lost":0,"spent":0,"drop":{}}

func grant(source: StringName) -> bool:
	if not SOURCES.has(source) or state.sources.has(source): return false
	state.sources[source]=true
	state.essence+=SOURCES[source]
	return true

func drop_at(position: Vector2) -> void:
	state.lost+=state.drop.get("amount",0)
	state.drop={}
	if state.essence>0:
		state.drop={"point":position,"amount":state.essence}
		state.essence=0

func take() -> bool:
	if state.drop.is_empty(): return false
	state.essence+=state.drop.amount
	state.drop={}
	return true

func spend_pendant() -> bool:
	if state.spent > 0 or state.essence < ESSENCE_PENDANT: return false
	state.essence -= ESSENCE_PENDANT
	state.spent = ESSENCE_PENDANT
	return true

static func silver_gold(copper: int) -> String:
	@warning_ignore("integer_division")
	return "%d ذهب · %d فضة · %d نحاس" % [copper / 10000,(copper / 100)%100,copper%100]

static func valid(data: Variant) -> bool:
	if not data is Dictionary or data.size()!=8 or data.get("v")!=1 or not POINTS.has(data.get("last")): return false
	for key in ["visited","sources","drop"]:
		if not data.get(key) is Dictionary: return false
	for id in data.visited:
		if not POINTS.has(id) or not data.visited[id] is bool or not data.visited[id]: return false
	if data.last != &"oak" and not data.visited.has(data.last): return false
	var issued:=0
	for id in data.sources:
		if not SOURCES.has(id) or not data.sources[id] is bool or not data.sources[id]: return false
		issued+=SOURCES[id]
	var accounted:=0
	for key in ["essence","lost","spent"]:
		if not data.get(key) is int or data[key]<0 or data[key]>issued: return false
		accounted+=data[key]
	if data.spent not in [0,ESSENCE_PENDANT]: return false
	if not data.drop.is_empty():
		if data.drop.size()!=2 or not data.drop.get("point") is Vector2 or not data.drop.point.is_finite(): return false
		if not data.drop.get("amount") is int or data.drop.amount<1 or data.drop.amount>issued: return false
		accounted+=data.drop.amount
	return accounted==issued
