extends Node

const Economy = preload("res://market.gd")
var _game: Node
var _errors: Array[String] = []

func run(game: Node) -> void:
	_game = game
	_expect(ProjectSettings.get_setting("application/config/use_custom_user_dir", false)
		and ProjectSettings.get_setting("application/config/custom_user_dir_name", "") == "CarlosRPG",
		"player data directory is not configured independently")
	_economy()
	await _movement()
	await _oak_trade_and_gather()
	await _atlas()
	await _region_journey()
	await _return_and_routines()
	_expect(_game.stream.max_loaded <= 2, "loaded all three region scenes")
	_expect(_game.trade.totals() == {&"copper": 56, &"iron_ore": 6, &"grain": 9, &"wood": 7},
		"integration changed total resources")
	if _errors.is_empty():
		print("CARLOS_VERIFY PASS: movement, clock, 8 routines, finite trade, escrow, bridge, 3 regions, streaming, discovery, atlas, combat, round trip")
	else:
		printerr("CARLOS_VERIFY FAIL: ", _errors)
	get_tree().quit(0 if _errors.is_empty() else 1)

func _movement() -> void:
	await _ticks(2)
	_expect(_game.stream.loaded.keys() == [&"oak"], "startup eagerly loaded remote regions")
	_expect(_game.residents.size() == 8, "resident roster")
	var names: Array = []
	for resident in _game.residents.values():
		_expect(resident.definition.title not in names, "duplicate resident name")
		names.append(resident.definition.title)
	_expect(not is_instance_valid(_game.residents[&"layla"].actor), "distant actor loaded at startup")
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
	_expect(absf(walk_distance / 15.0 - 1.8) < 0.3, "walk speed regression")
	_expect(absf(run_distance / 22.0 - 3.0) < 0.3, "run speed regression")
	_expect(absf(run_hour / 22.0 - idle_hour / 60.0) < 0.002, "clock coupled to movement")
	point = _game.player.position
	await _ticks(1)
	_expect(_game.player.position.is_equal_approx(point) and _game.player.velocity.is_zero_approx(), "release did not stop")
	await _ticks(10)
	_expect(_game.player.position.is_equal_approx(point), "drift after release")
	Input.action_press(&"run")
	await _hold(&"move_left", 170)
	Input.action_release(&"run")
	var edge: float = _game.player.position.x
	_expect(edge >= 14.8 and edge <= 15.5, "outer boundary collision at %.2f" % edge)
	await _go(Vector2(354, 306))
	await _go(Vector2(354, 272))
	await _hold(&"move_up", 30)
	_expect(_game.player.position.y >= 261.8, "market collision")

func _oak_trade_and_gather() -> void:
	_expect(_game.residents[&"salma"].at_work, "Salma did not walk to market")
	await _tap(KEY_E)
	_expect(_game.hud.is_market_open(), "E failed to open market")
	var point: Vector2 = _game.player.position
	await _hold(&"move_right", 6)
	_expect(_game.player.position.is_equal_approx(point), "market modal leaked movement")
	_game.hud.market_action.emit(&"buy")
	_expect(_game.trade.player[&"iron_ore"] == 1 and _game.trade.player[&"copper"] == 8, "purchase transfer")
	_game.hud.market_action.emit(&"list")
	_game.hud.market_action.emit(&"list")
	_expect(_game.trade.player[&"iron_ore"] == 0, "escrow duplicated ore")
	_game.hud.market_action.emit(&"cancel")
	_game.hud.market_action.emit(&"cancel")
	_expect(_game.trade.player[&"iron_ore"] == 1, "cancel duplicated/lost ore")
	_game.hud.market_action.emit(&"list")
	await _tap(KEY_ESCAPE)
	_expect(not _game.hud.is_market_open(), "Escape failed to close market")
	await _wait_until(func() -> bool: return not _game.trade.villages[&"oak"].offers.has(&"iron_ore"), 720)
	_expect(_game.trade.player[&"copper"] == 16 and _game.trade.villages[&"oak"].bought[&"iron_ore"] == 1,
		"buyer transfer at market")
	_game.hud.market_action.emit(&"buy")
	_expect(_game.trade.player[&"copper"] == 16, "accepted action outside market panel")
	await _go(Vector2(354, 306))
	await _go(Vector2(585, 306))
	await _go(Vector2(585, 235))
	for attempt in range(4):
		await _tap(KEY_E)
	_expect(_game.trade.sources[&"iron_ore"] == 0 and _game.trade.player[&"iron_ore"] == 3, "finite mine")

