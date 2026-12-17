extends SceneTree

const Game = preload("res://game.tscn")
const Armory = preload("res://armory.gd")
const Combat = preload("res://combat.gd")
const Bag = preload("res://adventure_bag.gd")
const Slot = preload("res://character_slots.gd")
const Cave = preload("res://cave_interior.gd")
const Journey = preload("res://journey_state.gd")
const PROFILE := "cccccccccccccccccccccccccccccccc"
var checks := 0
var errors: Array[String] = []
var metrics := {}

func _initialize() -> void: call_deferred("_run")

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok: errors.append(label)
	return ok

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if not check(OS.get_environment("CARLOS_P9_LOOT_TEST") == "1"
		and not DirAccess.dir_exists_absolute(ProjectSettings.globalize_path("user://saves")), "isolated empty save root"):
		_finish()
		return
	if not args.is_empty() and args[0].begins_with("--visual="):
		await _visual(args[0].trim_prefix("--visual="))
	else:
		await _ground_loop()
		await _roster_and_equipment()
		await _adjacent_bundles()
		await _inventory_accuracy()
	_finish()

func _finish() -> void:
	print("CARLOS_P9_GROUND_LOOT ", JSON.stringify({"checks": checks, "errors": errors, "metrics": metrics}))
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

func _load_actor(game: Node, threat: Dictionary) -> void:
	game.stream.ensure_region(threat.region)
	game.combat.set_region_active(threat.region, true)

func _kill(game: Node, threat: Dictionary) -> bool:
	return game.combat.damage_threat(threat, threat.actor, 100, &"sword")

func _move(game: Node, point: Vector2) -> void:
	game.player.position = point
	game.player.reset_physics_interpolation()
	game._update_environment()
	game._update_context(false)

func _key_pickup(game: Node) -> void:
	var key := InputEventKey.new()
	key.physical_keycode = KEY_E
	key.keycode = KEY_E
	key.pressed = true
	game._unhandled_input(key)
	game._physics_process(1.0 / 60.0)

func _pad_pickup(game: Node) -> void:
	for state in [true, false]:
		var event := InputEventJoypadButton.new()
		event.button_index = JOY_BUTTON_A
		event.pressed = state
		game._input(event)
	game._physics_process(1.0 / 60.0)

func _ground_loop() -> void:
	var game := _game(PROFILE)
	var slime := _find(game, &"slime_spring")
	_load_actor(game, slime)
	await physics_frame
	check(_kill(game, slime), "slime defeated by actual combat")
	if not check(is_instance_valid(slime.actor.ground_loot), "slime loot appeared as a separate view"):
		game.free()
		return
	var ground: Node2D = slime.actor.ground_loot
	var point := ground.global_position
	var wallet: int = game.journey.state.essence
	check(ground.items == [&"gel", &"spring_pearl"] and wallet == Journey.SOULS.slime,
		"material and unique object appear; souls already carried")
	_move(game, point)
	check(game._hint.contains("هلام ×1") and game._hint.contains("لؤلؤة نبع الغابة ×1"), "prompt reads the actual bundle")
	var first: Dictionary = game.save_now()
	var saved: Dictionary = game._save_store.read()
	if not check(first.ok and saved.ok and saved.state.rules == &"CARLOS_GODOT_06", "uncollected bundle saved with current format"):
		game.free()
		return
	game.combat.set_region_active(slime.region, false)
	check(not is_instance_valid(slime.actor) or not slime.actor.is_inside_tree(), "leaving removes the streamed view")
	game.combat.set_region_active(slime.region, true)
	check(slime.actor.ground_loot.items == [&"gel", &"spring_pearl"], "stream return rebuilds the same pending bundle")
	var restored: Node = game._replace_session(&"resume", saved.state, "اختبار", PROFILE)
	if not check(restored != null, "load through the normal scene replacement"): return
	game = restored
	_pause(game)
	await physics_frame
	slime = _find(game, &"slime_spring")
	point = slime.actor.ground_loot.global_position
	check(game.journey.state.essence == wallet and slime.loot and slime.actor.ground_loot.items == [&"gel", &"spring_pearl"],
		"loading grants neither material nor souls")
	check(not game.combat._same_loot_area(point, Cave.ARRIVAL), "surface and cave are separate pickup spaces")
	var blocker := StaticBody2D.new()
	blocker.collision_layer = 1
	blocker.position = point + Vector2(10, 0)
	var shape := CollisionShape2D.new()
	var box := RectangleShape2D.new()
	box.size = Vector2(3, 18)
	shape.shape = box
	blocker.add_child(shape)
	game.add_child(blocker)
	_move(game, point + Vector2(20, 0))
	await physics_frame
	check(not game.combat.collect_loot() and slime.loot, "blocked interaction cannot transfer a bundle")
	blocker.free()
	await physics_frame
	_move(game, point)
	var gel: int = game.trade.player[&"gel"]
	_key_pickup(game)
	check(not slime.loot and game.trade.player[&"gel"] == gel + 1
		and game.adventure_bag.state.finds.get(&"spring_pearl", 0) == 1, "keyboard E transfers the bundle exactly once")
	check(game.hud._toast.text.contains("هلام ×1") and game.hud._toast.text.contains("لؤلؤة نبع الغابة ×1"),
		"receipt contains both names and quantities: " + game.hud._toast.text)
	check(not slime.actor.ground_loot.visible and game.journey.state.essence == wallet and game.world_audit().valid,
		"view cleared while soul balance and material accounting are preserved")
	check(game.save_now().ok, "claimed bundle saved")
	var collected: Dictionary = game._save_store.read()
	var final_scene: Node = game._replace_session(&"resume", collected.state, "اختبار", PROFILE)
	if not check(final_scene != null, "collected state reloaded"): return
	game = final_scene
	_pause(game)
	slime = _find(game, &"slime_spring")
	check(not slime.loot and not slime.actor.loot_visible and not game.combat.collect_loot(),
		"claimed item does not reappear after reload")
	var prior: int = game.lifecycle.state.lives[slime.id].generation
	for step in 1614: game._world_step(0.15, 0.0)
	game.lifecycle.advance(game.clock.hours, Vector2(-900, -900))
	_load_actor(game, slime)
	check(game.lifecycle.state.lives[slime.id].generation == prior + 1 and _kill(game, slime),
		"ordinary timed renewal opens the next generation")
	check(slime.actor.ground_loot.items == [&"gel"], "legal renewal restores the material and keeps the unique pearl claimed")
	_move(game, slime.actor.ground_loot.global_position)
	_pad_pickup(game)
	check(not slime.loot and game.trade.player[&"gel"] == gel + 2 and game.world_audit().valid,
		"controller A takes the renewed material through the normal input path")
	game.free()

