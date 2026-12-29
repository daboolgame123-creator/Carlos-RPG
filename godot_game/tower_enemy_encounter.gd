extends RefCounted
## Test-floor creatures share the live combat contracts without entering the
## world's persistent roster. Only the caller owns/advances the combat tick.
const Enemy = preload("res://tower_enemy_actor.gd")
const PlayerActor = preload("res://actor.gd")
const Navigation = preload("res://tower_enemy_navigation.gd")
const Attack = preload("res://attack_contract.gd")
const Guardian = preload("res://guardian_tactics.gd")
const Goblin = preload("res://goblin_tactics.gd")
const Audio = preload("res://combat_audio.gd")
const MAX_ENEMIES := 12
const AGGRO := 280.0
const GROUP_GAP := 0.26
const AREA_MOVE := 1.0
const ROLE_ALIAS := {&"wolf": &"fast", &"goblin": &"warrior", &"bear": &"heavy", &"guardian": &"boss"}
const ROLES := {
	&"fast": {"kind": &"wolf", "speed": 112.0, "near": 24.0, "ring": 62.0, "hp": 6},
	&"warrior": {"kind": &"goblin", "speed": 86.0, "near": 32.0, "ring": 70.0, "hp": 9},
	&"heavy": {"kind": &"bear", "speed": 67.0, "near": 34.0, "ring": 79.0, "hp": 12},
	&"boss": {"kind": &"guardian", "speed": 83.0, "near": 40.0, "ring": 95.0, "hp": 30},
}
const BITE := {"tell": 0.38, "execution": 0.18, "cooldown": 0.56, "reach": 29.0,
	"start": 52.0, "cone": 0.60, "damage": 1, "dash": 175.0, "kind": &"pierce"}
const CLUB := {"tell": 0.48, "execution": 0.11, "cooldown": 0.82, "reach": 45.0,
	"start": 40.0, "cone": 0.65, "damage": 1, "dash": 0.0, "kind": &"crush"}
const PAW := {"tell": 0.67, "execution": 0.14, "cooldown": 0.96, "reach": 46.0,
	"start": 40.0, "cone": 0.26, "damage": 2, "dash": 0.0, "kind": &"crush"}
const GROUND_POUND := {"tell": 0.94, "execution": 0.16, "cooldown": 1.20, "reach": 56.0,
	"start": 47.0, "cone": -1.0, "damage": 2, "dash": 0.0, "kind": &"crush"}

var enemies: Array[Dictionary] = []
var navigation := Navigation.new()
var tell_scale := 1.0
var recovery_scale := 1.0
var _serial := 0
var _group_gap := 0.0
var _attack_owner: StringName = &""


func active() -> bool:
	return navigation.bounds.has_area()


func configure(bounds: Rect2, blockers: Array[Rect2]) -> void:
	navigation.configure(bounds, blockers)


func spawn(combat: Node, role: StringName, point: Vector2) -> Dictionary:
	role = ROLE_ALIAS.get(role, role)
	if not active() or not ROLES.has(role) or enemies.size() >= MAX_ENEMIES:
		return {}
	var data: Dictionary = ROLES[role]
	var kind: StringName = data.kind
	var spec: Dictionary = combat.SPECIES[kind]
	var radius: float = spec.radius
	if not navigation.fits(point, radius + 1.0):
		return {}
	if combat.player.global_position.distance_to(point) < radius + 9.0:
		return {}
	for enemy in enemies:
		if enemy.hp > 0 and enemy.actor.global_position.distance_to(point) < radius + enemy.actor.body_radius + 1.0:
			return {}
	_serial += 1
	var id := StringName("tower_%d" % _serial)
	var threat: Dictionary = combat._threat(id, &"combat_tower", kind, point)
	var actor := Enemy.new()
	actor.kind = kind
	actor.tower_role = role
	actor.body_radius = radius
	actor.max_hp = int(data.hp)
	actor.hp = int(data.hp)
	combat.actors.add_child(actor)
	actor.collision_mask |= 4
	actor.global_position = point
	actor.home = point
	actor.reset_physics_interpolation()
	threat.merge({
		"actor": actor, "hp": actor.hp, "loot": false, "cooldown": 0.35,
		"tower_role": role, "side": 1.0 if _serial % 2 == 0 else -1.0,
		"attack": {}, "previous_mode": 0.0, "wait_age": 0.0,
		"path_goal": Vector2.INF, "path_point": Vector2.INF, "path_left": 0.0
	}, true)
	enemies.append(threat)
	return threat


