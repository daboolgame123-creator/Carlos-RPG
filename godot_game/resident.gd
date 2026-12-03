extends Node

const Actor = preload("res://actor.gd")

var definition: Resource
var actor: Actor
var position := Vector2.ZERO
var _waypoint := 0

var at_work: bool:
	get:
		return position.distance_squared_to(definition.route[-1]) < 1.0
var at_home: bool:
	get:
		return position.distance_squared_to(definition.route[0]) < 1.0

func configure(data: Resource) -> void:
	definition = data
	position = definition.route[0]

func bind(parent: Node2D) -> void:
	if is_instance_valid(actor):
		return
	actor = preload("res://actor.tscn").instantiate()
	actor.role = definition.id
	actor.tint = definition.tint
	actor.light = definition.trim
	actor.position = position
	parent.add_child(actor)
	actor.reset_physics_interpolation()

func unbind() -> void:
	if is_instance_valid(actor):
		position = actor.position
		actor.get_parent().remove_child(actor)
		actor.queue_free()
	actor = null

func advance(hour: float, delta: float) -> void:
	var route: PackedVector2Array = definition.route
	var working: bool = hour >= definition.start_hour and hour < definition.end_hour
	var destination := route[_waypoint]
	if position.distance_squared_to(destination) < 0.25:
		var end_index := route.size() - 1 if working else 0
		if _waypoint == end_index:
			if is_instance_valid(actor):
				actor.drive(Vector2.ZERO, 0.0, delta)
			return
		_waypoint += 1 if working else -1
		destination = route[_waypoint]
	var offset := destination - position
	var speed := minf(45.0, offset.length() / delta)
	if is_instance_valid(actor):
		actor.drive(offset.normalized(), speed, delta)
		position = actor.position
	else:
		position = position.move_toward(destination, speed * delta)
