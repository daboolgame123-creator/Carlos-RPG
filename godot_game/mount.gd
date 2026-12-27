extends RefCounted

signal changed
signal rejected(code: StringName)
const HorseView = preload("res://horse_view.gd")
const CaveInterior = preload("res://cave_interior.gd")
const HorseRoutes = preload("res://horse_routes.gd")
const PRICE := 18
const SPEED := 240.0
const REACH := 42.0
const HOME := Vector2(398, 338)
const FOLLOW_SPEED := 220.0
const FOLLOW_GAP := 36.0
const FOLLOW_EPSILON := 0.01
var state := {"version": 2, "owner": &"oak", "position": HOME, "mounted": false, "mode": &"wait"}
var last_error: StringName = &""
var _game: Node
var view: Node2D
var routes := HorseRoutes.new()
var _path := PackedVector2Array()
var _goal := Vector2.INF
var _replan := 0.0
var _detour_remaining := 0
var plan_max_ms := 0.0
var follow_max_ms := 0.0
var detour_max_ms := 0.0
var motion_max_ms := 0.0
var leg_max_ms := 0.0
var sync_max_ms := 0.0
var follow_iterations_max := 0
var _follow_query := PhysicsShapeQueryParameters2D.new()

static func upgrade_save(data: Dictionary) -> Dictionary:
	var result := data.duplicate()
	if result.version == 1:
		result.version = 2
		result.mode = &"wait"
	return result

func configure(game: Node, use_world_roads := true) -> void:
	_game = game
	if use_world_roads: routes.configure(game.stream.definitions)
	var disc := CircleShape2D.new()
	disc.radius = HorseRoutes.RADIUS
	_follow_query.shape = disc
	_follow_query.collision_mask = 5
	view = HorseView.new()
	game._actors.add_child(view)
	sync()

func _deny(code: StringName) -> bool:
	last_error = code
	rejected.emit(code)
	return false

func buy_reason() -> StringName:
	if state.owner == &"player": return &"horse_owned"
	var reason: StringName = _game._market_reason(&"oak")
	if reason != &"": return reason
	return &"funds" if _game.trade.player[&"copper"] < PRICE else &""

func buy() -> bool:
	last_error = buy_reason()
	if last_error != &"": return _deny(last_error)
	# One finite asset and an ordinary transfer into the existing merchant
	# wallet. No additional purse, starting cash, subsidy or replenishment.
	_game.trade.player[&"copper"] -= PRICE
	_game.trade.villages[&"oak"].merchant_copper += PRICE
	state.owner = &"player"
	_game.economy._record(&"oak", &"horse_buy", {"horse": &"oak_horse", "copper": PRICE})
	_game.trade.changed.emit()
	changed.emit()
	return true

# Explicit developer entitlement only. Transfer the existing finite
# horse at its existing position; no purchase, cash, travel or new asset.
func grant_test_horse() -> bool:
	if state.owner!=&"oak": return false
	state.owner=&"player"
	last_error=&""
	sync()
	changed.emit()
	return true

func ride_reason() -> StringName:
	if not _game.session_started: return &"no_session"
	if CaveInterior.contains(_game.player.position): return &"cave_horse"
	if _game.player.hp <= 0: return &"dead"
	if state.owner != &"player": return &"horse_not_owned"
	if state.mounted: return &"no_landing" if not landing().is_finite() else &""
	if _game.dodge.active(): return &"busy"
	if not _game.economy.player_job.is_empty(): return &"work_pending"
	if _game._player_in_combat() or not _game.combat.can_switch_weapon(): return &"in_combat"
	if _game.player.position.distance_to(state.position) > REACH or _game.combat._blocked(_game.player.position, state.position): return &"horse_far"
	if not clear_at(_game.player.position, 10.0): return &"mount_blocked"
	if _game.hero_kit.enabled and not clear_at(_game.player.position,15.0): return &"mount_blocked"
	return &""

func toggle() -> bool:
	last_error = ride_reason()
	if last_error != &"": return _deny(last_error)
	if state.mounted:
		var spot := landing()
		state.position = _game.player.position
		state.mounted = false
		state.mode = &"follow"
		_game.player.position = spot
		_game.player.velocity = Vector2.ZERO
		_game.player.reset_physics_interpolation()
	else:
		state.mounted = true
		state.position = _game.player.position
		state.mode = &"wait"
	_reset_path()
	sync()
	changed.emit()
	return true