func clear(combat: Node) -> void:
	for threat in enemies:
		combat.burning.erase(threat.id)
		combat.balance.states.erase(threat.id)
		combat.clear_hammer_stun(threat.id)
		combat.clear_spear_bleed(threat.id)
		combat.goblin_poise.clear(threat.id)
		combat._poise_last_contact.erase(threat.id)
		combat.pursuit_memory.erase(threat.id)
		combat.ranged_alerts.erase(threat.id)
		var actor: Enemy = threat.actor
		if is_instance_valid(actor):
			actor.disable_collisions()
			actor.hide()
			actor.queue_free()
	enemies.clear()
	_serial = 0
	navigation.configure(Rect2(), [])
	_group_gap = 0.0
	_attack_owner = &""


func prepare_tick(combat: Node, delta: float) -> void:
	_group_gap = Attack.countdown(_group_gap, delta)
	_attack_owner = &""
	if combat.player.hp <= 0 or combat.test_enemy_attacks:
		return
	var origin: Vector2 = combat.player.global_position
	if not navigation.bounds.has_point(origin):
		return
	for threat in enemies:
		if threat.hp > 0 and (threat.windup > 0.0 or threat.lunge > 0.0):
			return
	if _group_gap > 0.0:
		return
	var score := -INF
	for threat in enemies:
		if threat.hp <= 0 or threat.cooldown > 0.0 or combat.hammer_stuns.has(threat.id) or combat.balance.phase(threat.id) == &"stagger" or combat.goblin_poise.phase(threat.id) == &"stagger":
			continue
		var offset: Vector2 = origin - threat.actor.global_position
		var distance := offset.length()
		var plan := _plan(threat, distance)
		if distance > plan.start or combat._blocked(threat.actor.global_position, origin):
			continue
		var value := float(threat.wait_age) - distance / 100.0
		if value > score:
			_attack_owner = threat.id
			score = value


func stunned(threat: Dictionary) -> void:
	var actor: Enemy = threat.actor
	threat.windup = 0.0
	threat.lunge = 0.0
	threat.attack = {}
	actor.show_guard(false)
	actor.show_tower_attack(Attack.IDLE, 0.0, false, actor.facing, 0.0, 1.0)


func tick_enemy(combat: Node, threat: Dictionary, delta: float) -> bool:
	var actor: Enemy = threat.actor
	var origin := actor.global_position
	var player: PlayerActor = combat.player
	var offset := player.global_position - origin
	var distance := offset.length()
	var aim := offset / distance if distance > 0.001 else actor.facing
	var phase := Attack.phase(threat.windup, threat.lunge, threat.cooldown)
	if player.hp <= 0 or not navigation.bounds.has_point(player.global_position) or combat.test_enemy_attacks:
		stunned(threat)
		threat.engaged = false
		actor.drive(Vector2.ZERO, 0.0, delta)
		return false
	if phase == Attack.WINDUP:
		actor.drive(Vector2.ZERO, 0.0, delta)
		threat.windup = Attack.countdown(threat.windup, delta)
		if threat.windup <= 0.0:
			threat.lunge = threat.attack.execution
			if threat.previous_mode == Guardian.CHARGE and threat.tower_role == &"boss":
				combat.hit_audio.trigger(Audio.GUARDIAN_RUSH)
		_sync_pose(threat)
		return false
	if phase == Attack.EXECUTION:
		return _execute(combat, threat, delta)
	if not threat.engaged and distance > AGGRO:
		actor.drive(Vector2.ZERO, 0.0, delta)
		return false
	threat.engaged = true
	threat.cooldown = Attack.countdown(threat.cooldown, delta)
	var posture: Dictionary = ROLES[threat.tower_role]
	if _attack_owner == threat.id and phase == Attack.IDLE and threat.cooldown <= 0.0:
		_begin(combat, threat, _plan(threat, distance), aim, delta)
		return false
	var guard := false
	if phase == Attack.RECOVERY and not threat.attack.is_empty():
		# All profiles expose a deliberate stationary punish window.
		var elapsed: float = threat.attack.cooldown - threat.cooldown
		if threat.tower_role in [&"heavy", &"boss"] or elapsed < 0.31:
			actor.drive(Vector2.ZERO, 0.0, delta)
			_sync_pose(threat)
			return false
		guard = threat.tower_role == &"warrior" and elapsed >= 0.40 and elapsed < 0.72 \
			and distance < 60.0 and player.facing.dot(-aim) > 0.35 \
			and not combat._blocked(origin, player.global_position)
	if phase == Attack.IDLE:
		threat.wait_age = minf(3.0, float(threat.wait_age) + delta)
	actor.show_guard(guard)
	_sync_pose(threat)
	var plan := _plan(threat, distance)
	var spacing: float = posture.near
	var open: bool = not combat._blocked(origin, player.global_position)
	# When another body owns the turn, occupy separate approach angles
	# instead of maintaining an overlapping queue at the player's feet.
	var circling: bool = (not _attack_owner.is_empty() and _attack_owner != threat.id) or _other_committed(threat)
	if circling or guard:
		spacing = float(posture.ring)
	var target := player.global_position - aim * spacing
	if open and (circling or (distance <= float(plan.start) and phase != Attack.IDLE)):
		var side: float = threat.side
		var radial := -aim.rotated(side * 0.62)
		var candidate := player.global_position + radial * spacing
		if not navigation.fits(candidate, actor.body_radius + 0.5):
			candidate = player.global_position - aim.rotated(-side * 0.62) * spacing
		if navigation.fits(candidate, actor.body_radius + 0.5):
			target = candidate
	if not open:
		# Route to the player's side of a wall. A stand-off point on the
		# current side would keep the enemy stuck outside the intended bay.
		target = player.global_position
	var speed: float = posture.speed
	if guard:
		speed *= 0.50
	_steer(threat, target, player.global_position, speed, delta)
	if threat.tower_role != &"fast" or guard:
		actor.face_aim(aim)
	return false


