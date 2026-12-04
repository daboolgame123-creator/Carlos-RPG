extends RefCounted

signal changed
signal rejected(code: StringName)
const HorseView = preload("res://horse_view.gd")
const PRICE := 18
const SPEED := 240.0
const REACH := 42.0
const HOME := Vector2(398, 338)
var state := {"version": 1, "owner": &"oak", "position": HOME, "mounted": false}
var last_error: StringName = &""
var _game: Node
var view: StaticBody2D

func configure(game: Node) -> void:
	_game = game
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

func ride_reason() -> StringName:
	if not _game.session_started: return &"no_session"
	if _game.player.hp <= 0: return &"dead"
	if state.owner != &"player": return &"horse_not_owned"
	if state.mounted: return &"no_landing" if not landing().is_finite() else &""
	if not _game.economy.player_job.is_empty(): return &"work_pending"
	if _game._player_in_combat() or not _game.combat.can_switch_weapon(): return &"in_combat"
	if _game.player.position.distance_to(state.position) > REACH or _game.combat._blocked(_game.player.position, state.position): return &"horse_far"
	if not clear_at(_game.player.position, 10.0): return &"mount_blocked"
	return &""

func toggle() -> bool:
	last_error = ride_reason()
	if last_error != &"": return _deny(last_error)
	if state.mounted:
		var spot := landing()
		state.position = _game.player.position
		state.mounted = false
		_game.player.position = spot
		_game.player.velocity = Vector2.ZERO
		_game.player.reset_physics_interpolation()
	else:
		state.mounted = true
		state.position = _game.player.position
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
	query.exclude = [_game.player.get_rid(), view.get_rid()]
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
	if state.mounted: state.position = _game.player.position
	_game.player.set_mounted(state.mounted)
	var loaded := false
	for region in _game.stream.definitions:
		if region.bounds.has_point(state.position): loaded = _game.stream.loaded.has(region.id)
	view.visible = loaded and not state.mounted
	view.collision_layer = 4 if view.visible else 0
	view.position = state.position

func on_defeat() -> void:
	if not state.mounted: return
	# Leave the owned horse at the defeat location; no free horse teleport.
	state.position = _game.player.position
	state.mounted = false
	sync()
	changed.emit()

static func validate(data: Variant, player_position: Vector2, hp: int) -> bool:
	if not data is Dictionary or data.size() != 4 or data.get("version") != 1 \
		or data.get("owner") not in [&"oak", &"player"] or not data.get("position") is Vector2 \
		or not data.position.is_finite() or not data.get("mounted") is bool: return false
	if data.owner == &"oak" and (data.position != HOME or data.mounted): return false
	return not data.mounted or (data.owner == &"player" and data.position == player_position and hp > 0)