func landing() -> Vector2:
	for offset in [Vector2(26, 0), Vector2(-26, 0), Vector2(0, 26), Vector2(0, -26),
		Vector2(20, 20), Vector2(-20, 20), Vector2(20, -20), Vector2(-20, -20)]:
		var spot: Vector2 = _game.player.position + offset
		if clear_at(spot, 7.0) and not _game.combat._blocked(_game.player.position, spot): return spot
	return Vector2.INF

func clear_at(point: Vector2, radius: float) -> bool:
	if not inside_bounds(point, radius): return false
	var query := PhysicsShapeQueryParameters2D.new()
	var circle := CircleShape2D.new()
	circle.radius = radius
	query.shape = circle
	query.transform = Transform2D(0.0, point)
	query.collision_mask = 5
	var excluded: Array[RID] = [_game.player.get_rid()]
	if view.collision_rid().is_valid(): excluded.append(view.collision_rid())
	query.exclude = excluded
	return _game.player.get_world_2d().direct_space_state.intersect_shape(query, 1).is_empty()

func inside_bounds(point: Vector2, radius: float) -> bool:
	for offset in [Vector2(radius, radius), Vector2(-radius, radius), Vector2(radius, -radius), Vector2(-radius, -radius)]:
		var inside := false
		for region in _game.stream.definitions:
			if region.bounds.has_point(point + offset): inside = true
		if not inside: return false
	return true

func constrain_travel(previous: Vector2) -> void:
	if state.mounted and not inside_bounds(_game.player.position, 10.0):
		_game.player.position = previous
		_game.player.velocity = Vector2.ZERO

func sync() -> void:
	var started := Time.get_ticks_usec()
	if state.mounted: state.position = _game.player.position
	_game.player.set_mounted(state.mounted)
	var loaded := false
	for region in _game.stream.definitions:
		if region.bounds.has_point(state.position): loaded = _game.stream.loaded.has(region.id)
	view.visible = loaded and not state.mounted
	# Owned horses are tested against terrain/monsters when moving, but do
	# not become a wall that can pin or shove the player on a narrow bridge.
	view.set_blocking(view.visible and state.owner == &"oak")
	view.position = state.position
	sync_max_ms = maxf(sync_max_ms,(Time.get_ticks_usec() - started)/1000.0)

func on_defeat() -> void:
	if state.owner != &"player": return
	# Leave the owned horse at the defeat location; no free horse teleport.
	if state.mounted: state.position = _game.player.position
	state.mounted = false
	state.mode = &"wait"
	_reset_path()
	sync()
	changed.emit()

static func validate(data: Variant, player_position: Vector2, hp: int) -> bool:
	if not data is Dictionary or data.get("version") not in [1,2] or data.size() != (4 if data.get("version") == 1 else 5) \
		or data.get("owner") not in [&"oak", &"player"] or not data.get("position") is Vector2 \
		or not data.position.is_finite() or not data.get("mounted") is bool: return false
	if data.owner == &"oak" and (data.position != HOME or data.mounted): return false
	if data.version == 2 and (data.get("mode") not in [&"wait", &"follow"] or ((data.owner != &"player" or data.mounted) and data.mode != &"wait")): return false
	return not data.mounted or (data.owner == &"player" and data.position == player_position and hp > 0)

func follow_reason() -> StringName:
	if not _game.session_started: return &"no_session"
	if CaveInterior.contains(_game.player.position): return &"cave_horse"
	if _game.player.hp <= 0: return &"dead"
	if state.owner != &"player": return &"horse_not_owned"
	if _game.hero_kit.enabled:
		if _game._player_in_combat(): return &"in_combat"
		if not clear_at(_game.player.position,15.0): return &"mount_blocked"
	return &"horse_ridden" if state.mounted else &""

func set_following(follow: bool) -> bool:
	last_error = follow_reason()
	if last_error != &"": return _deny(last_error)
	state.mode = &"follow" if follow else &"wait"
	_reset_path()
	changed.emit()
	return true

func _reset_path() -> void:
	_path.clear()
	_goal = Vector2.INF
	_replan = 0.0
	_detour_remaining = 0

func _motion_fraction(from: Vector2, to: Vector2) -> float:
	var started := Time.get_ticks_usec()
	_follow_query.transform = Transform2D(0.0, from)
	_follow_query.motion = to - from
	var excluded: Array[RID] = [_game.player.get_rid()]
	if view.collision_rid().is_valid(): excluded.append(view.collision_rid())
	for gate in _game.stream._gates.values(): excluded.append(gate.get_rid())
	_follow_query.exclude = excluded
	var result: float = _game.player.get_world_2d().direct_space_state.cast_motion(_follow_query)[0]
	motion_max_ms = maxf(motion_max_ms,(Time.get_ticks_usec() - started)/1000.0)
	return result