func _other_committed(threat: Dictionary) -> bool:
	for other in enemies:
		if other.id != threat.id and other.hp > 0 and (other.windup > 0.0 or other.lunge > 0.0):
			return true
	return false


func _plan(threat: Dictionary, distance: float) -> Dictionary:
	match threat.tower_role:
		&"fast":
			return BITE
		&"warrior":
			return CLUB
		&"heavy":
			if threat.previous_mode != AREA_MOVE and distance < 49.0:
				var area := GROUND_POUND.duplicate()
				area.mode = AREA_MOVE
				return area
			return PAW
		_:
			var mode := Guardian.choose(threat.previous_mode, threat.hp, distance)
			var profile := Guardian.profile(mode, {"reach": 50.0, "cone": 0.40, "tell": 0.73, "cooldown": 1.08, "damage": 2})
			profile.mode = mode
			profile.start = float(profile.reach) - 4.0
			profile.execution = Guardian.CHARGE_TIME if mode == Guardian.CHARGE else 0.14
			profile.dash = Guardian.CHARGE_SPEED if mode == Guardian.CHARGE else 0.0
			profile.kind = &"crush"
			return profile


func _begin(combat: Node, threat: Dictionary, plan: Dictionary, aim: Vector2, delta: float) -> void:
	var actor: Enemy = threat.actor
	threat.previous_mode = float(plan.get("mode", 0.0))
	threat.aim = aim
	threat.wait_age = 0.0
	plan = plan.duplicate()
	plan.tell = float(plan.tell) * tell_scale
	plan.cooldown = float(plan.cooldown) * recovery_scale
	threat.attack = plan
	threat.windup = plan.tell
	actor.warning_range = plan.reach
	actor.show_guard(false)
	actor.face_aim(aim)
	actor.drive(Vector2.ZERO, 0.0, delta)
	if threat.tower_role == &"boss":
		actor.guardian_mode = threat.previous_mode
		if threat.previous_mode == Guardian.CHARGE:
			combat.hit_audio.trigger(Audio.GUARDIAN_WINDUP)
	_sync_pose(threat)


func _execute(combat: Node, threat: Dictionary, delta: float) -> bool:
	var actor: Enemy = threat.actor
	var player: PlayerActor = combat.player
	var offset := player.global_position - actor.global_position
	var aim: Vector2 = threat.aim
	var plan: Dictionary = threat.attack
	var time := minf(delta, float(threat.lunge))
	var distance := float(plan.dash) * time
	var blocked := false
	var rushing: bool = threat.tower_role == &"boss" and distance > 0.0
	if distance > 0.0:
		var separation := actor.body_radius + 7.0
		var forward := offset.dot(aim)
		var lateral := absf(offset.cross(aim))
		if forward >= 0.0 and lateral < separation:
			# The player's collision mask stops the player entering an
			# enemy. Cap the inverse motion explicitly, as for a native wolf.
			var clearance := forward - sqrt(separation * separation - lateral * lateral)
			distance = clampf(clearance, 0.0, distance)
		var motion := aim * distance
		blocked = not navigation.fits(actor.global_position + motion, actor.body_radius) \
			or (not motion.is_zero_approx() and actor.test_move(actor.global_transform, motion))
		if blocked:
			motion = Vector2.ZERO
		if threat.tower_role == &"fast" and combat._try_spear_intercept(threat, actor, motion, delta, float(plan.cooldown)):
			_group_gap = GROUP_GAP
			_sync_pose(threat)
			return false
		actor.drive(motion.normalized(), motion.length() / delta, delta, true)
		# Fast lunges strike at their end, the boss rush at first contact
		# with the existing guardian charge footprint.
		var charge_contact := rushing and forward >= 0.0 and actor.global_position.distance_to(player.global_position) <= Guardian.CHARGE_RADIUS
		if blocked or charge_contact:
			threat.lunge = 0.0
	else:
		actor.drive(Vector2.ZERO, 0.0, delta)
	threat.position = actor.global_position
	threat.lunge = Attack.countdown(threat.lunge, delta)
	if threat.lunge > 0.0:
		_sync_pose(threat)
		return false
	var actual := player.global_position - actor.global_position
	var reach := Guardian.CHARGE_RADIUS if rushing else float(plan.reach)
	var in_arc: bool = rushing or float(plan.cone) < 0.0 or aim.dot(actual.normalized()) >= float(plan.cone)
	var hit: bool = not blocked and actual.length() <= reach and in_arc \
		and not combat._blocked(actor.global_position, player.global_position)
	if hit:
		combat.receive_player_hit(plan.damage, -actual, float(plan.cone) < 0.0, true, 0, plan.kind)
	if float(plan.cone) < 0.0:
		combat.hit_audio.trigger(Audio.GUARDIAN_SLAM)
	threat.cooldown = plan.cooldown
	_group_gap = GROUP_GAP
	_sync_pose(threat)
	return hit