func _atlas() -> void:
	await _tap(KEY_M)
	_expect(_game.atlas.is_open(), "M failed to open atlas")
	_expect(&"oak_market" in _game.discovered and &"iron_mine" in _game.discovered, "local discovery")
	_expect(&"willow_market" not in _game.discovered and &"spring" not in _game.discovered, "remote discovery leak")
	var point: Vector2 = _game.player.position
	await _hold(&"move_left", 4)
	_expect(_game.player.position.is_equal_approx(point), "atlas leaked movement")
	await _tap(KEY_ESCAPE)
	_expect(not _game.atlas.is_open(), "atlas close")

func _region_journey() -> void:
	await _go(Vector2(585, 306))
	await _go(Vector2(1800, 306), true)
	_expect(_game.current_region == &"forest" and _game.stream.loaded.has(&"forest"), "forest entry")
	await _go(Vector2(2400, 306), true)
	_expect(&"bridge" in _game.discovered, "bridge was not discovered by walking")
	_expect(not _game.stream.loaded.has(&"oak"), "western scene not unloaded")
	_expect(not is_instance_valid(_game.residents[&"salma"].actor), "western resident actor not unloaded")
	await _tap(KEY_SPACE)
	var wolf: CharacterBody2D = _game.combat.threats[0].actor
	_expect(wolf.hp == 6 and _game.player.swing > 0.0, "out-of-range strike or animation")
	await _ticks(21)
	Input.action_press(&"move_right")
	await _wait_until(func() -> bool: return _game.player.position.distance_to(wolf.position) < 33.0, 110)
	Input.action_release(&"move_right")
	for hit in range(3):
		await _tap(KEY_SPACE)
		await _ticks(20)
	_expect(wolf.hp == 0 and wolf.collision_layer == 0, "live road combat")
	_expect(_game.player.hp < _game.player.max_hp, "wolf did not retaliate")
	await _go(Vector2(2666, 306))
	await _go(Vector2(2666, 195))
	_expect(&"spring" in _game.discovered, "spring trail discovery")
	await _go(Vector2(2666, 306))
	await _go(Vector2(3426, 306), true)
	await _go(Vector2(3426, 274))
	_expect(_game.current_region == &"willow" and &"willow_market" in _game.discovered, "second village")
	_expect(_game.residents[&"layla"].at_work and _game.residents[&"faris"].at_work, "offscreen daily routines did not continue")
	await _tap(KEY_E)
	_game.hud.resource_requested.emit(&"grain")
	_game.hud.market_action.emit(&"buy")
	_expect(_game.trade.player[&"grain"] == 1 and _game.trade.player[&"copper"] == 13, "willow grain purchase")
	_game.hud.resource_requested.emit(&"iron_ore")
	_game.hud.market_action.emit(&"list")
	await _wait_until(func() -> bool: return not _game.trade.villages[&"willow"].offers.has(&"iron_ore"), 400)
	_expect(_game.trade.villages[&"willow"].bought[&"iron_ore"] == 1 and _game.trade.player[&"copper"] == 24,
		"inter-village iron sale")
	await _tap(KEY_ESCAPE)
	await _go(Vector2(3426, 306))
	await _go(Vector2(3657, 306))
	await _go(Vector2(3657, 235))
	await _tap(KEY_E)
	_expect(_game.trade.player[&"wood"] == 1, "wood stock pickup")
	await _go(Vector2(3657, 306))
	await _go(Vector2(3972, 306))
	await _go(Vector2(3972, 390))
	await _tap(KEY_E)
	_expect(_game.trade.player[&"grain"] == 2, "finite harvested wheat pickup")
	await _go(Vector2(3972, 306))
	await _go(Vector2(4397, 306), true)
	await _go(Vector2(4397, 525))
	_expect(&"canal_bridge" in _game.discovered, "irrigation bridge discovery")
	await _go(Vector2(4397, 306))