func _clear_leg(a: Vector2, b: Vector2) -> bool:
	var started := Time.get_ticks_usec()
	var result := HorseRoutes.segment_clear(a,b) and _motion_fraction(a,b) >= 1.0
	leg_max_ms = maxf(leg_max_ms,(Time.get_ticks_usec() - started)/1000.0)
	return result

func _detour(target: Vector2) -> bool:
	var started := Time.get_ticks_usec()
	var start: Vector2 = state.position
	# Sidestep the local blocker with a bounded local route, even when the
	# player is far away on the other end of a clear road.
	var end := start.move_toward(target,80.0)
	var side := (target - start).normalized().orthogonal()
	for width in [32.0,64.0,96.0]:
		for sign_value in [-1.0,1.0]:
			var a: Vector2 = start + side * width * sign_value
			var b: Vector2 = end + side * width * sign_value
			if _clear_leg(start,a) and _clear_leg(a,b) and _clear_leg(b,end):
				var extra := PackedVector2Array([a,b])
				if end != target: extra.append(end)
				_detour_remaining = extra.size()
				_path = extra + _path
				detour_max_ms = maxf(detour_max_ms,(Time.get_ticks_usec() - started)/1000.0)
				return true
	detour_max_ms = maxf(detour_max_ms,(Time.get_ticks_usec() - started)/1000.0)
	return false

func advance(delta: float) -> void:
	var started := Time.get_ticks_usec()
	_advance_follow(delta)
	follow_max_ms = maxf(follow_max_ms,(Time.get_ticks_usec() - started)/1000.0)

func _advance_follow(delta: float) -> void:
	if CaveInterior.contains(_game.player.position): return
	if state.owner != &"player" or state.mounted or state.mode != &"follow" or _game.player.hp <= 0: return
	var target: Vector2 = _game.player.position
	if state.position.distance_to(target) <= FOLLOW_GAP + FOLLOW_EPSILON and HorseRoutes.segment_clear(state.position, target):
		_path.clear()
		return
	_replan = maxf(0.0, _replan - delta)
	# Track a moving player smoothly on a visible clear leg. Expensive road
	# planning is needed only at obstacles, not on every walking frame.
	if state.position.distance_squared_to(target) <= 160.0 * 160.0 and _clear_leg(state.position, target):
		_path = PackedVector2Array([target])
		_detour_remaining = 0
		_goal = target
		_replan = 0.4
	elif _replan <= 0.0 and (_path.is_empty() or target.distance_to(_goal) >= 24.0):
		var started := Time.get_ticks_usec()
		_path = routes.path(state.position, target)
		_detour_remaining = 0
		if not _path.is_empty(): _path.remove_at(0)
		_goal = target
		_replan = 0.4
		plan_max_ms = maxf(plan_max_ms, (Time.get_ticks_usec() - started) / 1000.0)
	var budget := FOLLOW_SPEED * delta
	var before: Vector2 = state.position
	var iterations := 0
	while budget > 0.0 and not _path.is_empty() and iterations < 8:
		iterations += 1
		var next := _path[0]
		var distance: float = state.position.distance_to(next)
		if _path.size() > 1 and distance <= FOLLOW_EPSILON:
			_path.remove_at(0)
			_detour_remaining = maxi(0,_detour_remaining - 1)
			continue
		var step := minf(budget, distance)
		if _path.size() == 1: step = minf(step, maxf(0.0, distance - FOLLOW_GAP))
		if step <= FOLLOW_EPSILON: break
		var desired: Vector2 = state.position.move_toward(next, step)
		# Vector2 uses float precision. A tiny positive remaining gap can round
		# back to the same point; never spend a frame repeating that move.
		if desired == state.position: break
		if not HorseRoutes.segment_clear(state.position, desired):
			_path.clear()
			break
		var fraction := _motion_fraction(state.position, desired)
		budget -= step
		if fraction < 1.0:
			if _detour_remaining > 0 or not _detour(next):
				_path.clear()
				_detour_remaining = 0
				_replan = 0.4
			break
		state.position = desired
		if step >= distance:
			_path.remove_at(0)
			_detour_remaining = maxi(0,_detour_remaining - 1)
	follow_iterations_max = maxi(follow_iterations_max,iterations)
	if state.position != before:
		view.facing = (state.position - before).normalized()
		view.stride = fposmod(view.stride + before.distance_to(state.position), 24.0)
		view.queue_redraw()
	sync()
