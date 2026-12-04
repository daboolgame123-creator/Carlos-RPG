extends Node

const Actor = preload("res://actor.gd")
const WorkActivity = preload("res://work_activity.gd")

var definition: Resource
var actor: Actor
var position := Vector2.ZERO
var activity: StringName = &"idle"
var _waypoint := 0
var _work_view: Node2D
var delivery_route := PackedVector2Array()
var _delivery_waypoint := 0

var delivering: bool:
	get:
		return not delivery_route.is_empty()
var at_delivery_end: bool:
	get:
		return delivering and _delivery_waypoint == delivery_route.size() - 1 \
			and position.distance_squared_to(delivery_route[-1]) < 1.0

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
	_work_view = WorkActivity.new()
	actor.add_child(_work_view)
	_work_view.set_activity(activity)
	actor.reset_physics_interpolation()

func set_activity(value: StringName) -> void:
	activity = value
	if is_instance_valid(_work_view):
		_work_view.set_activity(value)

func follow_delivery(route: PackedVector2Array) -> void:
	delivery_route = route.duplicate()
	_delivery_waypoint = 0

func release_delivery() -> void:
	delivery_route = PackedVector2Array()
	_delivery_waypoint = 0

func _advance_delivery(delta: float) -> void:
	var destination := delivery_route[_delivery_waypoint]
	if position.distance_squared_to(destination) < 0.25:
		if _delivery_waypoint == delivery_route.size() - 1:
			if is_instance_valid(actor):
				actor.drive(Vector2.ZERO, 0.0, delta)
			return
		_delivery_waypoint += 1
		destination = delivery_route[_delivery_waypoint]
	var offset := destination - position
	var speed := minf(45.0, offset.length() / delta)
	if is_instance_valid(actor):
		actor.drive(offset.normalized(), speed, delta)
		position = actor.position
	else:
		position = position.move_toward(destination, speed * delta)

func unbind() -> void:
	if is_instance_valid(actor):
		position = actor.position
		actor.get_parent().remove_child(actor)
		actor.queue_free()
	actor = null
	_work_view = null

func advance(hour: float, delta: float) -> void:
	if delta <= 0.0:
		return
	if delivering:
		_advance_delivery(delta)
		return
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
