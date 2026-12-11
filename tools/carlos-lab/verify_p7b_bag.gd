extends SceneTree
const Bag = preload("res://adventure_bag.gd")
const Cave = preload("res://cave_interior.gd")
var checks := 0
var failures: Array[String] = []
func _initialize() -> void: call_deferred("run")
func check(ok: bool, reason: String) -> void:
	checks += 1
	if not ok: failures.append(reason)
func run() -> void:
	var g = load("res://game.tscn").instantiate()
	g.boot_mode = &"fresh"
	g.test_persistence_override = true
	root.add_child(g)
	g.set_process(false)
	g.set_physics_process(false)
	var bag: RefCounted = g.adventure_bag
	var clean: Dictionary = g._snapshot.capture(g)
	check(not clean.extensions.has(&"adventure_bag"), "empty legacy projection has no extension")
	check(Bag.CATEGORIES.size() == 6, "six categories")
	check(g.armory.grant_test_weapons() == 4, "historical stable weapon roster")
	var load_before: int = g.armory.equipped_load()
	check(bag.rows(&"weapons", g.armory, g.trade.player).size() == 5, "individual weapon identities")
	g.armory.context_reason = func(_v): return &""
	check(bag.mark(&"starter_sword") and bag.rows(&"weapons",g.armory,g.trade.player)[0].id == &"starter_sword", "favourite sorting")
	var cash: Dictionary = g.trade.player.duplicate()
	check(not g.armory.sell(&"starter_sword",&"oak") and g.armory.last_error == &"protected_item", "favourite is protected at transaction boundary")
	check(g.trade.player == cash and g.armory.state.owners[&"starter_sword"] == &"player", "rejected sale changed neither money nor ownership")
	bag.mark(&"iron_ore")
	check(not g.trade.list_offer(&"oak",&"iron_ore",g.clock.hours) and g.trade.last_error == &"protected_item", "market path also protects favourite materials")
	check(bag.protected_from_sale(&"traveler_rubbing"), "mandatory quest goods are not salable")
	# Kill and collect the actual existing spring slime using combat's corpse path.
	var slime: Dictionary = g.combat.threats[2]
	g.stream.ensure_region(&"forest")
	g.combat.set_region_active(&"forest",true)
	g.player.position = slime.position
	check(g.combat.damage_threat(slime,slime.actor,99,&"sword"), "native enemy killed")
	check(g.combat.collect_loot(), "real corpse collected")
	check(g.trade.player[&"gel"] == 1 and bag.state.finds.get(&"spring_pearl") == 1, "fixed find and legacy gel both awarded once")
	check(not g.combat.collect_loot(), "corpse cannot be looted twice")
	check(bag.record_corpse(&"slime_spring",&"slime",&"forest",1) == &"", "unique find does not reappear after a new generation")
	check(g.world_audit().valid and g.armory.equipped_load() == load_before, "legacy accounting and equipped weight unchanged")
	var found := 0
	for i in 20:
		var r: StringName = bag.record_corpse(&"wolf_fixture",&"wolf",&"forest",i)
		if r != &"": found += 1
	check(found > 0 and found < 20 and bag.state.finds.get(&"wolf_fang") == found, "deterministic variable drop table and stacking")
	check(bag.record_corpse(&"wolf_fixture",&"wolf",&"oak",1) == &"", "wrong habitat cannot award forest find")
	var recovery: Dictionary = g._snapshot.capture(g)
	check(g._snapshot.validate(recovery).ok, "extended bag save validates")
	var forge: Dictionary = recovery.duplicate(true)
	forge.extensions.adventure_bag.finds[&"spring_pearl"] = 2
	check(not g._snapshot.validate(forge).ok, "invalid duplicate unique count rejected")
	var replay = load("res://game.tscn").instantiate()
	replay.boot_mode = &"resume"
	replay.incoming_snapshot = recovery
	root.add_child(replay)
	replay.set_process(false)
	replay.set_physics_process(false)
	check(replay.load_result.ok and replay.adventure_bag.state == bag.state, "restore bag, distinct pieces and preferences")
	check(not replay.combat.collect_loot() and replay.trade.player[&"gel"] == 1, "reload does not duplicate corpse")
	var valid_copy: Dictionary = replay._snapshot.capture(replay)
	check(replay._snapshot.apply_validated(replay,valid_copy).ok and replay.adventure_bag.state == bag.state,"second load remains stable")
	# Consumable stacking has one projected row, not another resource ledger.
	var display := {&"gel": 500000}
	var rows: Array = bag.rows(&"consumables",g.armory,display)
	check(rows.size() == 1 and rows[0].count == 500000,"large single stack without affecting weapon load")
	g.queue_free()
	replay.queue_free()
	await process_frame
	print("CARLOS_P7B_BAG ",JSON.stringify({"checks":checks,"errors":failures,"forest_fang_sample":found}))
	quit(0 if failures.is_empty() else 1)
