extends "res://combat.gd"

const Course = preload("res://labs/elevation/course.gd")

var course: Course
var home_floor: Dictionary = {}


func _spawn(threat: Dictionary) -> void:
	super._spawn(threat)
	course.attach(threat.actor)
	home_floor[threat.id] = course.floor_at(threat.home)


func _try_combat_displacement(actor: Actor, motion: Vector2) -> bool:
	return course.displace_actor(actor, motion)


func _can_contact_player(actor: MonsterActor) -> bool:
	return course.level(actor) == course.level(player)


func _configure_arrow(arrow: Projectile) -> void:
	var floor_id := course.level(player)
	arrow.query_mask = Course.TERRAIN[floor_id] | Course.HURTBOX[floor_id] | Course.ARROW_EDGE
	arrow.reparent(actors)
	arrow.z_index = floor_id * 2


func _blocked(from: Vector2, to: Vector2) -> bool:
	if from.is_equal_approx(to):
		return false
	var ray := PhysicsRayQueryParameters2D.create(from, to, Course.TERRAIN[course.floor_at(from)])
	ray.hit_from_inside = true
	return not player.get_world_2d().direct_space_state.intersect_ray(ray).is_empty()


func _terrain_allowed(_threat: Dictionary, point: Vector2) -> bool:
	return course.bounds.has_point(point)


func _tick_threat(threat: Dictionary, actor: MonsterActor, delta: float) -> bool:
	if _can_contact_player(actor):
		return super._tick_threat(threat, actor, delta)
	var profile: Dictionary = SPECIES[threat.kind]
	var radius: float = response_radius(threat) if threat.engaged else profile.detect
	if player.hp == 0 or actor.global_position.distance_to(player.global_position) > radius \
			or player.global_position.distance_to(threat.home) > response_radius(threat):
		_return_home(threat, actor, profile.speed, delta)
		return false
	if threat.windup > 0.0 or threat.lunge > 0.0 or not is_zero_approx(float(threat.step_clock)):
		_clear_crossing_attack(threat, actor, profile)
	threat.cooldown = maxf(0.0, threat.cooldown - delta)
	var goal := course.waypoint(actor, player.global_position, course.level(player), threat.home, movement_leash(threat))
	if goal.is_finite():
		threat.engaged = true
	_follow(threat, actor, goal, profile.speed, delta)
	return false


func _return_home(threat: Dictionary, actor: MonsterActor, speed: float, delta: float) -> void:
	_clear_crossing_attack(threat, actor, SPECIES[threat.kind])
	threat.engaged = false
	ranged_alerts.erase(threat.id)
	pursuit_memory.erase(threat.id)
	var goal := course.waypoint(actor, threat.home, home_floor[threat.id], threat.home, movement_leash(threat))
	_follow(threat, actor, goal, speed, delta)


func _clear_crossing_attack(threat: Dictionary, actor: MonsterActor, profile: Dictionary) -> void:
	clear_heavy_pursuit(threat)
	threat.windup = 0.0
	threat.lunge = 0.0
	threat.step_clock = 0.0
	actor.show_warning(0.0, profile.tell, threat.aim)


func _follow(threat: Dictionary, actor: MonsterActor, goal: Vector2, speed: float, delta: float) -> void:
	var offset := goal - actor.global_position if goal.is_finite() else Vector2.ZERO
	actor.drive(offset.normalized(), minf(speed, offset.length() / delta), delta)
	threat.position = actor.global_position