extends Node

const Actor = preload("res://actor.gd")
const FOREST_BOUNDS := Rect2(1536, 0, 1536, 576)
const PLAYER_REACH := 39.0
const WOLF_REACH := 23.0

var threats: Array[Dictionary] = [
	{"home": Vector2(2616, 305), "position": Vector2(2616, 305), "hp": 6, "cooldown": 0.0, "actor": null},
	{"home": Vector2(2036, 424), "position": Vector2(2036, 424), "hp": 6, "cooldown": 0.0, "actor": null}
]
var player: Actor
var actors: Node2D
var hud: CanvasLayer
var on_defeat: Callable
var _attack_cooldown := 0.0

func warm_up() -> void:
	# Prime the attack geometry shader before the first live encounter.
	var viewport := SubViewport.new()
	viewport.size = Vector2i(96, 64)
	viewport.world_2d = World2D.new()
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(viewport)
	for role in [Actor.ROLE_PLAYER, Actor.ROLE_WOLF]:
		var dummy := Actor.new()
		dummy.role = role
		dummy.position = Vector2(24 if role == Actor.ROLE_PLAYER else 68, 44)
		viewport.add_child(dummy)
		dummy.hurt(1)
		dummy.strike()
	await RenderingServer.frame_post_draw
	viewport.queue_free()

func set_active(active: bool) -> void:
	for threat in threats:
		var actor: Actor = threat.actor
		if active and not is_instance_valid(actor):
			actor = preload("res://actor.tscn").instantiate()
			actor.role = Actor.ROLE_WOLF
			actor.position = threat.position
			actor.max_hp = 6
			actor.hp = threat.hp
			actors.add_child(actor)
			actor.home = threat.home
			if actor.hp == 0:
				actor.collision_layer = 0
			threat.actor = actor
		elif not active and is_instance_valid(actor):
			threat.position = actor.position
			threat.hp = actor.hp
			actors.remove_child(actor)
			actor.queue_free()
			threat.actor = null

func attack() -> void:
	if _attack_cooldown > 0.0:
		return
	_attack_cooldown = 0.32
	player.strike()
	for threat in threats:
		var actor: Actor = threat.actor
		if not is_instance_valid(actor) or actor.hp == 0:
			continue
		var offset := actor.position - player.position
		if offset.length_squared() > PLAYER_REACH * PLAYER_REACH:
			continue
		if player.facing.dot(offset.normalized()) < 0.15 or _has_wall(player.position, actor.position):
			continue
		actor.hurt(2)
		threat.hp = actor.hp
		if actor.hp == 0:
			actor.collision_layer = 0
			actor.drive(Vector2.ZERO, 0.0, 0.0)
			hud.notify("سقط ذئب الغابة.")

func tick(delta: float) -> bool:
	var hurt := false
	_attack_cooldown = maxf(0.0, _attack_cooldown - delta)
	for threat in threats:
		threat.cooldown = maxf(0.0, threat.cooldown - delta)
		var actor: Actor = threat.actor
		if not is_instance_valid(actor):
			continue
		if actor.hp == 0:
			actor.drive(Vector2.ZERO, 0.0, delta)
			continue
		var offset := player.position - actor.position
		var chasing := FOREST_BOUNDS.has_point(player.position) and offset.length_squared() < 116.0 * 116.0
		chasing = chasing and player.position.distance_squared_to(actor.home) < 155.0 * 155.0
		var direction := Vector2.ZERO
		if chasing:
			if offset.length_squared() > WOLF_REACH * WOLF_REACH or _has_wall(actor.position, player.position):
				direction = offset.normalized()
			else:
				actor.facing = offset.normalized()
				if threat.cooldown <= 0.0:
					threat.cooldown = 0.95
					actor.strike()
					player.hurt(1)
					hurt = true
					if player.hp == 0:
						on_defeat.call()
		else:
			var to_home := actor.home - actor.position
			if to_home.length_squared() > 1.0:
				direction = to_home.normalized()
		actor.drive(direction, 60.0, delta)
		threat.position = actor.position
		threat.hp = actor.hp
	return hurt

func _has_wall(from: Vector2, to: Vector2) -> bool:
	var query := PhysicsRayQueryParameters2D.create(from, to, 1)
	return not player.get_world_2d().direct_space_state.intersect_ray(query).is_empty()
