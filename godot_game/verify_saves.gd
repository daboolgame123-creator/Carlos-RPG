extends SceneTree

const Snapshot = preload("res://snapshot.gd")
const Codec = preload("res://save_codec.gd")
const Store = preload("res://save_store.gd")
const E = preload("res://economy.gd")

var _checks := 0
var _errors: Array[String] = []
var _snapshot: RefCounted
var _directory := ""

func _initialize() -> void:
	call_deferred("_run")

func _paused_game():
	var game = load("res://game.tscn").instantiate()
	game.boot_mode = &"fresh"
	root.add_child(game)
	# These established multi-weapon save fixtures use the explicit legacy genesis.
	game.armory.attach_legacy(&"sword")
	game.set_physics_process(false)
	game.set_process(false)
	game.clock.set_process(false)
	return game

func _run() -> void:
	_snapshot = Snapshot.new()
	_directory = "user://saves/tests/verify-%d" % Time.get_ticks_usec()
	var game = _paused_game()
	_snapshot.configure_modules(game.persistence_modules)
	var state: Dictionary = _snapshot.capture(game)
	var valid: Dictionary = _snapshot.validate(state)
	_expect(valid.ok, "fresh snapshot refused: %s" % valid.error)
	if not valid.ok:
		game.queue_free()
		_finish()
		return
	_codec_checks(state)
	await _roundtrip(game, state)
	await _autonomous_roundtrips(game)
	await _combat_roundtrip()
	_store_checks(state)
	_corrupt_checks(state)
	game.queue_free()
	await process_frame
	_finish()

func _codec_checks(state: Dictionary) -> void:
	var encoded := Codec.encode(state)
	_expect(encoded.ok, "snapshot encode")
	var decoded := Codec.decode(encoded.bytes)
	_expect(decoded.ok and decoded.state == state, "binary codec lost exact Variant types/values")
	_expect(typeof(decoded.state.trade.player.keys()[0]) == TYPE_STRING_NAME
		and decoded.state.player.position is Vector2
		and decoded.state.residents[&"hazem"].delivery_route is PackedVector2Array,
		"StringName keys, Vector2 or packed routes were converted")
	var object := RefCounted.new()
	_expect(not Codec.encode({"object": object}).ok, "object graph accepted for serialization")
	_expect(not Codec.encode({"bad": NAN}).ok, "nonfinite save field accepted")
	var truncated: PackedByteArray = encoded.bytes.slice(0, encoded.bytes.size() - 1)
	_expect(not Codec.decode(truncated).ok, "truncated save accepted")
	var damaged: PackedByteArray = encoded.bytes.duplicate()
	damaged[-1] = damaged[-1] ^ 1
	_expect(not Codec.decode(damaged).ok, "checksum corruption accepted")
	damaged = encoded.bytes.duplicate()
	damaged.encode_u32(8, 999)
	_expect(not Codec.decode(damaged).ok, "unsupported format version accepted")
	damaged = encoded.bytes.duplicate()
	damaged.encode_u32(12, 999)
	_expect(not Codec.decode(damaged).ok, "unsupported rules version accepted")
	damaged = encoded.bytes.duplicate()
	damaged.append(0)
	_expect(not Codec.decode(damaged).ok, "trailing bytes accepted")
	var huge := PackedByteArray()
	huge.resize(Codec.MAX_PAYLOAD + Codec.HEADER_SIZE + 1)
	_expect(not Codec.decode(huge).ok, "oversized save accepted")