func _roster_and_equipment() -> void:
	var game := _game("d".repeat(32))
	game.lifecycle.advance(game.clock.hours, Vector2(-900, -900))
	var seen := {}
	for threat in game.combat.all_threats():
		if threat.hp <= 0 or seen.has(threat.kind): continue
		_load_actor(game, threat)
		seen[threat.kind] = true
		check(_kill(game, threat), "defeat " + str(threat.kind))
		if not check(is_instance_valid(threat.actor) and is_instance_valid(threat.actor.ground_loot), "on-ground view " + str(threat.kind)):
			continue
		var view: Node2D = threat.actor.ground_loot
		check(view.items[0] == Combat.SPECIES[threat.kind].loot and view.visible, "correct material " + str(threat.kind))
	check(seen.size() == Combat.SPECIES.size(), "all eight types covered")
	var bag := Bag.new()
	var rolls := []
	for life in 40:
		var result := bag.corpse_find(&"wolf_road", &"wolf", &"forest", life)
		rolls.append(result)
		check(result == bag.corpse_find(&"wolf_road", &"wolf", &"forest", life), "same life roll " + str(life))
	check(rolls.has(&"wolf_fang") and rolls.has(&""), "bounded fang chance still produces both outcomes")
	var archer := _find(game, Cave.ARCHER_ID)
	_load_actor(game, archer)
	if archer.hp > 0: _kill(game, archer)
	_move(game, Cave.CHEST_POINT + Vector2(0, 24))
	await physics_frame
	game._sync_cave_chest()
	var cave: Node = game.stream.loaded[Cave.REGION_ID]
	if check(is_instance_valid(cave._blade_on_ground) and cave._blade_on_ground.visible
		and cave._blade_on_ground.items == [Armory.CAVE_BLADE], "existing chest award has its own equipment icon"):
		check(game._near_cave_chest(), "ground blade is reachable from the chest approach")
		_key_pickup(game)
		check(game.armory.state.owners[Armory.CAVE_BLADE] == &"player" and not cave._blade_on_ground.visible
			and game.hud._toast.text.contains("نصل الرحّال ×1"), "existing armory transfers one named gear item: " + str(game.player.position) + " " + game.hud._toast.text)
		check(not game._open_cave_chest() and game.world_audit().valid, "unique equipment does not regenerate")
	metrics.species = seen.size()
	game.free()

func _adjacent_bundles() -> void:
	var game := _game("a".repeat(32))
	var slime := _find(game, &"slime_spring")
	var wolf := _find(game, &"wolf_road")
	_load_actor(game, slime)
	_load_actor(game, wolf)
	await physics_frame
	wolf.actor.global_position = slime.actor.global_position
	wolf.position = slime.actor.global_position
	_kill(game, wolf)
	_kill(game, slime)
	var first: Vector2 = slime.actor.ground_loot.global_position
	var second: Vector2 = wolf.actor.ground_loot.global_position
	check(first.distance_to(second) >= 22.0, "coincident deaths project separate visible pickup anchors")
	_move(game, first)
	_key_pickup(game)
	check(not slime.loot and wolf.loot, "one key press selects only the nearest adjacent bundle")
	_move(game, second)
	_pad_pickup(game)
	check(not wolf.loot and game.world_audit().valid, "adjacent second bundle stays reachable by controller")
	game.free()

