extends SceneTree
const CaveMigrationContract = preload("res://test_cave_migration_contract.gd")

const Progression = preload("res://progression.gd")
const Codec = preload("res://save_codec.gd")
const Store = preload("res://save_store.gd")
const LEGACY_HASH := "81be0b2dbb74f25633a458cb8fac50fee761e1a9dd0b98fc39190d94a5ee7f81"
var _errors: Array[String] = []
var _checks := 0
var _directory := ""

func _initialize() -> void:
	call_deferred("_run")

func _game():
	var game = load("res://game.tscn").instantiate()
	game.boot_mode = &"fresh"
	game.initial_character_name = "هدى"
	root.add_child(game)
	# The pre-06C combat fixtures explicitly represent a legacy three-weapon world.
	game.armory.attach_legacy(&"sword")
	game.set_process(false)
	game.set_physics_process(false)
	game.clock.set_process(false)
	return game

func _run() -> void:
	_directory = "user://saves/tests/progression-%d" % Time.get_ticks_usec()
	await _contribution_and_roundtrips()
	await _real_attacks()
	await _legacy()
	await _creation_and_panel()
	await _caps()
	if _errors.is_empty():
		print("CARLOS_PROGRESSION PASS checks=%d" % _checks)
	else:
		for error in _errors:
			printerr(error)
	quit(0 if _errors.is_empty() else 1)

func _hit(game, index: int, damage: int, weapon: StringName) -> bool:
	var threat: Dictionary = game.combat.threats[index]
	return game.combat.damage_threat(threat, threat.actor, damage, weapon)

