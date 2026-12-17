extends SceneTree

const Game = preload("res://game.tscn")
const Slot = preload("res://character_slots.gd")
const Journey = preload("res://journey_state.gd")
const Life = preload("res://monster_lifecycle.gd")
const Growth = preload("res://progression.gd")
const Cave = preload("res://cave_interior.gd")
const ID := "dddddddddddddddddddddddddddddddd"
var checks := 0
var errors: Array[String] = []
var metrics := {}

func _initialize() -> void: call_deferred("_run")

func check(ok: bool, note: String) -> bool:
	checks += 1
	if not ok: errors.append(note)
	return ok

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if check(OS.get_environment("CARLOS_P9_PROGRESSION_TEST") == "1"
		and not DirAccess.dir_exists_absolute(ProjectSettings.globalize_path("user://saves")), "isolated fresh user root"):
		if not args.is_empty() and args[0].begins_with("--visual="):
			await _visual(args[0].trim_prefix("--visual="))
		else:
			await _experience()
			_repeat_trial()
	print("CARLOS_P9_PROGRESSION_EXPERIENCE ", JSON.stringify({"checks": checks, "errors": errors, "metrics": metrics}))
	quit(0 if errors.is_empty() else 1)

func _game(id: String) -> Node:
	var game := Game.instantiate()
	game.boot_mode = &"fresh"
	game.test_persistence_override = true
	game.character_id = id
	game.save_directory = Slot.path_for(id)
	root.add_child(game)
	current_scene = game
	_pause(game)
	return game

func _pause(game: Node) -> void:
	game.set_process(false)
	game.set_physics_process(false)
	game.clock.set_process(false)

func _find(game: Node, id: StringName) -> Dictionary:
	for threat in game.combat.all_threats():
		if threat.id == id: return threat
	return {}

func _kill(game: Node, id: StringName) -> bool:
	var threat := _find(game, id)
	return not threat.is_empty() and game.combat.damage_threat(threat, threat.actor, 100, &"sword")

func _key(game: Node, code: Key, gameplay := false) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = true
	game._input(event)
	if gameplay: game._unhandled_input(event)

func _pad(game: Node, code: JoyButton) -> void:
	for pressed in [true, false]:
		var event := InputEventJoypadButton.new()
		event.button_index = code
		event.pressed = pressed
		game._input(event)

func _move(game: Node, point: Vector2) -> void:
	game.player.position = point
	game.player.reset_physics_interpolation()
	game._update_context(false)