func _roundtrip(original, state: Dictionary) -> void:
	var replacement = _paused_game()
	var result: Dictionary = _snapshot.apply_validated(replacement, state)
	_expect(result.ok, "validated snapshot did not apply to candidate")
	_expect(replacement.world_audit().valid and _snapshot.capture(replacement) == state,
		"fresh full-world roundtrip changed state")
	_expect(is_same(replacement.combat.inventory, replacement.trade.player), "restored combat inventory alias detached")
	var bad := state.duplicate(true)
	bad.trade.player[&"copper"] += 1
	var before: Dictionary = _snapshot.capture(replacement)
	_expect(not _snapshot.apply_validated(replacement, bad).ok and _snapshot.capture(replacement) == before,
		"rejected load mutated live candidate")
	# A real player work reservation crosses the disk boundary with exactly
	# one wage/input escrow. Resume both worlds through the same due tick.
	original.player.position = original.economy.player_site(&"mine")
	original.economy.set_player_presence(original.player.position)
	_expect(original.economy.begin_player_work(&"mine", original.clock.hours), "pending player job fixture")
	var pending: Dictionary = _snapshot.capture(original)
	_expect(_snapshot.validate(pending).ok, "pending player job snapshot rejected")
	_expect(_snapshot.apply_validated(replacement, pending).ok, "pending work restore")
	var wage_before: int = replacement.trade.player[&"copper"]
	for game in [original, replacement]:
		game.clock.hours += 1.01
		game.economy.advance(game.clock.hours)
	_expect(replacement.trade.player[&"copper"] == wage_before + 2 and replacement.economy.player_job.is_empty(),
		"pending work was lost or wage duplicated")
	_expect(replacement.trade.player == original.trade.player
		and replacement.economy.audit() == original.economy.audit(), "next-tick resumed economy diverged")
	var once: Dictionary = replacement.economy.audit()
	replacement.economy.advance(replacement.clock.hours)
	_expect(replacement.economy.audit() == once, "repeated due tick duplicated saved work")
	replacement.queue_free()
	await process_frame

func _ticks(game, hours: float) -> void:
	for model in game.residents.values():
		model.unbind()
	for index in roundi(hours / 0.025):
		game.clock.hours += 0.025
		for model in game.residents.values():
			model.advance(fposmod(game.clock.hours, 24.0), 0.5)
		if game.persistence_modules.has(&"guild"):
			game.persistence_modules[&"guild"].tick_travel_and_combat(0.5, game.clock.hours, game.player.position, game.player.hp)
		game.economy.advance_travel(0.5)
		game.economy.advance(game.clock.hours)
		if game.persistence_modules.has(&"guild"):
			game.persistence_modules[&"guild"].advance(game.clock.hours)
		game.economic_recovery.advance(game.clock.hours)
	game._update_context()

func _autonomous_roundtrips(game) -> void:
	# New village rules deliberately stop manufacturing survival commissions.
	# Exercise carried paid obligations from their authentic B-era writer instead
	# of requiring the new economy to recreate an obsolete survival dependency.
	var path := "res://../engineering/evidence/godot05/b_pending_work.carlos"
	_expect(FileAccess.get_sha256(path) == "ef6fbd60a8cf56ce79538bce47403023d4a9c238e375e8afd4a61dd5da52cb9c","authentic pending fixture changed")
	var old: Dictionary = Codec.decode(FileAccess.get_file_as_bytes(path))
	# A derived input-carry fixture reverses only the still-reserved labor
	# escrow of the authentic working contract. No material/copper is added;
	# native walking then revisits input, work and delivery states in order.
	if old.ok:
		for order in old.state.economy.orders.values():
			if order.state != &"working": continue
			var worker: StringName = order.worker
			var person: Dictionary = old.state.economy.people[worker]
			for good in person.job.inputs: order.inventory[good] = order.inventory.get(good,0)+person.job.inputs[good]
			order.cash += person.job.wage
			if person.job.tool_reserved: old.state.economy.sites[order.profession].tool_uses += 1
			person.job = {}
			order.state = &"carrying_inputs"; order.custody = &"worker"
			person.haul = {"profession":order.profession,"stage":&"back","inventory":game.economy._bag(),"copper":0,"order_id":order.id}
			var route: PackedVector2Array = _snapshot._delivery_path(worker,&"back")
			old.state.residents[worker].position = route[0]
			old.state.residents[worker].delivery_route = route
			old.state.residents[worker].delivery_waypoint = 0
	_expect(old.ok and _snapshot.apply_validated(game,old.state).ok,"authentic paid obligations migrate")
	var tested := {"travel": false, "job": false, "order_inputs": false, "order_working": false, "order_delivering": false, "manual": false}
	tested.manual = _manual_roundtrip()
	for index in 19200:
		_ticks(game, 0.025)
		var categories: Array[String] = []
		if not tested.travel:
			for caravan in game.economy.caravans.values():
				if caravan.traveling:
					categories.append("travel")
					break
		if not tested.job:
			for person in game.economy.people.values():
				if not person.job.is_empty():
					categories.append("job")
					break
		for order in game.economy.orders.values():
			var category := {&"carrying_inputs": "order_inputs", &"working": "order_working", &"delivering": "order_delivering"}.get(order.state, "") as String
			if not category.is_empty() and not tested[category] and category not in categories:
				categories.append(category)
		if not tested.manual and not game.economy.manual_maintenance.is_empty():
			categories.append("manual")
		if not categories.is_empty():
			var saved: Dictionary = _snapshot.capture(game)
			var check: Dictionary = _snapshot.validate(saved)
			_expect(check.ok, "active %s snapshot refused: %s" % [categories, check.error])
			if not check.ok:
				break
			var store := Store.new(_snapshot.validate, _directory + "/pending-" + categories[0])
			_expect(store.write(saved).ok, "active %s disk write failed" % [categories])
			var loaded: Dictionary = store.read()
			_expect(loaded.ok and loaded.state == saved, "active %s changed across disk boundary" % [categories])
			if "order_working" in categories and "--emit-b-fixture" in OS.get_cmdline_user_args():
				_emit_fixture(saved)
			var candidate = _paused_game()
			var restored: Dictionary = _snapshot.apply_validated(candidate, loaded.state if loaded.ok else saved)
			_expect(restored.ok and _snapshot.capture(candidate) == saved and candidate.world_audit().valid,
				"active %s state changed on restore" % [categories])
			_ticks(game, 0.05)
			_ticks(candidate, 0.05)
			_expect(candidate.economy.audit() == game.economy.audit()
				and _snapshot.capture(candidate).residents == _snapshot.capture(game).residents
				and _snapshot.capture(candidate).caravans == _snapshot.capture(game).caravans,
				"active %s resumed next-step diverged" % [categories])
			candidate.queue_free()
			await process_frame
			for category in categories:
				tested[category] = true
		if not tested.values().has(false):
			break
	for category in tested:
		_expect(tested[category], "autonomous pending-state fixture missing: %s" % category)
	print("CARLOS_SAVE_PENDING ", JSON.stringify({"categories": tested, "hour": game.clock.hours,
		"orders": game.economy.orders.size(), "maintenance": game.economy.maintenance_completed}))

