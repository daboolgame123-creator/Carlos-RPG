extends SceneTree

const Feedback = preload("res://operation_feedback.gd")
var _checks := 0
var _errors: Array[String] = []

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var game = load("res://game.tscn").instantiate()
	game.boot_mode = &"fresh"
	root.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	game.clock.set_process(false)
	_expect(game.clock.rate == 1, "world speed default")
	for rate in [2, 4, 1]:
		game.hud._speed_button.pressed.emit()
		_expect(game.clock.rate == rate and game.hud._speed_button.text == "×%d" % rate, "speed UI cycle")
	var before: Dictionary = game._snapshot.capture(game)
	_expect(not game.armory.buy(&"oak_spear", &"oak") and game.armory.last_error == &"too_far", "remote weapon reason")
	_expect(game._snapshot.capture(game) == before and game.hud._toast.text == Feedback.message(&"too_far"), "rejection mutated state or failed visible Arabic feedback")
	game.player.position = Vector2(354, 274)
	_expect(not game.armory.buy(&"oak_spear", &"oak") and game.armory.last_error == &"merchant_absent", "absent merchant reason")
	game.clock.hours = 23.0
	_expect(not game.armory.buy(&"oak_spear", &"oak") and game.armory.last_error == &"closed", "closed shop reason")
	game.clock.hours = 7.7
	game.residents[&"salma"].unbind()
	game.residents[&"salma"].position = Vector2(354, 274)
	game.residents[&"salma"]._waypoint = 4
	game.trade.player[&"copper"] -= 14
	game.trade.villages[&"oak"].merchant_copper += 14
	before = game._snapshot.capture(game)
	_expect(not game.armory.buy(&"oak_spear", &"oak") and game.armory.last_error == &"funds", "cash reason")
	_expect(game._snapshot.capture(game) == before, "insufficient cash changed ownership/wallet")
	game.trade.player[&"copper"] += 14
	game.trade.villages[&"oak"].merchant_copper -= 14
	_expect(not game.armory.buy(&"starter_sword", &"oak") and game.armory.last_error == &"stock", "stock reason")
	_expect(not game.combat.equip(&"axe") and game.combat.last_error == &"not_owned", "equipment reason")
	_expect(not game.progression.spend_attribute(&"strength") and game.progression.last_error == &"points", "development points reason")
	game.hud.open_market()
	game.residents[&"salma"].position = Vector2(180, 350)
	game._update_inventory()
	_expect(game.hud._buy_button.disabled and game.hud._buy_button.tooltip_text == Feedback.message(&"merchant_absent"), "market disabled reason not available")
	game.residents[&"salma"].position = Vector2(354, 274)
	game._toggle_equipment()
	_expect(game.equipment._equip_button.disabled and not game.equipment._equip_button.tooltip_text.is_empty(), "equipment disabled reason absent")
	game._toggle_progression()
	game.progression_panel._selection = &"strength"
	game.progression_panel.refresh()
	_expect(game.progression_panel._confirm.disabled and game.progression_panel._confirm.tooltip_text == Feedback.message(&"points"), "points tooltip absent")
	game.progression_panel.close()
	game.player.position = game.economy.player_site(&"smith")
	game.economy.set_player_presence(game.player.position)
	_expect(not game.economy.begin_player_work(&"smith", game.clock.hours, true) and game.economy.last_error == &"materials", "production materials reason")
	game._open_work(&"smith")
	_expect(game.livelihood._own.disabled and game.livelihood._own.tooltip_text == Feedback.message(&"materials"), "production disabled reason absent")
	game.livelihood.close()
	game.player.position = game.economy.player_site(&"mine")
	game.economy.set_player_presence(game.player.position)
	_expect(game.economy.begin_player_work(&"mine", game.clock.hours), "work cancellation fixture")
	game._player_was_working = true
	game.player.position = game.SPAWN
	game._economy_elapsed = 0.15
	game._world_step(1.0 / 60.0, 0.0)
	_expect(game.economy.player_job.is_empty() and game.economy.last_error == &"left_work" \
		and game.hud._toast.text == Feedback.message(&"left_work"), "leaving work reason overwritten as successful completion")
	_expect(game.world_audit().valid and game.trade.player[&"copper"] == 14, "failed/cancelled operations broke conservation")
	game.player.position = game.guild.HALL
	game._toggle_guild()
	game._open_session_menu()
	_check_buttons(game)
	for code in Feedback.MESSAGES:
		_expect(not Feedback.message(code).is_empty(), "empty Arabic operation reason")
	game.queue_free()
	await process_frame
	if _errors.is_empty(): print("CARLOS_FEEDBACK PASS checks=%d" % _checks)
	else:
		for error in _errors: printerr(error)
	quit(0 if _errors.is_empty() else 1)

func _check_buttons(node: Node) -> void:
	for child in node.get_children():
		if child is Button and child.disabled:
			_expect(not child.tooltip_text.is_empty(), "unexplained disabled button: " + child.text)
		_check_buttons(child)

func _expect(condition: bool, message: String) -> void:
	_checks += 1
	if not condition: _errors.append(message)
