extends Node2D

const COLLISION_MASK := 1 | 8

var direction := Vector2.RIGHT
var speed := 340.0
var range_left := 254.0
var damage := 2
var finished := false


func advance(delta: float) -> Node2D:
	if finished:
		return null
	var step := minf(speed * delta, range_left)
	if step <= 0.0:
		finished = true
		return null
	var target := global_position + direction * step
	var ray := PhysicsRayQueryParameters2D.create(global_position, target, COLLISION_MASK)
	ray.hit_from_inside = true
	ray.collide_with_areas = true
	var contact := get_world_2d().direct_space_state.intersect_ray(ray)
	if not contact.is_empty():
		global_position = contact.position
		finished = true
		var collider: Node2D = contact.collider
		return collider.get_parent() as Node2D if collider is Area2D else collider
	global_position = target
	range_left -= step
	finished = range_left <= 0.0
	return null


func _draw() -> void:
	draw_line(-direction * 12.0, Vector2.ZERO, Color("#d9bc82"), 2.0)
	draw_line(-direction * 4.0, Vector2.ZERO, Color("#f6eed3"), 2.0)