func _manual_roundtrip() -> bool:
	# Current rules need not exhaust a smith to produce this old save category.
	# Reserve genuine maintenance inputs/wage through the engine's public path.
	var original = _paused_game()
	var smith = original.residents[&"rashid"]
	smith.unbind()
	smith.position = smith.definition.route[-1]
	smith._waypoint = smith.definition.route.size()-1
	original.economy.sites[&"smith"].tool_uses = 0
	var started: bool = original.economy._begin_maintenance(&"rashid")
	_expect(started,"real manual maintenance reservation")
	var state: Dictionary = _snapshot.capture(original)
	var store := Store.new(_snapshot.validate,_directory+"/manual-native")
	var written: Dictionary = store.write(state)
	_expect(written.ok,"manual reservation disk save")
	var loaded: Dictionary = store.read()
	var candidate = _paused_game()
	var applied: Dictionary = _snapshot.apply_validated(candidate,loaded.get("state",{}))
	_expect(loaded.ok and applied.ok and _snapshot.capture(candidate) == state,"manual reservation restore")
	if applied.ok:
		_ticks(original,1.1); _ticks(candidate,1.1)
		_expect(original.economy.audit() == candidate.economy.audit() and original.economy.maintenance_completed == 1,"manual reservation once-only continuation")
	original.free(); candidate.free()
	return started and written.ok and loaded.ok and applied.ok

