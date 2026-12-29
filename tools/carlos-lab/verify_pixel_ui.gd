extends SceneTree

var checks := 0
var failures: Array[String] = []


func _initialize() -> void:
	run.call_deferred()


func expect(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures.append(label)
		push_error(label)


func frames(count: int) -> void:
	for i in count:
		await physics_frame
		await process_frame


func key(game: Node, code: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = true
	game._input(event)
	game._unhandled_input(event)


func joy(game: Node, button: JoyButton) -> void:
	for pressed in [true, false]:
		var event := InputEventJoypadButton.new()
		event.button_index = button
		event.pressed = pressed
		game._input(event)


func values(game: Node, name: String) -> void:
	var hud = game.hud
	var resources: Dictionary = game.combat.resources.state
	var caps: Vector2 = game.combat.resources.capacity
	expect(hud._health.value == game.player.hp and hud._health.max_value == game.player.max_hp
		and hud._health_number.text == "%d / %d" % [game.player.hp, game.player.max_hp], name + " health")
	expect(is_equal_approx(hud._stamina_bar.value, float(resources.stamina))
		and is_equal_approx(hud._stamina_bar.max_value, caps.x)
		and hud._stamina_number.text == "%d / %d" % [floori(resources.stamina + 0.000001), int(caps.x)], name + " stamina")
	expect(is_equal_approx(hud._mana_bar.value, float(resources.mana))
		and is_equal_approx(hud._mana_bar.max_value, caps.y)
		and hud._mana_number.text == "%d / %d" % [floori(resources.mana + 0.000001), int(caps.y)], name + " mana")
	expect(hud._carried_souls == game.journey.state.essence and hud._soul_card.visible
		and hud._soul_label.text == "الأرواح %d" % game.journey.state.essence, name + " souls")


func capture(name: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	for arg in OS.get_cmdline_user_args():
		if not arg.begins_with("--screens="):
			continue
		await RenderingServer.frame_post_draw
		var path := arg.trim_prefix("--screens=").path_join(name + ".png")
		expect(root.get_texture().get_image().save_png(path) == OK, "capture " + name)


func run() -> void:
	var game = load("res://game.tscn").instantiate()
	game.boot_mode = &"fresh"
	game.test_persistence_override = true
	game.save_directory = "user://saves/tests/pixel-ui-%d" % OS.get_process_id()
	game.character_id = "0123456789abcdef0123456789abcdef"
	root.add_child(game)
	current_scene = game
	await frames(8)
	expect(game.session_started and game.world_definition == null and game.stream.loaded.has(&"oak"), "original pixel world")
	var hud = game.hud
	for bar in [hud._health, hud._stamina_bar, hud._mana_bar]:
		expect(bar.is_visible_in_tree() and bar.get_parent() == hud._chrome and bar.position.x < 32
			and bar.position.y < 47 and bar.fill_mode == ProgressBar.FILL_BEGIN_TO_END, "top-left resource bar")
	expect(hud._soul_card.position.x > 450 and hud._soul_card.position.y < 25, "top-right soul counter")
	for id in [&"equipment", &"atlas", &"progression", &"session", &"help"]:
		expect(hud._dock_buttons[id].is_visible_in_tree() and hud._dock_buttons[id].get_global_rect().position.y >= 320, "primary dock: " + id)
	for id in [&"guild", &"news", &"mount"]:
		expect(not hud._dock_buttons[id].is_visible_in_tree(), "secondary dock: " + id)
	values(game, "spawn")
	await capture("After-01-Gameplay")
	key(game, KEY_F1)
	expect(hud._help_card.is_visible_in_tree() and hud._dock_buttons[&"guild"].is_visible_in_tree()
		and hud._dock_buttons[&"news"].is_visible_in_tree() and hud._dock_buttons[&"mount"].is_visible_in_tree()
		and hud._speed_button.is_visible_in_tree(), "keyboard opens shortcuts and secondary actions")
	expect(not hud._hint_card.visible, "interaction hint cannot cover the help controls")
	await capture("After-02-Controls")
	hud._dock_buttons[&"mount"].pressed.emit()
	expect(game.mount_panel.is_open() and not hud._help_card.visible, "secondary dock opens mount menu")
	game.mount_panel.close()
	await frames(2)
	key(game, KEY_M)
	expect(game.atlas.is_open(), "keyboard atlas")
	game.atlas.close()
	await frames(2)
	hud._dock_buttons[&"progression"].pressed.emit()
	expect(game.progression_panel.is_open(), "primary dock opens progression")
	game.progression_panel.close()
	await frames(2)
	key(game, KEY_I)
	expect(game.equipment.is_open(), "keyboard equipment")
	game.equipment.close()
	await frames(3)
	joy(game, JOY_BUTTON_Y)
	expect(game.equipment.is_open() and game._pad.using_pad, "Xbox Y opens equipment through normal routing")
	game.equipment.close()
	await frames(3)
	joy(game, JOY_BUTTON_B)
	expect(game._pad_quick and game._pad_menu.root == hud._chrome, "Xbox B opens quick navigation")
	game._close_pad_quick()
	await frames(3)

	key(game, KEY_V)
	await frames(4)
	expect(game.dodge.active() and game.combat.resources.state.stamina < game.combat.resources.capacity.x, "combat dodge spends stamina")
	game.player.hp -= 2
	game.combat.resources.state.mana = 73.0
	var slime: Dictionary = {}
	for threat in game.combat.threats:
		if threat.id == &"slime_spring":
			slime = threat
			break
	expect(not slime.is_empty() and game.combat.damage_threat(slime, slime.actor, 100, &"sword"),
		"real encounter issues souls through the current ledger")
	var carried: int = game.journey.state.essence
	expect(carried > 0, "defeated enemy credited a soul balance")
	game._update_inventory()
	game._update_action_hints("")
	hud.show_special("قدرة السلاح", true, 0.3, 1.0, true, 100)
	var momentum: Control = hud._momentum_caption.get_parent()
	expect(not hud._dodge_card.visible and not hud._guard_card.visible and not hud._special_card.visible
		and not momentum.visible, "combat cards stay hidden")
	hud.notify_pickup("التقطت غنيمة")
	expect(hud._toast_card.position.y <= 12 and hud._toast_card.size.y <= 18
		and hud._toast_card.size.x <= 220 and hud._toast_card.mouse_filter == Control.MOUSE_FILTER_IGNORE, "small passive combat notice")
	await frames(1)
	values(game, "combat")
	await capture("After-03-Combat")

	hud._toast_card.hide()
	hud.notify_discovery("اكتشاف · عين السنديان")
	hud.update_discovery(0.1, true)
	expect(hud._discovery_card.visible and hud._discovery_card.position.y < 65
		and hud._discovery_card.size.x < 180, "small discovery notice")
	hud.update_discovery(0.1, false)
	expect(not hud._discovery_card.visible, "discovery never covers an encounter")

	await frames(30)
	game.player.position = Vector2(306, 306)
	game.player.velocity = Vector2.ZERO
	expect(game._rest_here(), "actual campfire rest")
	await frames(2)
	values(game, "rest")
	expect(game.player.hp == game.player.max_hp and game.combat.resources.state.mana == game.combat.resources.capacity.y, "campfire restores both pools and health")
	game.player.hp = 0
	game._return_to_village()
	await frames(2)
	values(game, "defeat and respawn")
	expect(game.journey.state.essence == 0 and game.journey.state.drop.get("amount", 0) == carried, "defeat clears the counter and drops the old balance")

	expect(game.journey.take(), "existing pile restores carried souls")
	game._update_inventory()
	game.player.hp -= 1
	game.combat.resources.state.stamina = 58.0
	game.combat.resources.state.mana = 71.0
	var written: Dictionary = game.save_now()
	var disk: Dictionary = game._save_store.read()
	expect(written.ok and disk.ok, "isolated disk save: %s / %s" % [written.get("error",""), disk.get("error","")])
	if disk.ok:
		var resumed = game._replace_session(&"resume", disk.state, "كارلوس", game.character_id)
		expect(resumed != null and resumed.load_result.ok, "reloads the original game")
		if resumed != null:
			await frames(2)
			values(resumed, "reload")
			expect(resumed.player.hp < resumed.player.max_hp and resumed.combat.resources.state.mana < resumed.combat.resources.capacity.y, "saved resource state survives reload")
	print("CARLOS_PIXEL_UI %s %d/%d %s" % ["PASS" if failures.is_empty() else "FAIL", checks - failures.size(), checks, JSON.stringify(failures)])
	quit(0 if failures.is_empty() else 1)