func _contribution_and_roundtrips() -> void:
	var game = _game()
	var growth = game.progression
	_expect(growth.state.name == "هدى" and growth.character_track().level == 1 and growth.attribute_points() == 0, "new human progression/name")
	_expect(not _hit(game, 0, 0, &"sword") and not _hit(game, 0, -2, &"bow") and growth.state.total_xp == 0, "zero/negative damage awarded XP")
	_expect(_hit(game, 0, 2, &"sword") and growth.state.masteries[&"sword"].xp == 20 and growth.state.total_xp == 0, "actual nonlethal damage/mastery")
	await _roundtrip(game, "mid-shared-fight")
	var pending: Dictionary = game._snapshot.capture(game)
	var restored = _game()
	_expect(restored._snapshot.apply_validated(restored, pending).ok, "mid-fight restore")
	for world in [game, restored]:
		var wolf: Dictionary = world.combat.threats[0]
		_expect(world.guild_adapter.claim_threat(wolf.id, 900), "shared encounter claim")
		_expect(world.guild_adapter.apply_road_damage(wolf.id, 32, wolf.position), "NPC final hit")
		_expect(world.progression.state.total_xp == 20 and world.progression.state.masteries[&"sword"].xp == 20, "2/6 contribution lost or NPC XP attributed to player")
		_expect(not world.guild_adapter.apply_road_damage(wolf.id, 2, wolf.position), "dead road target accepted")
		world.guild_adapter.release_threat(wolf.id)
	_expect(restored.progression.state == growth.state, "shared reward diverged after mid-fight save")
	restored.queue_free()
	# Unassisted NPC kill grants the player nothing. Overkill uses lost HP only.
	_hit(game, 1, 32, &"")
	_expect(growth.state.total_xp == 20, "NPC-only kill granted player XP")
	_hit(game, 6, 5, &"sword")
	_hit(game, 6, 32, &"")
	_hit(game, 2, 32, &"bow")
	_expect(growth.state.total_xp == 110 and growth.state.masteries[&"bow"].xp == 40, "strength-scaled kill reward/overkill cap")
	var before: Dictionary = growth.state.duplicate(true)
	_expect(not _hit(game, 2, 32, &"bow") and growth.state == before, "corpse granted XP twice")
	_expect(growth.character_track().level == 2 and growth.attribute_points() == 2, "level threshold/attribute points")
	var health: int = game.player.hp
	_expect(growth.spend_attribute(&"vitality") and game.player.max_hp == 10 and game.player.hp == health, "vitality cap or free healing")
	_expect(growth.spend_attribute(&"strength") and game.combat.weapon_profile(&"sword").damage == 3 and game.combat.weapon_profile(&"bow").damage == 2, "strength actual melee-only effect")
	_expect(not growth.spend_attribute(&"agility") and not growth.spend_attribute(&"race") and growth.attribute_points() == 0, "attribute overspend/unknown key")
	var preview_before: Dictionary=growth.state.duplicate(true)
	var preview_text: String=growth.mastery_preview(&"sword",&"damage")
	_expect(growth.state==preview_before and "2.5" in preview_text and "3.0" in preview_text,"half-point mastery preview did not show the exact rating")
	_expect(growth.spend_mastery(&"sword", &"damage") and game.combat.weapon_profile(&"sword").damage == 3 and game.combat.weapon_profile(&"sword").damage_rating==3.0, "sword upgrade retained fractional growth before final rounding")
	_expect(not growth.spend_mastery(&"axe", &"damage") and growth.mastery_points(&"bow") == 1, "spent another weapon's points")
	var bow_before: Dictionary = game.combat.weapon_profile(&"bow")
	_expect(growth.spend_mastery(&"bow", &"handling") and game.combat.weapon_profile(&"bow").cooldown < bow_before.cooldown \
		and game.combat.weapon_profile(&"bow").windup < bow_before.windup, "bow handling does not affect actual timing")
	_hit(game, 3, 3, &"sword")
	_hit(game, 3, 32, &"axe")
	var axe_before: Dictionary = game.combat.weapon_profile(&"axe")
	_expect(growth.spend_mastery(&"axe", &"handling") and game.combat.weapon_profile(&"axe").windup < axe_before.windup, "axe handling actual effect")
	var retained: Dictionary = growth.state.duplicate(true)
	for id in [&"bow", &"axe", &"sword"]:
		_expect(game.combat.equip(id) and growth.state == retained, "switch discarded or awarded progress")
	await _roundtrip(game, "settled-and-spent")
	var state: Dictionary = game._snapshot.capture(game)
	for mutation in ["xp", "points", "weapon", "settled", "health", "type", "name", "version", "malformed-threat"]:
		var bad := state.duplicate(true)
		var data: Dictionary = bad.extensions[&"progression"]
		match mutation:
			"xp": data.total_xp += 1
			"points": data.attributes[&"strength"] = 5
			"weapon": data.masteries[&"axe"].xp += 10
			"settled": data.encounters[&"wolf_road"].settled = false
			"health": bad.player.max_hp = 8
			"type": data.attributes[&"strength"] = "1"
			"name": data.name = "\n"
			"version": data.version = 99
			"malformed-threat": bad.combat.threats[0].erase("kind")
		var prior: Dictionary = game._snapshot.capture(game)
		_expect(not game._snapshot.apply_validated(game, bad).ok and game._snapshot.capture(game) == prior, "invalid growth mutated world: " + mutation)
	# Earn enough points causally to exercise the remaining attributes/upgrades.
	_hit(game, 4, 32, &"sword")
	_hit(game, 5, 32, &"axe")
	_hit(game, 7, 32, &"bow")
	var speed: float = growth.walk_speed()
	var recovery: float = game.combat.weapon_profile(&"sword").cooldown
	_expect(growth.spend_attribute(&"agility") and growth.walk_speed() == speed + 3 and growth.run_speed() == 184.0, "agility speed effect")
	_expect(growth.spend_attribute(&"endurance") and game.combat.weapon_profile(&"sword").cooldown < recovery, "endurance recovery effect")
	_expect(growth.spend_mastery(&"sword", &"handling"), "sword handling points")
	_expect(growth.spend_mastery(&"bow", &"damage"), "bow damage points")
	_expect(growth.spend_mastery(&"axe", &"damage"), "axe damage points")
	await _roundtrip(game, "all-effects")
	game.queue_free()
	await process_frame

func _roundtrip(game, label: String) -> void:
	var saved: Dictionary = game._snapshot.capture(game)
	var valid: Dictionary = game._snapshot.validate(saved)
	_expect(valid.ok, label + " snapshot: " + valid.error)
	if not valid.ok:
		return
	var store := Store.new(game._snapshot.validate, _directory + "/" + label)
	_expect(store.write(saved).ok, label + " write")
	for attempt in 3:
		var read: Dictionary = store.read()
		_expect(read.ok, label + " read")
		if not read.ok:
			return
		var restored = _game()
		_expect(restored._snapshot.apply_validated(restored, read.state).ok and restored._snapshot.capture(restored) == saved,
			label + " exact restore/repeated load")
		_expect(restored.world_audit().valid, label + " world/guild/economy conservation")
		for index in restored.combat.threats.size():
			if restored.combat.threats[index].hp == 0:
				_hit(restored, index, 32, &"bow")
		_expect(restored.progression.state == saved.extensions[&"progression"], label + " settled reward repeated after load")
		restored.queue_free()
		await process_frame