func _emit_fixture(state: Dictionary) -> void:
	var directory := ProjectSettings.globalize_path("res://").trim_suffix("/").get_base_dir().path_join("engineering/evidence/godot05")
	_expect(DirAccess.make_dir_recursive_absolute(directory) == OK, "B compatibility fixture directory")
	var encoded := Codec.encode(state)
	var file := FileAccess.open(directory.path_join("b_pending_work.carlos"), FileAccess.WRITE)
	_expect(file != null, "B compatibility fixture file")
	if file == null:
		return
	file.store_buffer(encoded.bytes)
	file.flush()
	file.close()
	var summary := {"format": 1, "rules": "CARLOS_GODOT_05", "stage": "B before guild implementation",
		"hour": state.clock.hours, "copper": state.world.genesis[&"copper"], "bytes": encoded.bytes.size(),
		"sha256": FileAccess.get_sha256(directory.path_join("b_pending_work.carlos")), "orders": [], "caravans": {}}
	for order in state.economy.orders.values():
		summary.orders.append({"id": order.id, "state": order.state, "custody": order.custody})
	for id in state.caravans:
		summary.caravans[id] = {"traveling": state.caravans[id].traveling, "position": str(state.caravans[id].position)}
	file = FileAccess.open(directory.path_join("b_pending_work.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify(summary, "\t"))
	file.close()
	print("CARLOS_B_FIXTURE ", JSON.stringify(summary))

func _combat_roundtrip() -> void:
	var game = _paused_game()
	game.stream.ensure_region(&"forest")
	await physics_frame
	await physics_frame
	game.player.position = Vector2(2582, 306)
	game._update_context()
	game.combat.equip(&"bow")
	game.combat.attack(Vector2.RIGHT)
	for frame in 5:
		game.combat.tick(1.0 / 60.0)
	var pending: Dictionary = _snapshot.capture(game)
	_expect(pending.combat.pending_weapon == &"bow" and _snapshot.validate(pending).ok,
		"pending aimed bow shot was not captured")
	var candidate = _paused_game()
	var store := Store.new(_snapshot.validate, _directory + "/combat")
	_expect(store.write(pending).ok and _snapshot.apply_validated(candidate, store.read().state).ok, "pending combat disk load rejected")
	_expect(candidate.combat._pending_weapon == &"bow" and not candidate.combat.equip(&"axe"),
		"load removed combat windup or weapon-switch lock")
	for frame in 8:
		game.combat.tick(1.0 / 60.0)
		candidate.combat.tick(1.0 / 60.0)
	_expect(game.combat._shots.size() == 1 and candidate.combat._shots.size() == 1,
		"resumed bow windup launched zero or duplicate arrows")
	var airborne: Dictionary = _snapshot.capture(game)
	_expect(_snapshot.validate(airborne).ok and airborne.combat.shots.size() == 1,
		"active projectile save rejected")
	_expect(store.write(airborne).ok and _snapshot.apply_validated(candidate, store.read().state).ok
		and candidate.combat._shots.size() == 1 and candidate.combat._shots[0].position == game.combat._shots[0].position,
		"airborne projectile state lost or duplicated")
	# After a real kill and collection the unchanged finite reserve closes the
	# global resource equation even though the economy subsystem alone gained loot.
	game.combat._clear_attacks()
	game.combat._attack_cooldown = 0.0
	game.combat.equip(&"sword")
	var wolf: Dictionary = game.combat.threats[0]
	game.player.position = wolf.actor.position - Vector2(25, 0)
	for frame in 180:
		game.combat.attack((wolf.actor.position - game.player.position).normalized())
		game.combat.tick(1.0 / 60.0)
		if wolf.actor.hp == 0:
			break
		await physics_frame
	_expect(wolf.actor.hp == 0 and game.combat.collect_loot(), "save corpse fixture actual combat failed")
	game._update_context()
	var corpse: Dictionary = _snapshot.capture(game)
	_expect(_snapshot.validate(corpse).ok and store.write(corpse).ok and _snapshot.apply_validated(candidate, store.read().state).ok
		and candidate.combat.threats[0].hp == 0 and not candidate.combat.threats[0].loot
		and not candidate.combat.collect_loot() and candidate.world_audit().valid,
		"dead enemy or collected loot reset after load")
	game.queue_free()
	candidate.queue_free()
	await process_frame

func _store_checks(state: Dictionary) -> void:
	var store := Store.new(_snapshot.validate, _directory)
	_expect(not store.has_save(), "isolated store unexpectedly has player data")
	_expect(store.write(state).ok and store.has_primary(), "first atomic save")
	var first: Dictionary = store.read()
	_expect(first.ok and first.state == state and not first.recovered, "first save did not read back")
	var later := state.duplicate(true)
	later.clock.hours += 0.01
	_expect(store.write(later).ok and store.has_backup(), "save rotation did not retain backup")
	var previous: Dictionary = store.read(true)
	_expect(previous.ok and previous.recovered and previous.state == state, "backup is not the previous verified world")
	for point in [&"after_stage", &"before_publish"]:
		store.test_fail_at = point
		var interrupted := later.duplicate(true)
		interrupted.clock.hours += 0.01
		_expect(not store.write(interrupted).ok, "write interruption hook did not interrupt")
		var retained: Dictionary = store.read()
		_expect(retained.ok and retained.state == later, "interrupted publication destroyed primary")
	store.test_fail_at = &""
	var primary := ProjectSettings.globalize_path(_directory).path_join(Store.PRIMARY)
	var file := FileAccess.open(primary, FileAccess.WRITE)
	file.store_buffer("broken".to_utf8_buffer())
	file.close()
	var bytes_before := FileAccess.get_file_as_bytes(primary)
	var recovered: Dictionary = store.read()
	_expect(recovered.ok and recovered.recovered and recovered.state == later,
		"corrupt primary did not recover the latest verified backup")
	_expect(FileAccess.get_file_as_bytes(primary) == bytes_before, "reading recovery modified corrupt original")
	_expect(store.write(state).ok and store.read(true).state == later,
		"broken primary overwrote a verified recovery backup")
	_expect(not Store.new(_snapshot.validate, "user://saves/../outside").write(state).ok,
		"save directory traversal accepted")
	# The production background path reads no live model/Node. The capture is
	# already independent, and validator context is immutable.
	var thread := Thread.new()
	var started := Time.get_ticks_usec()
	_expect(thread.start(func() -> Dictionary: return store.write(state)) == OK, "background save thread start")
	var threaded: Variant = thread.wait_to_finish()
	_expect(threaded is Dictionary and threaded.ok, "background save failed")
	print("CARLOS_SAVE_IO ", JSON.stringify({"threaded_usec": Time.get_ticks_usec() - started,
		"payload_bytes": Codec.encode(state).bytes.size(), "directory": _directory}))

func _corrupt_checks(state: Dictionary) -> void:
	var bad := state.duplicate(true)
	bad.trade.player[&"copper"] += 1
	_expect(not _snapshot.validate(bad).ok, "unfunded copper accepted")
	bad = state.duplicate(true)
	bad.trade.player[&"copper"] = -1
	bad.trade.villages[&"oak"].merchant_copper += 15
	_expect(not _snapshot.validate(bad).ok, "negative owner hidden by global total accepted")
	bad = state.duplicate(true)
	bad.residents[&"hazem"].waypoint = 999
	_expect(not _snapshot.validate(bad).ok, "bad resident waypoint accepted")
	bad = state.duplicate(true)
	bad.caravans[&"basil"].waypoint = 999
	bad.caravans[&"basil"].route = PackedVector2Array([Vector2(354, 274), Vector2(999, 999)])
	_expect(not _snapshot.validate(bad).ok, "forged caravan route accepted")
	bad = state.duplicate(true)
	bad.extensions[&"unknown"] = {}
	_expect(not _snapshot.validate(bad).ok, "unknown save extension silently ignored")
	bad = state.duplicate(true)
	bad.trade.sources.erase(&"wood")
	_expect(not _snapshot.validate(bad).ok, "missing required source stock accepted")
	bad = state.duplicate(true)
	bad.economy.people[&"rashid"] = {"copper": 0}
	_expect(not _snapshot.validate(bad).ok, "truncated resident ownership shape accepted")
	bad = state.duplicate(true)
	bad.trade.villages[&"oak"].stock = []
	_expect(not _snapshot.validate(bad).ok, "wrong stock container type accepted")
	bad = state.duplicate(true)
	bad.economy.people[&"adel"].order_id = 12345
	_expect(not _snapshot.validate(bad).ok, "dangling funded order id accepted")
	bad = state.duplicate(true)
	bad.economy.manual_maintenance[&"rashid"] = {"worker": &"rashid", "due": 8.0, "order_id": 0}
	_expect(not _snapshot.validate(bad).ok, "manual repair descriptor without reserved work accepted")
	bad = state.duplicate(true)
	bad.combat.threats[0].hp = -1
	_expect(not _snapshot.validate(bad).ok, "negative enemy health accepted")
	bad = state.duplicate(true)
	bad.economy.ledger.append({"sequence": 999, "hour": 7.7, "village": &"oak", "kind": &"forged", "details": {}})
	_expect(not _snapshot.validate(bad).ok, "event sequence exceeding saved counter accepted")
	var store := Store.new(_snapshot.validate, _directory + "/semantic")
	_expect(store.write(state).ok, "semantic refusal protection fixture")
	var primary := ProjectSettings.globalize_path(_directory + "/semantic").path_join(Store.PRIMARY)
	var bytes_before := FileAccess.get_file_as_bytes(primary)
	_expect(not store.write(bad).ok and FileAccess.get_file_as_bytes(primary) == bytes_before,
		"semantic refusal overwrote a usable save")

func _finish() -> void:
	if _errors.is_empty():
		print("CARLOS_SAVES PASS checks=", _checks)
	else:
		for error in _errors:
			printerr(error)
	quit(0 if _errors.is_empty() else 1)

func _expect(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_errors.append(message)