func _sync_pose(threat: Dictionary) -> void:
	var actor: Enemy = threat.actor
	var plan: Dictionary = threat.attack
	var phase := Attack.phase(threat.windup, threat.lunge, threat.cooldown)
	if plan.is_empty() or phase == Attack.IDLE:
		actor.show_tower_attack(Attack.IDLE, 0.0, false, actor.facing, 0.0, 1.0)
		return
	var progress := 1.0 - float(threat.cooldown) / float(plan.cooldown)
	if phase == Attack.WINDUP:
		progress = 1.0 - float(threat.windup) / float(plan.tell)
	elif phase == Attack.EXECUTION:
		progress = 1.0 - float(threat.lunge) / float(plan.execution)
	actor.show_tower_attack(phase, progress, float(plan.cone) < 0.0, threat.aim, threat.windup, plan.tell)


func _steer(threat: Dictionary, target: Vector2, focus: Vector2, speed: float, delta: float) -> void:
	var actor: Enemy = threat.actor
	var here := actor.global_position
	var radius := actor.body_radius + 0.5
	if not navigation.fits(target, radius):
		var back := focus.direction_to(here)
		# The player may fit in a space the heavy body cannot. Stop at a
		# legal edge, or approach another side of the obstruction.
		for angle in [0.0, 0.85, -0.85, 1.55, -1.55, PI]:
			var probe := focus + back.rotated(angle) * (radius + 12.0)
			if navigation.fits(probe, radius):
				target = probe
				break
	var waypoint := target
	if not navigation.segment_clear(here, target, radius):
		threat.path_left = Attack.countdown(threat.path_left, delta)
		var last_goal: Vector2 = threat.path_goal
		var last_point: Vector2 = threat.path_point
		if threat.path_left <= 0.0 or last_goal.distance_squared_to(target) > 24.0 * 24.0 or last_point.distance_squared_to(here) < 9.0:
			threat.path_goal = target
			threat.path_point = navigation.waypoint(here, target, radius)
			threat.path_left = 0.24
		waypoint = threat.path_point
	var motion := Vector2.ZERO
	if waypoint.is_finite():
		var direction := here.direction_to(waypoint)
		var crowd := Vector2.ZERO
		for other in enemies:
			if other.id == threat.id or other.hp <= 0:
				continue
			var away: Vector2 = here - other.actor.global_position
			var spacing: float = actor.body_radius + other.actor.body_radius + 12.0
			if away.length_squared() < spacing * spacing:
				crowd += away.normalized() * (1.0 - away.length() / spacing)
		direction = (direction + 0.66 * crowd.limit_length()).normalized()
		var travel := minf(here.distance_to(waypoint), speed * delta)
		# Stable side preference prevents two enemies in a corridor from
		# choosing the same alternating detour every simulation tick.
		var side: float = threat.side
		for angle in [0.0, side * 0.58, -side * 0.58, side * 1.10, -side * 1.10]:
			var step := direction.rotated(angle) * travel
			if navigation.fits(here + step, actor.body_radius) and not actor.test_move(actor.global_transform, step):
				motion = step
				break
	actor.drive(motion.normalized(), motion.length() / delta, delta, threat.tower_role == &"fast" and not motion.is_zero_approx())
	threat.position = actor.global_position


static func mitigates(threat: Dictionary, toward_source: Vector2, heavy: bool) -> bool:
	return threat.tower_role == &"warrior" and not heavy and threat.actor.guarding \
		and threat.actor.facing.dot(toward_source.normalized()) >= Goblin.GUARD_CONE
