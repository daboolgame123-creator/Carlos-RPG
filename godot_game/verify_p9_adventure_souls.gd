extends SceneTree

const Slot = preload("res://character_slots.gd")
const Store = preload("res://save_store.gd")
const Codec = preload("res://save_codec.gd")
const Journey = preload("res://journey_state.gd")
const Growth = preload("res://progression.gd")
const Hero = preload("res://hero_kit.gd")
const Combat = preload("res://combat.gd")
const Cave = preload("res://cave_interior.gd")
const ID := "89898989898989898989898989898989"
var _checks := 0
var _errors: Array[String] = []

func _initialize() -> void: call_deferred("_run")

func check(ok: bool, note: String) -> bool:
	_checks += 1
	if not ok: _errors.append(note)
	return ok

func _finish() -> void:
	print("CARLOS_P9_ADVENTURE ", JSON.stringify({"checks": _checks, "errors": _errors}))
	quit(0 if _errors.is_empty() else 1)

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if not check(OS.get_environment("CARLOS_P9_ADVENTURE_TEST") == "1" and args.size() == 1
		and not DirAccess.dir_exists_absolute(ProjectSettings.globalize_path("user://saves")), "isolated empty data root"):
		_finish()
		return
	if args[0].begins_with("--visual="):
		await _visual(args[0].trim_prefix("--visual="))
		_finish()
		return
	if not _migration(args[0], "pending"): _finish(); return
	if not _migration(args[0], "spent"): _finish(); return
	_fresh_route()
	_finish()

func _game(id: String, mode: StringName) -> Node:
	var game = preload("res://game.tscn").instantiate()
	game.boot_mode = mode
	game.test_persistence_override = true
	game.force_boot_menu = true
	game.character_id = id
	game.save_directory = Slot.path_for(id) if not id.is_empty() else "user://saves"
	root.add_child(game)
	current_scene = game
	return game

