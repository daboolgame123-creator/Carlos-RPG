extends Node

const Economy = preload("res://market.gd")

var _game: Node
var _errors: Array[String] = []

func run(game: Node) -> void:
	_game = game
	_expect(ProjectSettings.get_setting("application/config/use_custom_user_dir", false)
		and ProjectSettings.get_setting("application/config/custom_user_dir_name", "") == "CarlosRPG",
		"player data directory is not configured independently")
	_economy_rejections()
	await _movement()
	await _market_visit()
	await _mine()
	await _fight_and_return()
	await _evening()
	if _errors.is_empty():
		print("CARLOS_VERIFY PASS: movement, stop, collision, clock, resident shifts, escrow, conserved trades, finite ore, combat, round trip")
	else:
		printerr("CARLOS_VERIFY FAIL: ", _errors)
	get_tree().quit(0 if _errors.is_empty() else 1)

func _movement() -> void:
	await _ticks(2)
	var point: Vector2 = _game.player.position
	var before: float = _game.clock.hours
	await _ticks(60)
	var idle_hour: float = _game.clock.hours - before
	_expect(_game.player.position.is_equal_approx(point), "idle movement")
	await _hold(&"move_right", 15)
	var walk_distance: float = _game.player.position.x - point.x
	point = _game.player.position
	before = _game.clock.hours
	Input.action_press(&"run")
	await _hold(&"move_right", 22)
	Input.action_release(&"run")
	var run_distance: float = _game.player.position.x - point.x
	var run_hour: float = _game.clock.hours - before
	_expect(absf(walk_distance / 15.0 - 1.8) < 0.3, "walk speed")
	_expect(absf(run_distance / 22.0 - 3.0) < 0.3, "run speed")
	_expect(absf(run_hour / 22.0 - idle_hour / 60.0) < 0.002, "movement changed the clock rate")
	point = _game.player.position
	await _ticks(1)
	_expect(_game.player.position.is_equal_approx(point) and _game.player.velocity.is_zero_approx(),
		"release did not stop on the next physics step")
	await _ticks(10)
	_expect(_game.player.position.is_equal_approx(point), "drift after release")

	Input.action_press(&"run")
	await _hold(&"move_left", 170)
	Input.action_release(&"run")
	var edge: float = _game.player.position.x
	_expect(edge >= 14.8 and edge <= 15.5, "world boundary collision at x=%.2f" % edge)
	await _go(Vector2(354, 306))
	await _go(Vector2(354, 272))
	await _hold(&"move_up", 30)
	_expect(_game.player.position.y >= 261.8, "market stall collision")

func _market_visit() -> void:
	_expect(_game.salma.at_work, "Salma did not walk to the market")
	var reserve: Vector2i = _game.market.totals()
	await _tap(KEY_E)
	_expect(_game.hud.is_market_open(), "market did not open at stall")
	var point: Vector2 = _game.player.position
	await _hold(&"move_right", 6)
	_expect(_game.player.position.is_equal_approx(point), "movement continued inside market modal")
	_game.hud.market_action.emit(&"buy")
	_expect(_game.market.ore == 1 and _game.market.copper == 8 and _game.market.merchant_ore == 2,
		"purchase did not transfer exact amounts")
	_game.hud.market_action.emit(&"list")
	_game.hud.market_action.emit(&"list")
	_expect(_game.market.has_offer and _game.market.ore == 0, "offer did not reserve exactly one ore")
	_game.hud.market_action.emit(&"cancel")
	_game.hud.market_action.emit(&"cancel")
	_expect(not _game.market.has_offer and _game.market.ore == 1, "cancel duplicated or lost escrow")
	_game.hud.market_action.emit(&"list")
	await _tap(KEY_ESCAPE)
	_expect(not _game.hud.is_market_open(), "Escape did not close market")
	await _wait_until(func() -> bool: return not _game.market.has_offer, 720)
	_expect(_game.adel.at_work and _game.market.buyer_ore == 1 and _game.market.buyer_copper == 10
		and _game.market.copper == 16, "buyer did not actually exchange payment and iron")
	_expect(_game.market.totals() == reserve, "trade changed total copper or ore")
	_game.hud.market_action.emit(&"buy")
	_expect(_game.market.copper == 16, "market action accepted without panel")

func _mine() -> void:
	await _go(Vector2(354, 306))
	await _go(Vector2(585, 306))
	await _go(Vector2(585, 235))
	var reserve: Vector2i = _game.market.totals()
	for attempt in range(4):
		await _tap(KEY_E)
	_expect(_game.market.vein_ore == 0 and _game.market.ore == 3 and _game.market.totals() == reserve,
		"mining did not conserve finite ore")

