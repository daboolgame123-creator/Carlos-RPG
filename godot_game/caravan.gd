extends RefCounted

## Authoritative lightweight road travel. Views copy position; terrain streaming,
## collision gates and the player's location never advance or stop this model.
const SPEED := 45.0
const CAPACITY := 8
const QUOTE_MAX_AGE := 48.0

var id: StringName
var title := ""
var position := Vector2.ZERO
var inventory: Dictionary = {}
var copper := 60
var food := 2
var hunger := 0.0
var last_need := 7.7
var village: StringName
var destination: StringName
var traveling := false
var arrival_pending := false
var route := PackedVector2Array()
var waypoint := 0
var quotes: Dictionary = {}
var costs: Dictionary = {}
var last_plan: Dictionary = {}
var next_decision := 7.7
var journeys := 0
var sales := 0
var purchases := 0
var profit := 0
var distance_traveled := 0.0

func configure(identifier: StringName, name: String, origin: StringName, spot: Vector2, goods: Array[StringName], hour: float) -> void:
	id = identifier
	title = name
	village = origin
	destination = origin
	position = spot
	last_need = hour
	next_decision = hour
	for item in goods:
		inventory[item] = 0
		costs[item] = 0

func begin_journey(target: StringName, path: PackedVector2Array) -> bool:
	if traveling or path.size() < 2 or position.distance_to(path[0]) > 0.1:
		return false
	destination = target
	route = path.duplicate()
	waypoint = 1
	traveling = true
	arrival_pending = false
	journeys += 1
	return true

func advance(delta: float) -> void:
	if not traveling or delta <= 0.0:
		return
	var remaining := delta * SPEED
	while remaining > 0.0 and traveling:
		var distance := position.distance_to(route[waypoint])
		var step := minf(distance, remaining)
		position = position.move_toward(route[waypoint], step)
		distance_traveled += step
		remaining -= step
		if step >= distance:
			if waypoint == route.size() - 1:
				traveling = false
				village = destination
				arrival_pending = true
			else:
				waypoint += 1

func load_size() -> int:
	var quantity := 0
	for amount in inventory.values():
		quantity += amount
	return quantity

func observe(local: Dictionary, demand: Dictionary, hour: float) -> void:
	quotes[village] = {"hour": hour, "buy": local.buy.duplicate(), "sell": local.sell.duplicate(),
		"stock": local.stock.duplicate(), "demand": demand.duplicate()}

func knows(place: StringName, hour: float) -> bool:
	return quotes.has(place) and hour >= quotes[place].hour and hour - quotes[place].hour <= QUOTE_MAX_AGE