func _return_and_routines() -> void:
	await _go(Vector2(3972, 306))
	await _go(Vector2(354, 306), true)
	_expect(_game.current_region == &"oak" and _game.stream.loaded.has(&"oak"), "return to first village")
	_expect(_game.combat.threats[0].hp == 0, "unloaded road threat was regenerated")
	_expect(not _game.stream.loaded.has(&"willow"), "second village scene not unloaded")
	await _go(Vector2(354, 274))
	_game.clock.hours = floorf(_game.clock.hours / 24.0) * 24.0 + 10.0
	await _wait_until(func() -> bool: return _game.residents[&"adel"].at_work, 900)
	await _tap(KEY_E)
	_game.hud.resource_requested.emit(&"grain")
	_game.hud.market_action.emit(&"list")
	await _wait_until(func() -> bool: return not _game.trade.villages[&"oak"].offers.has(&"grain"), 400)
	_expect(_game.trade.villages[&"oak"].bought[&"grain"] == 1, "return grain sale")
	await _tap(KEY_ESCAPE)
	_game.clock.hours = floorf(_game.clock.hours / 24.0) * 24.0 + 22.0
	_expect(_game.clock.daylight().r < 0.7, "night lighting")
	await _wait_until(_all_home, 1300)
	_expect(_all_home(), "resident did not walk home after shift")
	for resident in _game.residents.values():
		_expect(resident.position.distance_to(resident.definition.route[0]) < 1.0, "home position persisted incorrectly")
	var morning: float = floorf(_game.clock.hours / 24.0) * 24.0 + 31.0
	_game.clock.hours = morning
	_expect(_game.clock.day >= 2 and _game.clock.daylight().is_equal_approx(Color.WHITE), "next day")
	_game.hud.market_action.emit(&"buy")
	_expect(not _game.hud.is_market_open(), "remote market action")

func _all_home() -> bool:
	for resident in _game.residents.values():
		if not resident.at_home:
			return false
	return true

func _economy() -> void:
	var ledger := Economy.new()
	var totals: Dictionary = ledger.totals()
	_expect(not ledger.buy(&"missing", &"wood") and not ledger.buy(&"oak", &"forged"), "invalid market/resource")
	_expect(not ledger.list_offer(&"oak", &"iron_ore", 10.0) and not ledger.cancel(&"oak", &"iron_ore"), "missing ore/offer")
	_expect(ledger.buy(&"oak", &"iron_ore") and ledger.list_offer(&"oak", &"iron_ore", 10.0), "fixture offer")
	_expect(not ledger.list_offer(&"willow", &"iron_ore", 10.0), "double-village escrow")
	_expect(ledger.settle(&"oak", 20.0, false).is_empty() and ledger.settle(&"oak", 20.0, true).is_empty(), "buyer absence/inspection")
	_expect(ledger.cancel(&"oak", &"iron_ore") and ledger.settle(&"oak", 21.1, true).is_empty(), "cancelled sale")
	_expect(ledger.list_offer(&"oak", &"iron_ore", 21.1) and ledger.settle(&"oak", 22.2, true) == [&"iron_ore"]
		and ledger.settle(&"oak", 22.2, true).is_empty(), "duplicate settlement")
	_expect(ledger.buy(&"oak", &"iron_ore") and ledger.list_offer(&"oak", &"iron_ore", 22.2)
		and ledger.settle(&"oak", 23.3, true) == [&"iron_ore"], "funded second sale")
	_expect(ledger.buy(&"oak", &"iron_ore") and ledger.list_offer(&"oak", &"iron_ore", 23.3)
		and ledger.settle(&"oak", 24.4, true).is_empty() and not ledger.buy(&"oak", &"iron_ore"), "unfunded buyer/depleted market")
	for attempt in range(4):
		ledger.gather(&"wood")
	_expect(ledger.sources[&"wood"] == 0 and ledger.player[&"wood"] == 3, "finite source overdraw")
	_expect(ledger.totals() == totals, "unit conservation")

func _go(point: Vector2, running := false) -> void:
	if running:
		Input.action_press(&"run")
	await _axis(point.x, true)
	await _axis(point.y, false)
	Input.action_release(&"run")
	_expect(_game.player.position.distance_to(point) <= 5.0, "blocked route to %s at %s" % [point, _game.player.position])

func _axis(target: float, horizontal: bool) -> void:
	var coordinate := func() -> float: return _game.player.position.x if horizontal else _game.player.position.y
	var forward: StringName = &"move_right" if horizontal else &"move_down"
	var backward: StringName = &"move_left" if horizontal else &"move_up"
	var distance: float = target - coordinate.call()
	if absf(distance) <= 2.8:
		return
	var action := forward if distance > 0.0 else backward
	var sign_of_travel := signf(distance)
	Input.action_press(action)
	await _wait_until(func() -> bool: return (target - coordinate.call()) * sign_of_travel <= 2.8, 4000)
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