func _migration(fixtures: String, variant: String) -> bool:
	var id := ID if variant == "pending" else "78".repeat(16)
	var old_bytes := FileAccess.get_file_as_bytes(fixtures.path_join(variant + ".carlos"))
	var decoded := Codec.decode(old_bytes)
	if not check(decoded.ok and decoded.state.rules == Codec.LEGACY_RULES, variant + ": original writer fixture"): return false
	var old: Dictionary = decoded.state
	var hero: Dictionary = old.extensions.hero_kit
	var growth: Dictionary = old.extensions.progression
	var expected := Growth.track(growth.total_xp + Hero.reward_xp(hero))
	var dir := ProjectSettings.globalize_path(Slot.path_for(id))
	DirAccess.make_dir_recursive_absolute(dir)
	var input := dir.path_join(Store.PRIMARY)
	var file := FileAccess.open(input, FileAccess.WRITE)
	if not check(file != null, "fixture copy opened"): return false
	file.store_buffer(old_bytes)
	file.close()
	var menu := _game("", &"menu")
	var expected_state: Dictionary = menu._snapshot._migrate_souls(old)
	check(menu._snapshot._migrate_souls(old) == expected_state and Codec.encode(old).bytes == old_bytes,
		variant + ": pure deterministic migration")
	var writer = Store.new(menu._snapshot.validate, Slot.path_for(id))
	writer.test_fail_at = &"before_publish"
	check(not writer.write(expected_state).ok and FileAccess.get_file_as_bytes(input) == old_bytes,
		variant + ": interrupted publication preserves the primary")
	for index in menu.session_menu._profiles.size():
		if menu.session_menu._profiles[index].id == id:
			menu.session_menu._index = index
			break
	if variant == "pending":
		check(DirAccess.copy_absolute(input, dir.path_join(Store.BACKUP)) == OK, "legacy recovery fixture copied")
		var corrupt := FileAccess.open(input, FileAccess.WRITE)
		if not check(corrupt != null, "corrupt primary fixture opened"): return false
		corrupt.store_8(0)
		corrupt.close()
		menu._session_action(&"continue")
		check(current_scene == menu and FileAccess.get_file_as_bytes(input).size() == 1,
			"older backup requires explicit repeated Continue before publication")
	menu._session_action(&"continue")
	var game = current_scene
	if not check(game != menu and game.character_id == id, variant + ": normal Continue migrates before entering"):
		menu.free()
		return false
	var modern: Dictionary = game._save_store.read()
	if not check(modern.ok and modern.state.rules == Codec.SOUL_RULES, variant + ": new rules published"): return false
	check(FileAccess.get_file_as_bytes(dir.path_join("world.legacy.%s.carlos" % Codec._digest(old_bytes).hex_encode())) == old_bytes,
		variant + ": independent archive matches old bytes")
	var journey: Dictionary = game.journey.state
	check(journey.start_level == expected.level and journey.credit_xp == expected.xp
		and journey.credit_needed == expected.needed and journey.purchases == 0, variant + ": preserve level and partial XP")
	check(game.progression.attribute_points() == (expected.level - 1) * 2 - Growth._sum(growth.attributes) - hero.intellect
		and game.progression.state.attributes == growth.attributes and game.hero_kit.state.intellect == hero.intellect,
		variant + ": preserve five attributes and points")
	check(game.progression.state.masteries == growth.masteries and game.hero_kit.state.weapon_ranks == hero.weapon_ranks
		and game.armory.state == old.extensions.armory and game.trade.player == old.trade.player,
		variant + ": preserve mastery, upgrades, weapons, materials and money")
	check(journey.essence == old.extensions.journey.essence and journey.drop == old.extensions.journey.drop
		and journey.spent == old.extensions.journey.spent and game.discovered == old.world.discovered,
		variant + ": preserve both soul balances, history and discoveries")
	check(not game.hero_kit.state.owned.has(&"ring") and not game.hero_kit.state.owned.has(&"pendant")
		and not game.hero_kit.state.slots.has(&"ring") and not game.hero_kit.state.slots.has(&"neck")
		and not game.adventure_bag.state.favorites.has(&"ring") and not game.adventure_bag.state.favorites.has(&"pendant")
		and game.combat.resources.capacity == Hero.caps(game.hero_kit.state, growth.attributes),
		variant + ": removed equipment, slots, favorites and effective caps")
	check(not game.buy_gear(&"ring") and not game.equip_gear(&"pendant"), "retired equipment rejected")
	var replacement: Node = game._replace_session(&"resume", modern.state, "اختبار", id)
	if not check(replacement != null and replacement.journey.state == journey, variant + ": reload is idempotent"): return false
	game = replacement
	game.player.position = journey.drop.point
	check(game._recover_essence() and not game._recover_essence(), variant + ": reclaim migrated drop once")
	if variant == "pending":
		var guardian := _find(game, Cave.GUARDIAN_ID)
		var before: int = game.journey.state.essence
		guardian.loot = false
		game.trade.player[&"iron_ore"] += 1
		var generation: int = game.lifecycle.state.lives[guardian.id].generation
		game.combat.corpse_looted.emit(guardian.id, guardian.kind, guardian.region, generation)
		game.combat.corpse_looted.emit(guardian.id, guardian.kind, guardian.region, generation)
		check(game.journey.state.essence == before + 6 and game.journey.state.legacy_pending.is_empty(),
			"unclaimed old guardian reward issued once without duplicating kill souls")
	if variant == "spent":
		for threat in game.combat.threats:
			if game.journey.state.essence >= game.journey.level_cost(): break
			_strike(game, threat, 100, &"sword")
		var price := Journey.price(expected.level)
		var credit := mini(price - 1, ceili(float(price) * expected.xp / expected.needed))
		var quoted: int = game.journey.level_cost()
		check(quoted == price - credit and credit > 0, "legacy fraction rounds in the player's favor")
		var wallet: int = game.journey.state.essence
		game.rest_panel.open()
		check(game.buy_soul_level(expected.level, quoted) and not game.buy_soul_level(expected.level, quoted)
			and game.journey.state.essence == wallet - quoted and game.journey.level_cost() == Journey.price(expected.level + 1),
			"legacy credit only applies to the first completed purchase")
		game.rest_panel.close()
	check(game.save_now().ok, variant + ": subsequent save validates")
	var bad: Dictionary = game._snapshot.capture(game)
	bad.extensions.journey.essence += 1
	check(not game._snapshot.validate(bad).ok, variant + ": minted save rejected")
	bad = game._snapshot.capture(game)
	bad.extensions.hero_kit.owned[&"ring"] = true
	check(not game._snapshot.validate(bad).ok, variant + ": modern save cannot restore retired equipment")
	game.free()
	current_scene = null
	return true