func _real_attacks() -> void:
	var game = _game()
	game.stream.ensure_region(&"forest")
	await physics_frame
	await physics_frame
	var combat = game.combat
	game.player.position = Vector2(2300, 306)
	# The first ordinary combat tick activates dormant lifecycle encounters.
	# That legitimately changes their HP/generation ledger, without awarding
	# XP. Separate that event from the miss/occluded-hit assertions.
	var before_spawn: Dictionary=game.progression.state.duplicate(true)
	var lives_before: Dictionary=game.lifecycle.state.lives.duplicate(true)
	game.lifecycle.advance(game.clock.hours,game.player.position)
	var original: Dictionary=game.progression.state.duplicate(true)
	var expected: Dictionary=before_spawn.duplicate(true)
	var activated: Array[String]=[]
	for threat in combat.all_threats():
		var id: StringName=threat.id
		if lives_before[id].generation==-1 and game.lifecycle.state.lives[id].generation==0:
			activated.append(str(id))
			var encounter: Dictionary=original.encounters[id]
			_expect(encounter.baseline==threat.hp and encounter.remaining==threat.hp and encounter.cycle==0 and not encounter.settled and encounter.player_damage==0,"initial encounter awarded damage: "+str(id))
			expected.encounters[id]=Progression._encounter(threat.hp,0)
	_expect(not activated.is_empty() and original!=before_spawn,"lifecycle fixture did not reproduce initial ledger change")
	_expect(original==expected,"initial lifecycle activation changed progression beyond new encounter records")
	_expect(game.world_audit().valid,"lifecycle activation broke conservation")
	print("CARLOS_PROGRESSION_INITIAL_ACTIVATION ",JSON.stringify({"activated":activated,"xp_before":before_spawn.total_xp,"xp_after":original.total_xp,"mastery_unchanged":original.masteries==before_spawn.masteries,"only_encounters_changed":original==expected}))
	combat.attack(Vector2.DOWN)
	for frame in 5: combat.tick(1.0/60.0)
	_expect(game.progression.state == original, "swinging into air awarded XP")
	combat._clear_attacks()
	combat._attack_cooldown = 0.0
	var wolf: Dictionary = combat.threats[0]
	game.player.position = wolf.actor.position - Vector2(25, 0)
	var wall := StaticBody2D.new()
	wall.collision_layer = 1
	wall.position = wolf.actor.position - Vector2(12, 0)
	var shape := CollisionShape2D.new()
	var rectangle := RectangleShape2D.new()
	rectangle.size = Vector2(4, 36)
	shape.shape = rectangle
	wall.add_child(shape)
	game.add_child(wall)
	await physics_frame
	await physics_frame
	combat.road_claims[wolf.id]=1
	combat.attack(Vector2.RIGHT)
	for frame in 5: combat.tick(1.0/60.0)
	_expect(wolf.hp == 6 and game.progression.state == original, "blocked/fictitious melee awarded XP")
	wall.queue_free()
	await physics_frame
	await physics_frame
	combat._clear_attacks()
	combat._attack_cooldown = 0.0
	combat.attack(Vector2.RIGHT)
	for frame in 5: combat.tick(1.0/60.0)
	_expect(wolf.hp == 4 and game.progression.state.masteries[&"sword"].xp == 20, "real melee damage failed mastery hookup")
	combat.road_claims.erase(wolf.id)
	combat._clear_attacks()
	combat._attack_cooldown = 0.0
	combat.equip(&"bow")
	game.player.position = wolf.actor.position - Vector2(100, 0)
	combat.attack(Vector2.RIGHT)
	for frame in 12:
		combat.tick(1.0 / 60.0)
	_expect(combat._shots.size() == 1, "arrow never launched")
	var airborne: Dictionary = game._snapshot.capture(game)
	_expect(game._snapshot.validate(airborne).ok, "airborne snapshot invalid")
	# Test worlds run sequentially: two loaded copies in one World2D would
	# collide with each other's actors, rather than their own authoritative model.
	game.combat._effect.advance(1.0, &"bow", Vector2.RIGHT)
	_expect(game.combat.equip(&"axe"), "airborne weapon switch")
	for frame in 40:
		game.combat.tick(1.0 / 60.0)
		await physics_frame
	_expect(game.progression.state.masteries[&"bow"].xp == 20 and game.progression.state.masteries[&"axe"].xp == 0,
		"arrow hit attributed to equipped weapon instead of bow")
	root.remove_child(game)
	var restored = _game()
	_expect(restored._snapshot.apply_validated(restored, airborne).ok, "airborne restore")
	await physics_frame
	await physics_frame
	restored.combat._effect.advance(1.0, &"bow", Vector2.RIGHT)
	_expect(restored.combat.equip(&"axe"), "restored airborne weapon switch")
	for frame in 40:
		restored.combat.tick(1.0 / 60.0)
		await physics_frame
	_expect(restored.progression.state == game.progression.state, "restored airborne shot awarded duplicate/different XP")
	game.queue_free()
	restored.queue_free()
	await process_frame

