extends SceneTree

const Slot = preload("res://character_slots.gd")
const Store = preload("res://save_store.gd")
const Armory = preload("res://armory.gd")
const Wind = preload("res://world/wind_cache.gd")
var count := 0
var errors: Array[String] = []

func _initialize() -> void: call_deferred("_run")

func check(ok: bool, label: String) -> void:
	count += 1
	if not ok: errors.append(label)

func finish() -> void:
	print("CARLOS_P7A_PROFILES ", JSON.stringify({"checks": count, "errors": errors}))
	quit(0 if errors.is_empty() else 1)

func _run() -> void:
	# Refuse to operate unless the harness set a synthetic and initially
	# empty Godot data root (APPDATA on Windows, XDG_DATA_HOME on Linux).
	if OS.get_environment("CARLOS_P7A_TEST") != "1":
		check(false, "isolated harness required")
		finish()
		return
	if DirAccess.dir_exists_absolute(ProjectSettings.globalize_path("user://saves")):
		check(false, "nonempty synthetic save root")
		finish()
		return
	var g = load("res://game.tscn").instantiate()
	g.force_boot_menu = true
	g.test_persistence_override = true
	root.add_child(g)
	current_scene = g
	check(g.session_menu.is_open() and not g.session_started and not g.clock.is_processing(), "clock paused before creating a world")
	check(Slot.path_for("../escape") == "" and Slot.path_for("X".repeat(32)) == "", "unsafe profile ids")
	# The real menu methods emit the same signals as buttons. No two profile
	# files are created by directly fabricating their contents.
	g.session_menu._request_new()
	g.session_menu._name.text = "نور"
	g.session_menu._shift(1)
	g.session_menu._request_new()
	var a = current_scene
	if a == g:
		check(false, "A creation refused: "+g.session_menu._message.text)
		finish()
		return
	var aid: String = a.character_id
	check(Slot.valid_id(aid) and a._save_store.has_primary(), "A persisted before entering")
	check(a.armory.equipped_family() == &"bow" and a.armory.state.owners[&"starter_sword"] == &"player", "ranger gear without loss of native stock identity")
	check(a.world_audit().valid, "A accounting")
	a.clock.hours += 0.01
	a.discovered.append(&"wind")
	a.discovered.append(Wind.ID)
	check(a.armory.claim_wind_spear(), "finite existing chest in A")
	var advanced_hours: float = a.clock.hours
	var creature: Dictionary = a.combat.threats[2]
	check(a.combat.damage_threat(creature, null, 100, &"sword") and creature.hp == 0 and creature.loot, "A killed a creature; corpse holds loot")
	var creature_id: StringName = creature.id
	var old_lives: Dictionary = a.lifecycle.state.lives.duplicate(true)
	check(a.save_now().ok, "A advanced snapshot validates")
	a._open_session_menu()
	check(not a.clock.is_processing(), "menu pauses the active world")
	a.session_menu._request_new()
	a.session_menu._name.text = "نور"
	a.session_menu._shift(-1)
	a.session_menu._request_new()
	var b = current_scene
	if b == a:
		check(false, "B creation refused: "+a.session_menu._message.text)
		finish()
		return
	var bid: String = b.character_id
	check(aid != bid and Slot.entries().size() == 2, "duplicate display names remain separate")
	check(not b.discovered.has(Wind.ID) and not b.armory.wind_cache_opened(), "A cannot publish secrets and rewards to B")
	check(b.armory.state.owners[&"oak_bow"] == &"oak" and b.combat.arcana_enabled, "different genesis kits")
	check(b.combat.threats[2].id == creature_id and b.combat.threats[2].hp > 0, "A creature death did not leak to B")
	check(b.clock.hours < advanced_hours and b.world_audit().valid, "B has an independent clock and ledger")
	b._open_session_menu()
	b.session_menu._shift(1)
	b._session_action(&"continue")
	var again = current_scene
	if again == b:
		check(false, "A restore refused: "+b.session_menu._message.text)
		finish()
		return
	check(again.character_id == aid and again.clock.hours == advanced_hours, "recall A without offline elapsed time")
	check(again.combat.threats[2].hp == 0 and again.combat.threats[2].loot and again.lifecycle.state.lives == old_lives, "creature lifecycle restored as recorded")
	check(again.discovered.has(Wind.ID) and not again.armory.claim_wind_spear(), "A unique chest stays claimed")
	check(again.armory.equipped_family() == &"bow" and again.world_audit().valid, "A equipment and accounting retained")
	var state: Dictionary = again._snapshot.capture(again)
	var store: RefCounted = again._save_store
	store.test_fail_at = &"before_publish"
	check(not store.write(state).ok and store.read().ok, "interruption preserves prior A world")
	store.test_fail_at = &""
	var path := ProjectSettings.globalize_path(Slot.path_for(aid)).path_join(Store.PRIMARY)
	var bad := FileAccess.open(path, FileAccess.WRITE)
	bad.store_string("synthetic corrupted primary")
	bad.close()
	check(store.read().ok and store.read().recovered, "verified A backup fallback")
	check(Store.new(again._snapshot.validate, Slot.path_for(bid)).read().ok, "A corruption does not touch B")
	# Legacy import preserves the original archive and has one reserved ID.
	var legacy := Store.new(again._snapshot.validate)
	check(legacy.write(state).ok, "create synthetic one-slot legacy archive")
	var legacy_path := ProjectSettings.globalize_path("user://saves/world.carlos")
	var legacy_hash := FileAccess.get_sha256(legacy_path)
	again._open_session_menu()
	check(again.session_menu._profiles.size() == 3, "explicit legacy import choice")
	again.session_menu._shift(-1)
	if again.session_menu.selected_profile() != Slot.LEGACY: again.session_menu._shift(-1)
	check(again.session_menu.selected_profile() == Slot.LEGACY, "selected legacy import")
	again._session_action(&"continue")
	var migrated = current_scene
	check(migrated.character_id == Slot.LEGACY and not Slot.legacy_available(), "legacy import is idempotent")
	check(FileAccess.get_sha256(legacy_path) == legacy_hash, "original legacy bytes untouched")
	check(migrated.discovered.has(Wind.ID) and migrated.armory.wind_cache_opened() and migrated.world_audit().valid, "legacy migration did not duplicate rewards")
	migrated.queue_free()
	await process_frame
	finish()