func _inventory_accuracy() -> void:
	var game := _game("e".repeat(32))
	var target := _find(game, &"bear_ruins")
	_load_actor(game, target)
	if not check(is_instance_valid(target.actor), "real target actor for attack comparisons"):
		game.free()
		return
	await physics_frame
	var anchor: Vector2 = target.actor.position
	for offset in [Vector2(-24, 0), Vector2(24, 0), Vector2(0, 24), Vector2(0, -24)]:
		if game.mount.clear_at(anchor + offset, 7) and not game.combat._blocked(anchor + offset, anchor):
			_move(game, anchor + offset)
			break
	game.hero_kit.state.weapon_ranks[&"starter_sword"] = 1
	var long_blade: Dictionary = game.combat.item_attack_preview(&"oak_sword")
	check(long_blade.damage == 3 and game.armory.state.equipped == &"starter_sword",
		"unranked long sword never inherits the active sword rank")
	game.hero_kit.state.owned[&"iron_coat"] = true
	game.hero_kit.state.slots[&"torso"] = &"iron_coat"
	check(game.combat.item_attack_preview(&"starter_sword").normal_stamina == 10,
		"equipped iron coat makes the sword preview ten")
	var rows := []
	for id in [&"starter_sword", &"oak_sword", &"oak_axe", &"oak_spear", &"oak_dagger", &"oak_bow"]:
		game.armory.state.owners[id] = &"player"
		check(game.combat.equip(id), "equip fixture " + str(id))
		game.combat.resources.reset()
		var preview: Dictionary = game.combat.item_attack_preview(id)
		var before: int = target.actor.hp
		var aim: Vector2 = game.player.position.direction_to(target.actor.position)
		game.combat.attack(aim)
		var paid: float = 100.0 - game.combat.resources.state.stamina
		check(paid == preview.normal_stamina, "real stamina debit matches " + str(id))
		for frame in 36:
			if target.actor.hp != before: break
			game.combat.tick(1.0 / 60.0)
		check(before - target.actor.hp == preview.damage, "real damage matches selected first hit " + str(id))
		var landed: int = before - target.actor.hp
		game.combat.clear_boundary_attacks()
		game.combat._attack_cooldown = 0.0
		game.combat.momentum.set_enabled(false)
		game.combat.special.reset()
		game.combat.resources.reset()
		var focused: bool = game.combat.begin_special(aim)
		var focus_paid: float = 100.0 - game.combat.resources.state.stamina
		check(focused and focus_paid == preview.focus_stamina, "real focused stamina matches " + str(id))
		rows.append({"item": str(id), "shown_damage": preview.damage, "landed": landed, "paid": paid, "focus_paid": focus_paid})
		game.combat.clear_boundary_attacks()
		game.combat.special.reset()
		game.combat._attack_cooldown = 0.0
		game.combat.bow_cycle.reset()
		game.player.hp = game.player.max_hp
		target.actor.position = anchor
		target.actor.hp = before
		target.hp = before
	game.progression.state.attributes[&"endurance"] = 4
	check(game.combat.item_attack_preview(&"starter_sword").normal_stamina == 8,
		"endurance offsets the worn armor load for prospective equipment")
	game.hud.notify("استعدت مواردك. سُجلت نقطة الراحة.", true)
	game.hud.set_modal_active(true, true)
	check(game.hud._toast_card.get_rect().end.y <= 18, "toast stays above the bag and camp panels")
	metrics.comparison = rows
	game.free()

func _visual(folder: String) -> void:
	if not check(DisplayServer.get_name() != "headless", "actual renderer required"): return
	DirAccess.make_dir_recursive_absolute(folder)
	var game := _game("f".repeat(32))
	var slime := _find(game, &"slime_spring")
	_load_actor(game, slime)
	await physics_frame
	_kill(game, slime)
	_move(game, slime.actor.ground_loot.global_position + Vector2(-12, 0))
	game._activate_player_camera()
	await _capture(folder, "01-ground-before.png")
	_key_pickup(game)
	await _capture(folder, "02-ground-collected.png")
	game.hero_kit.state.owned[&"iron_coat"] = true
	game.hero_kit.state.slots[&"torso"] = &"iron_coat"
	game.armory.state.owners[&"oak_sword"] = &"player"
	game.hero_kit.state.weapon_ranks[&"starter_sword"] = 1
	game._toggle_equipment()
	game.equipment._selected = &"oak_sword"
	game.equipment.refresh()
	game.hud.notify("استعدت مواردك. سُجلت نقطة الراحة.", true)
	game.hud.set_modal_active(true, true)
	await _capture(folder, "03-inventory.png")
	game.equipment.close()
	_move(game, Journey.POINTS.oak.position)
	game.rest_panel.open()
	game.hud.set_modal_active(true, true)
	await _capture(folder, "04-camp.png")
	game.free()

func _capture(folder: String, name: String) -> void:
	for frame in 6: await process_frame
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(folder.path_join(name)) == OK, "captured " + name)
