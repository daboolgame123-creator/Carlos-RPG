extends SceneTree

# Run against the immutable 01A project, which still writes CARLOS05.
const Slot = preload("res://character_slots.gd")
const Cave = preload("res://cave_interior.gd")
const Journey = preload("res://journey_state.gd")
const Combat = preload("res://combat.gd")
const ID := "89898989898989898989898989898989"

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if OS.get_environment("CARLOS_P9_ADVENTURE_TEST") != "1" or args.size() != 1 \
		or DirAccess.dir_exists_absolute(ProjectSettings.globalize_path("user://saves")):
		quit(1)
		return
	var output := args[0]
	var game = preload("res://game.tscn").instantiate()
	game.boot_mode = &"fresh"
	game.character_id = ID
	game.save_directory = Slot.path_for(ID)
	game.test_persistence_override = true
	root.add_child(game)
	game.lifecycle.advance(game.clock.hours, game.player.position)
	var guardian: Dictionary = {}
	var slime: Dictionary = {}
	for threat in game.combat.all_threats():
		if threat.id == Cave.GUARDIAN_ID: guardian = threat
		if threat.id == &"slime_spring": slime = threat
	if guardian.is_empty() or slime.is_empty() or guardian.hp <= 0 or slime.hp <= 0:
		push_error("Legacy fixture roster")
		quit(1)
		return
	game.combat.damage_threat(slime, slime.actor, 100, &"sword")
	game.combat.damage_threat(guardian, guardian.actor, 100, &"sword")
	_collect(game, slime)
	game.discovered.append(Cave.INSCRIPTION_ID)
	game.hero_kit.claim(&"inscription")
	game.progression.spend_attribute(&"vitality")
	game.progression.spend_attribute(&"intellect")
	game.progression.spend_mastery(&"sword", &"handling")
	game.hero_kit.state.owned[&"ring"] = true
	game.hero_kit.state.slots[&"ring"] = &"ring"
	game.hero_kit.state.weapon_ranks[&"starter_sword"] = 1
	game.adventure_bag.mark(&"ring")
	game._sync_hero_caps()
	game.combat.resources.reset()
	game.combat.resources.state.stamina -= 2.0
	game.journey.drop_at(Journey.POINTS.oak.position)
	if not _export(game, output.path_join("pending.carlos")): return
	game.journey.take()
	if not game._buy_essence_pendant():
		push_error("Legacy pendant purchase did not succeed")
		quit(1)
		return
	_collect(game, guardian)
	game.hero_kit.state.slots[&"neck"] = &"pendant"
	game.adventure_bag.mark(&"pendant")
	game._sync_hero_caps()
	game.combat.resources.reset()
	game.combat.resources.state.mana -= 2.0
	game.journey.drop_at(Journey.POINTS.oak.position)
	if not _export(game, output.path_join("spent.carlos")): return
	print("CARLOS_P9_LEGACY_FIXTURES PASS 2")
	game.free()
	quit()

func _collect(game: Node, threat: Dictionary) -> void:
	threat.loot = false
	var item: StringName = Combat.SPECIES[threat.kind].loot
	game.trade.player[item] += 1
	game.combat.corpse_looted.emit(threat.id, threat.kind, threat.region, game.lifecycle.state.lives[threat.id].generation)

func _export(game: Node, destination: String) -> bool:
	var saved: Dictionary = game.save_now()
	if not saved.ok:
		push_error("Legacy fixture: " + saved.error)
		quit(1)
		return false
	if DirAccess.copy_absolute(saved.path, destination) != OK:
		push_error("Could not copy legacy fixture to the isolated output")
		quit(1)
		return false
	return true