func _find(game: Node, id: StringName) -> Dictionary:
	for threat in game.combat.all_threats():
		if threat.id == id: return threat
	return {}

func _strike(game: Node, threat: Dictionary, amount: int, weapon: StringName) -> bool:
	return game.combat.damage_threat(threat, threat.actor, amount, weapon)

func _fresh_route() -> void:
	var game = _game("ef".repeat(16), &"fresh")
	game.lifecycle.advance(game.clock.hours, Vector2(-1000, -1000))
	var slime := _find(game, &"slime_spring")
	var before: int = slime.hp
	check(_strike(game, slime, 1, &"sword"), "shared kill player contributes one damage")
	var player_damage: int = before - slime.hp
	check(game.guild_adapter.claim_threat(slime.id, 1) and game.guild_adapter.apply_road_damage(slime.id, 20, slime.position),
		"shared kill completed by the actual guild adapter")
	game.guild_adapter.release_threat(slime.id)
	var shared := Journey.share(&"slime", player_damage, before)
	check(game.journey.state.essence == shared and game.progression.state.masteries[&"sword"].xp == 10,
		"damage share independent from last hit and mastery")
	check(not _strike(game, slime, 100, &"sword") and game.journey.state.essence == shared,
		"duplicate death through combat rejected")
	check(game.journey.record_damage(slime.id, slime.kind, 0, before, 1, true, true) == 0, "duplicate life settlement rejected")
	var an_enemy := _find(game, &"wolf_road")
	if not an_enemy.is_empty():
		_strike(game, an_enemy, 100, &"")
		check(game.journey.state.essence == shared, "no contribution means no souls")

	var seen := {}
	for enemy in game.combat.all_threats():
		if enemy.hp <= 0 or seen.has(enemy.kind): continue
		var wallet: int = game.journey.state.essence
		if _strike(game, enemy, 100, &"sword"):
			seen[enemy.kind] = true
			check(game.journey.state.essence == wallet + Journey.SOULS[enemy.kind], "payout for " + String(enemy.kind))
	seen[&"slime"] = true
	check(seen.size() == Combat.SPECIES.size(), "all current monster kinds covered")
	check(game.progression.state.total_xp == 0 and game.progression.character_track().level == 1,
		"kills preserve mastery without giving character XP or levels")
	for step in 1614: game._world_step(0.15, 0.0)
	game.lifecycle.advance(game.clock.hours, Vector2(-1000, -1000))
	check(game.lifecycle.state.lives[slime.id].generation == 1 and slime.hp > 0, "legitimate timed respawn")
	var balance: int = game.journey.state.essence
	_strike(game, slime, 100, &"spear")
	check(game.journey.state.essence == balance + Journey.SOULS.slime and game.journey.state.archived_souls >= shared,
		"next generation rewards once while previous reward is archived")
	game.player.position = Journey.POINTS.oak.position
	var level: int = game.journey.level()
	var cost: int = game.journey.level_cost()
	check(not game.buy_soul_level(level, cost), "closed or distant camp cannot buy")
	game.rest_panel.open()
	var wallet: int = game.journey.state.essence
	check(game.buy_soul_level(level, cost) and not game.buy_soul_level(level, cost), "purchase once with quoted level and cost")
	check(game.progression.attribute_points() == 2 and game.journey.state.essence == wallet - cost, "one level, two points, exact spend")
	game.rest_panel.close()
	game.player.position += Vector2(30, 0)
	var drop_amount: int = game.journey.state.essence
	var mastery: Dictionary = game.progression.state.masteries.duplicate(true)
	game.player.hp = 0
	game._return_to_village()
	check(game.journey.state.essence == 0 and game.journey.state.drop.get("amount") == drop_amount
		and game.journey.level() == 2 and game.progression.state.masteries == mastery and game.progression.attribute_points() == 2,
		"death drops exclusively carried souls")
	var after_death: Dictionary = game.save_now()
	check(after_death.ok, "modern world saves after death and purchase: " + after_death.error)
	game.player.position = game.journey.state.drop.get("point", Journey.POINTS.oak.position)
	check(game._recover_essence() and not game._recover_essence(), "new drop recovers once")
	game.player.hp = 0
	game._return_to_village()
	game.player.hp = 0
	game._return_to_village()
	check(game.journey.state.drop.is_empty() and game.journey.state.lost == drop_amount,
		"second death with zero balance discards the old drop")
	var final_save: Dictionary = game.save_now()
	check(final_save.ok, "final realm and soul accounting save: " + final_save.error)
	game.free()
	_periodic()

