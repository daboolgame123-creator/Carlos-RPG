extends Node2D

const COLLISION_MASK := 1 | 8
const NORMAL_SPEED := 340.0
const FOCUSED_SPEED := 460.0

var direction := Vector2.RIGHT
var speed := NORMAL_SPEED
var range_left := 254.0
var damage := 2
var finished := false
var query_mask := COLLISION_MASK
# Only version-6 focused shots use this optional disk state. Ordinary and
# legacy focused shots retain their six-field snapshot and first-hit stop.
var piercing:=false
var third:=false
var pierced_id: StringName=&""


func advance(delta: float) -> Node2D:
	if finished:
		return null
	var step := minf(speed * delta, range_left)
	if step <= 0.0:
		finished = true
		return null
	var target := global_position + direction * step
	var ray := PhysicsRayQueryParameters2D.create(global_position, target, query_mask)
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


# Sweep one remaining part of a tick. The caller supplies the RID of the
# first already-hit target, resolved from its stable threat identity.
# Terrain is never excluded. Consume actual traveled distance.
func advance_piercing(distance: float,excluded: Array[RID]) -> Node2D:
	if finished: return null
	var step:=minf(distance,range_left)
	if step<=0.000001:
		finished=true
		return null
	var origin:=global_position
	var target:=origin+direction*step
	var ray:=PhysicsRayQueryParameters2D.create(origin,target,query_mask,excluded)
	ray.hit_from_inside=true
	ray.collide_with_areas=true
	var contact:=get_world_2d().direct_space_state.intersect_ray(ray)
	if contact.is_empty():
		global_position=target
		range_left=maxf(0.0,range_left-step)
		finished=range_left<=0.000001
		return null
	global_position=contact.position
	range_left=maxf(0.0,range_left-origin.distance_to(global_position))
	var collider: Node2D=contact.collider
	finished=not collider is Area2D or range_left<=0.000001
	return collider.get_parent() as Node2D if collider is Area2D else collider

func _draw() -> void:
	if piercing:
		var tint:=Color("#ffe8aa") if pierced_id==&"" else Color("#d5b57d")
		draw_line(-direction*25.0,Vector2.ZERO,Color("#704b36"),5.0)
		draw_line(-direction*22.0,Vector2.ZERO,tint,3.0)
		draw_line(-direction*6.0,Vector2.ZERO,Color("#fff5d8"),4.0)
	elif third:
		draw_line(-direction*15.0,Vector2.ZERO,Color("#743039"),4.0)
		draw_line(-direction*13.0,Vector2.ZERO,Color("#e96e65"),2.0)
		draw_line(-direction*4.0,Vector2.ZERO,Color("#ffd9ba"),2.0)
	elif speed==FOCUSED_SPEED:
		draw_line(-direction*19.0,Vector2.ZERO,Color("#9c643d"),4.0)
		draw_line(-direction*15.0,Vector2.ZERO,Color("#ffce72"),2.0)
		draw_line(-direction*5.0,Vector2.ZERO,Color("#fff0c4"),3.0)
	else:
		draw_line(-direction * 12.0, Vector2.ZERO, Color("#d9bc82"), 2.0)
		draw_line(-direction * 4.0, Vector2.ZERO, Color("#f6eed3"), 2.0)