func _fight_and_return() -> void:
	await _go(Vector2(585, 306))
	await _go(Vector2(900, 306))
	_expect(_game.player.position.x >= 768.0 and _game._place == "البرية", "natural wilderness crossing")
	await _tap(KEY_SPACE)
	_expect(_game.wolf.hp == 6 and _game.player.swing > 0.0, "out-of-range swing or animation")
	await _ticks(21)
	Input.action_press(&"move_right")
	await _wait_until(func() -> bool:
		return _game.player.position.distance_to(_game.wolf.position) < 33.0, 110)
	Input.action_release(&"move_right")
	for hit in range(3):
		await _tap(KEY_SPACE)
		await _ticks(20)
	_expect(_game.wolf.hp == 0 and _game.wolf.collision_layer == 0, "wolf was not defeated in real-time combat")
	_expect(_game.player.hp < _game.player.max_hp, "wolf did not retaliate")
	await _go(Vector2(700, 306))
	_expect(_game._place == "قرية كارلوس", "return crossing")
	await _tap(KEY_E)
	_expect(not _game.hud.is_market_open(), "remote market opened")

func _evening() -> void:
	_game.clock.hours = 22.0
	_expect(_game.clock.daylight().r < 0.7, "night did not darken world")
	await _wait_until(func() -> bool:
		return _at_home(_game.salma) and _at_home(_game.adel) and _at_home(_game.miner), 420)
	_expect(_at_home(_game.salma) and _at_home(_game.adel) and _at_home(_game.miner),
		"residents failed to walk home after shift")
	_game.clock.hours = 31.0
	_expect(_game.clock.day == 2 and _game.clock.daylight().is_equal_approx(Color.WHITE), "day did not roll over")

func _at_home(resident: Node) -> bool:
	return resident.actor.position.distance_squared_to(resident.route[0]) < 1.0

func _economy_rejections() -> void:
	var ledger := Economy.new()
	_expect(not ledger.list(10.0) and not ledger.cancel(), "accepted missing ore or offer")
	_expect(ledger.buy() and ledger.list(10.0), "fixture listing")
	_expect(not ledger.settle(20.0, false) and not ledger.settle(20.0, true), "sold without buyer/inspection")
	_expect(ledger.cancel() and not ledger.settle(21.1, true), "settled canceled listing")
	_expect(ledger.list(21.1) and ledger.settle(22.2, true) and not ledger.settle(22.2, true),
		"duplicate settlement")
	_expect(ledger.buy() and ledger.list(22.2) and ledger.settle(23.3, true), "second funded sale")
	_expect(ledger.buy() and ledger.list(23.3) and not ledger.settle(24.4, true) and not ledger.buy(),
		"unfunded buyer or depleted merchant")

func _go(point: Vector2) -> void:
	await _axis(point.x, true)
	await _axis(point.y, false)
	_expect(_game.player.position.distance_to(point) <= 5.0, "route blocked toward %s at %s" % [point, _game.player.position])

func _axis(target: float, horizontal: bool) -> void:
	var coordinate := func() -> float: return _game.player.position.x if horizontal else _game.player.position.y
	var forward: StringName = &"move_right" if horizontal else &"move_down"
	var backward: StringName = &"move_left" if horizontal else &"move_up"
	var distance: float = target - coordinate.call()
	if absf(distance) <= 1.7:
		return
	var action := forward if distance > 0.0 else backward
	var sign_of_travel := signf(distance)
	Input.action_press(action)
	await _wait_until(func() -> bool: return (target - coordinate.call()) * sign_of_travel <= 1.7, 550)
	Input.action_release(action)
	await _ticks(1)

func _hold(action: StringName, steps: int) -> void:
	Input.action_press(action)
	await _ticks(steps)
	Input.action_release(action)

func _tap(key: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.pressed = true
	Input.parse_input_event(event)
	Input.flush_buffered_events()
	await _ticks(2)
	event = InputEventKey.new()
	event.physical_keycode = key
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func _wait_until(condition: Callable, steps: int) -> void:
	for attempt in range(steps):
		if condition.call():
			return
		await _ticks(1)

func _ticks(steps: int) -> void:
	for step in range(steps):
		await get_tree().physics_frame

func _expect(condition: bool, message: String) -> void:
	if not condition:
		_errors.append(message)
		printerr(message)