func _visual(folder: String) -> void:
	if not check(DisplayServer.get_name() != "headless", "real renderer required"): return
	var game := _game("cd".repeat(16), &"fresh")
	game.set_physics_process(false)
	game.set_process(false)
	var slime := _find(game, &"slime_spring")
	game.stream.ensure_region(&"forest")
	game.combat.set_region_active(&"forest", true)
	game.player.position = slime.actor.position + Vector2(-22, 0)
	game._update_environment()
	game._activate_player_camera()
	await process_frame
	_strike(game, slime, 100, &"sword")
	for frame in 10: await process_frame
	await RenderingServer.frame_post_draw
	check(game.journey.state.essence == Journey.SOULS.slime and slime.loot, "rendered kill credits souls and leaves physical loot")
	check(root.get_texture().get_image().save_png(folder.path_join("soul-trail.png")) == OK, "captured in-game soul trail")
	game.free()

func _periodic() -> void:
	var game := _game("ab".repeat(16), &"fresh")
	game.stream.ensure_region(&"forest")
	game.combat.set_region_active(&"forest", true)
	# Exercise the combat status dispatchers on the loaded, respawned surface actors.
	var target: Dictionary = {}
	for enemy in game.combat.all_threats():
		if is_instance_valid(enemy.actor) and enemy.hp >= 3 and enemy.kind in [&"goblin", &"wolf"]:
			target = enemy
			break
	if not check(not target.is_empty(), "loaded target for status effects"):
		game.free()
		return
	game.player.position = target.actor.position + Vector2(-26, 0)
	var sword_xp: int = game.progression.state.masteries[&"sword"].xp
	var spear_xp: int = game.progression.state.masteries[&"spear"].xp
	var before: int = target.hp
	game.combat._apply_burn(target)
	game.combat._advance_burn(target, 1.05)
	check(target.hp < before and game.journey.state.kills[target.id].damage >= 1
		and game.progression.state.masteries[&"sword"].xp == sword_xp, "player burn adds contribution without weapon mastery")
	before = target.hp
	game.combat._apply_spear_bleed(target, target.actor)
	game.combat._advance_spear_bleed(target, 1.0)
	check(target.hp < before and game.progression.state.masteries[&"spear"].xp == spear_xp + (before - target.hp) * 10,
		"bleed retains precisely the original spear mastery")
	game.free()