func _legacy() -> void:
	var path := ProjectSettings.globalize_path("res://../engineering/evidence/godot06/legacy05.carlos")
	_expect(FileAccess.get_sha256(path) == LEGACY_HASH, "legacy fixture regenerated")
	var bytes := FileAccess.get_file_as_bytes(path)
	var decoded := Codec.decode(bytes)
	_expect(decoded.ok, "authentic 05 decode")
	if not decoded.ok:
		return
	var game = _game()
	_expect(not decoded.state.extensions.has(&"progression"), "05 fixture already contains06")
	_expect(game._snapshot.apply_validated(game, decoded.state).ok, "authentic05 restore refused")
	var current: Dictionary = game._snapshot.capture(game)
	var expected: Dictionary = CaveMigrationContract.expected(decoded.state,game._snapshot)
	for section in decoded.state:
		if section != "extensions":
			_expect(current[section] == expected[section], "05 core changed beyond cave migration: " + section)
	_expect(current.extensions[&"guild"] == decoded.state.extensions[&"guild"] and game.guild.player_member, "06 reset guild membership/state")
	_expect(game.progression.state.total_xp == 0 and game.combat.threats[0].hp == 4, "legacy damage earned retroactive XP or healed enemy")
	_hit(game, 0, 32, &"sword")
	_expect(game.progression.state.total_xp == 40 and game.progression.state.masteries[&"sword"].xp == 40, "legacy baseline damage counted twice")
	await _roundtrip(game, "legacy-attached")
	_expect(FileAccess.get_file_as_bytes(path) == bytes, "legacy source rewritten")
	game.queue_free()
	await process_frame

func _creation_and_panel() -> void:
	var game = _game()
	game._open_session_menu()
	game.session_menu._request_new()
	_expect(game.session_menu._name.visible and game.session_menu._confirm_new, "New does not request a name/confirmation")
	game.session_menu._name.text = "نور الطريق"
	_expect(game.session_menu.character_name() == "نور الطريق" and Progression.valid_name("نور الطريق"), "Arabic name input")
	_expect(not Progression.valid_name("") and not Progression.valid_name("أ".repeat(25)) and not Progression.valid_name("أ\nب"), "invalid names accepted")
	game = game._replace_session(&"fresh", {}, game.session_menu.character_name())
	_expect(game.progression.state.name == "نور الطريق" and game.hud._player_name.text.begins_with("نور الطريق"), "chosen name not carried to new world/HUD")
	game.set_process(false)
	game.set_physics_process(false)
	game.clock.set_process(false)
	_hit(game, 1, 32, &"sword")
	game._toggle_progression()
	_expect(game.progression_panel.is_open() and game._modal_open() and not game.equipment.is_open(), "progression modal flow")
	var panel = game.progression_panel
	var before: Dictionary = game.progression.state.duplicate(true)
	panel._selection = &"vitality"
	panel.refresh()
	_expect(game.progression.state == before and not panel._confirm.disabled and "10" in panel._preview.text, "preview spent a point or omitted effect")
	panel._confirm.pressed.emit()
	_expect(game.player.max_hp == 10 and game.progression.attribute_points() == 1, "confirmation did not spend exactly one point")
	game._toggle_equipment()
	_expect(not panel.is_open() and game.equipment.is_open(), "opening equipment left overlapping modal")
	game.queue_free()
	await process_frame

func _caps() -> void:
	_expect(Progression.track(99).level == 1 and Progression.track(100).level == 2 and Progression.track(250).level == 3,
		"character threshold boundaries")
	_expect(Progression.track(29, true).level == 1 and Progression.track(30, true).level == 2 and Progression.track(80, true).level == 3,
		"mastery threshold boundaries")
	var game = _game()
	for index in game.combat.threats.size():
		_hit(game, index, 32, &"sword")
	for rank in Progression.ATTRIBUTE_LIMIT:
		_expect(game.progression.spend_attribute(&"strength"), "legal attribute rank")
	_expect(game.progression.attribute_points() > 0 and not game.progression.spend_attribute(&"strength"), "attribute cap ignored with available points")
	for rank in Progression.UPGRADE_LIMIT:
		_expect(game.progression.spend_mastery(&"sword", &"damage"), "legal mastery rank")
	_expect(game.progression.mastery_points(&"sword") > 0 and not game.progression.spend_mastery(&"sword", &"damage"), "mastery cap ignored with available points")
	_expect(not game.progression.spend_mastery(&"staff", &"damage") and not game.progression.spend_mastery(&"sword", &"magic"), "unimplemented weapon/upgrade accepted")
	await _roundtrip(game, "rank-caps")
	game.queue_free()
	await process_frame

func _expect(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_errors.append(message)