func _experience() -> void:
	var game := _game(ID)
	game.lifecycle.advance(game.clock.hours, Vector2(-900, -900))
	var camp: Vector2 = Journey.POINTS.oak.position
	check(game.hud._soul_card.visible and game.hud._soul_label.text.contains("0"), "persistent empty wallet in the game HUD")
	_move(game, camp)
	_key(game, KEY_E, true)
	game._physics_process(1.0 / 60.0)
	check(game.rest_panel.is_open() and game.rest_panel._level_button.disabled and game.rest_panel._reason.text.contains("80"),
		"keyboard opens camp and shortage is explicit")
	check(game.rest_panel._offer.text.contains("التالي 2") and game.rest_panel._line.text.contains("نقاط التطوير 0"),
		"camp has next level and free points")
	game.rest_panel.close()
	var copper: int = game.trade.player[&"copper"]
	check(_kill(game, &"slime_spring") and _kill(game, &"bear_ruins"), "two actual typed encounters settle")
	var carried: int = game.journey.state.essence
	check(carried == 110 and game.hud._soul_label.text.contains("110")
		and game.hud._soul_gain_label.text.contains("+110") and game.trade.player[&"copper"] == copper, "wallet plus compact summed award separate from copper")
	check(not _kill(game, &"slime_spring") and game.hud._recent_soul_gain == carried, "duplicate death does not flash a second gain")
	game._return_to_village()
	check(game.hud._soul_label.text.contains("0") and not game.hud._soul_gain_card.visible
		and game.journey.state.drop.amount == carried, "death refreshes carried wallet and clears old gain")
	_move(game, game.journey.state.drop.point)
	check(game._recover_essence() and game.hud._soul_label.text.contains(str(carried))
		and not game.hud._soul_gain_card.visible, "recovery visibly restores the carried wallet without a kill label")

	# The camp's arrows/Enter adapter and controller use the same buttons.
	_move(game, camp)
	_key(game, KEY_E, true)
	game._physics_process(1.0 / 60.0)
	_key(game, KEY_RIGHT)
	_key(game, KEY_DOWN)
	check(game._pad_menu.current == game.rest_panel._level_button, "arrows reach the real level button")
	_key(game, KEY_ENTER)
	check(game.rest_panel._confirm_level and game.journey.level() == 1, "first Enter arms only")
	_key(game, KEY_ENTER)
	check(game.journey.level() == 2 and game.progression.attribute_points() == 2
		and game.journey.state.essence == carried - 80 and game.hud._toast.text.contains("المستوى 2"), "second Enter buys exactly one level")
	game.rest_panel.close()

	check(_kill(game, Cave.GUARDIAN_ID) and _kill(game, &"armored_ruin") and _kill(game, &"goblin_pass"),
		"earned the test budget through current encounters")
	_move(game, camp)
	_pad(game, JOY_BUTTON_A)
	game._physics_process(1.0 / 60.0)
	_pad(game, JOY_BUTTON_DPAD_RIGHT)
	_pad(game, JOY_BUTTON_DPAD_DOWN)
	check(game.rest_panel.is_open() and game._pad_menu.current == game.rest_panel._level_button,
		"controller A and D-pad navigate the actual camp")
	_pad(game, JOY_BUTTON_A)
	_pad(game, JOY_BUTTON_A)
	check(game.journey.level() == 3 and game.progression.attribute_points() == 4, "controller confirms purchase")
	check(game.buy_soul_level(3, game.journey.level_cost()) and game.progression.attribute_points() == 6,
		"purchase for the test budget of six points")
	game.rest_panel.close()

	var old_mastery: Dictionary = game.progression.state.masteries.duplicate(true)
	_move(game, camp)
	_key(game, KEY_C, true)
	check(game.progression_panel.is_open(), "keyboard opens character progression")
	var panel: Node = game.progression_panel
	panel._body.get_child(1).pressed.emit()
	check(panel._preview.text.contains("ضرر أول ضربة") and game.progression.attribute_rank(&"strength") == 0,
		"preview gives strength effect before expense")
	var damage: int = game.combat.item_attack_preview(&"starter_sword").damage
	game._keyboard_menu_focus = true
	game._sync_pad_menu()
	check(game._pad_menu.current == panel._confirm, "keyboard focus selects the pending attribute confirmation")
	_key(game, KEY_ENTER)
	check(game.progression.attribute_rank(&"strength") == 1 and game.combat.item_attack_preview(&"starter_sword").damage == damage + 1,
		"keyboard confirms strength and the first real attack profile changes")
	panel.close()
	var before_hp: int = game.player.hp
	var before_max: int = game.player.max_hp
	check(game.progression.attribute_preview(&"vitality").contains(str(before_max + 2))
		and game.progression.spend_attribute(&"vitality") and game.player.max_hp == before_max + 2 and game.player.hp == before_hp,
		"vitality changes maximum health without healing")
	var speed: float = game.progression.walk_speed()
	var reach: float = game.combat.weapon_profile(&"sword").range
	check(game.progression.attribute_preview(&"agility").contains(str(int(speed + 3))) and game.progression.spend_attribute(&"agility")
		and game.progression.walk_speed() == speed + 3 and is_equal_approx(game.combat.weapon_profile(&"sword").range, reach * 1.01),
		"agility changes live movement speed and weapon reach")
	game.hero_kit.state.owned[&"iron_coat"] = true
	game.equip_gear(&"iron_coat")
	var capacity: float = game.combat.resources.capacity.x
	var cooldown: float = game.combat.weapon_profile(&"sword").cooldown
	check(game.progression.attribute_preview(&"endurance").contains("حمل التجهيز 2 إلى 2")
		and game.progression.spend_attribute(&"endurance") and game.combat.resources.capacity.x == capacity + 5
		and game.combat.weapon_profile(&"sword").cooldown < cooldown and game.armory.equipped_load() == 2,
		"endurance preview distinguishes the unchanged load at an odd rank from stamina and timing")
	var before_mana: float = game.combat.resources.capacity.y
	var before_magic: int = game.combat.spell_power.call()
	check(game.progression.spend_attribute(&"intellect") and game.combat.resources.capacity.y == before_mana + 6
		and game.combat.spell_power.call() == before_magic and game.progression.attribute_preview(&"intellect").contains("شفاء الترميم 2 إلى 3"),
		"intellect gains mana every rank and previews the real spell threshold")
	game.player.hp = 1
	game.combat._spell_effect({"id": &"mend", "aim": Vector2.RIGHT})
	var prior_mend: int = game.player.hp
	check(game.progression.spend_attribute(&"intellect") and game.progression.attribute_points() == 0, "spent the sixth point")
	game.player.hp = 1
	game.combat._spell_effect({"id": &"mend", "aim": Vector2.RIGHT})
	check(game.combat.resources.capacity.y == before_mana + 12 and game.combat.spell_power.call() == before_magic + 1
		and game.player.hp == prior_mend + 1 and game.progression.state.masteries == old_mastery,
		"actual Mend gains one, weapon mastery is independent")
	var saved: Dictionary = game.save_now()
	check(saved.ok, "existing format writes after the five choices: " + saved.error)
	var previous: Dictionary = game._save_store.read()
	if check(previous.ok and previous.state.rules == &"CARLOS_GODOT_06", "CARLOS06 reads unchanged after spending"):
		var restored: Node = game._replace_session(&"resume", previous.state, "اختبار", ID)
		if check(restored != null, "fresh scene restores the spend"):
			game = restored
			_pause(game)
			check(game.progression.attribute_rank(&"intellect") == 2 and game.journey.level() == 4
				and game.progression.state.masteries == old_mastery, "readback keeps all progression and mastery")
	_move(game, camp)
	game.journey.state.start_level = 13
	game.journey.state.purchases = 0
	game.journey.state.essence = 5000
	game.rest_panel.open()
	check(game.progression.remaining_attribute_ranks() == 19 and game.progression.attribute_points() == 18,
		"derived boundary permits the last useful purchase")
	check(game.buy_soul_level(13, game.journey.level_cost()), "one usable rank still permits level fourteen")
	var wallet: int = game.journey.state.essence
	game.rest_panel.refresh()
	check(game.soul_level_blocker() == &"ranks_covered" and game.rest_panel._level_button.disabled
		and not game.buy_soul_level(14, game.journey.level_cost()) and wallet == game.journey.state.essence,
		"unusable additional levels are blocked without a wallet change")
	metrics.attributes = {"vitality": game.player.max_hp, "walk": game.progression.walk_speed(),
		"stamina": game.combat.resources.capacity.x, "mana": game.combat.resources.capacity.y,
		"strength_opening_damage": game.combat.item_attack_preview(&"starter_sword").damage}
	game.free()

