extends Node

const Actor = preload("res://actor.gd")

var actor: Actor
var route: PackedVector2Array
var start_hour: float
var end_hour: float
var at_work: bool:
	get:
		return actor.position.distance_squared_to(route[-1]) < 1.0

var _waypoint := 0

func advance(hour: float, delta: float) -> void:
	var working := hour >= start_hour and hour < end_hour
	var destination := route[_waypoint]
	if actor.position.distance_squared_to(destination) < 0.25:
		var end_index := route.size() - 1 if working else 0
		if _waypoint == end_index:
			actor.drive(Vector2.ZERO, 0.0, delta)
			return
		_waypoint += 1 if working else -1
		destination = route[_waypoint]
	var offset := destination - actor.position
	actor.drive(offset.normalized(), minf(45.0, offset.length() / delta), delta)