func _repeat_trial() -> void:
	var game := _game("a".repeat(32))
	var slime := _find(game, &"slime_spring")
	var started: float = game.clock.hours
	var earned := []
	for index in 3:
		if index > 0:
			var due: float = game.lifecycle.state.lives[slime.id].due
			while game.clock.hours < due: game._world_step(0.15, 0.0)
			game.lifecycle.advance(game.clock.hours, Journey.POINTS.oak.position)
		var before: int = game.journey.state.essence
		check(_kill(game, slime.id), "slime defeat in legal generation " + str(index))
		earned.append(game.journey.state.essence - before)
	check(earned == [30, 30, 30] and game.journey.state.essence >= game.journey.level_cost(), "three legal lives afford the first level")
	metrics.repeat = {"rewards": earned, "world_hours": game.clock.hours - started,
		"renewal_real_seconds_at_1x": 2.0 * Life.RESPAWN_HOURS * game.clock.SECONDS_PER_HOUR,
		"scope": "waiting between eligible respawns; movement and combat time excluded"}
	game.free()

func _visual(folder: String) -> void:
	if not check(DisplayServer.get_name() != "headless", "real Windows renderer"): return
	DirAccess.make_dir_recursive_absolute(folder)
	var game := _game("b".repeat(32))
	var camp: Vector2 = Journey.POINTS.oak.position
	var slime := _find(game, &"slime_spring")
	game.stream.ensure_region(&"forest")
	game.combat.set_region_active(&"forest", true)
	await physics_frame
	_move(game, slime.actor.position + Vector2(-17, 0))
	game._activate_player_camera()
	_kill(game, slime.id)
	await _capture(folder, "01-hud-souls.png")
	_move(game, camp)
	game.rest_panel.open()
	game.hud.set_modal_active(true, true)
	await _capture(folder, "02-camp-shortage.png")
	_kill(game, &"bear_ruins")
	game.rest_panel.refresh()
	game.rest_panel._level_button.pressed.emit()
	game.rest_panel._level_button.pressed.emit()
	await _capture(folder, "03-camp-purchased.png")
	game.rest_panel.close()
	game._toggle_progression()
	game.progression_panel._body.get_child(9).pressed.emit()
	game.hud.set_modal_active(true, true)
	await _capture(folder, "04-attribute-preview.png")
	game.progression_panel.close()
	game._toggle_equipment()
	game.hud.set_modal_active(true, true)
	await _capture(folder, "05-bag-resources.png")
	game.free()

func _capture(folder: String, name: String) -> void:
	for frame in 6: await process_frame
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(folder.path_join(name)) == OK, "captured " + name)
