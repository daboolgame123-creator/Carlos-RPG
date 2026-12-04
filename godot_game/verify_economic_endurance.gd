extends SceneTree
# Adapted from the owner-supplied independent06F-B endurance harness.
# No player actions; immutable accepted-source collapse fixtures.
const E = preload("res://economy.gd")
const Snapshot = preload("res://snapshot.gd")
const Store = preload("res://save_store.gd")
const Scene = preload("res://game.tscn")
const Codec = preload("res://save_codec.gd")
var counters := {}
var events := []
var findings := []
var checkpoints := []
var daily := []
var baseline_player := {}
var violations := {}
var old_contracts := {}
var max_contracts := 0
var last := {}
var world
var cmp_target := {}
var ticks := 0
var world_us := 0
var max_sample_us := 0
var deliveries := {}
var tool_receipts := {}
var eater_meals := {}
var consignments := {}

func _initialize() -> void: call_deferred("_run")

func new_game(state := {}) -> Node:
	var n = Scene.instantiate()
	n.boot_mode = &"fresh" if state.is_empty() else &"resume"
	n.incoming_snapshot = state
	root.add_child(n)
	n.set_physics_process(false)
	n.set_process(false)
	return n

func observe(e: Dictionary) -> void:
	var key := str(e.kind)
	if e.kind == &"order_delivered":
		var identifier: int = e.details.order_id
		if deliveries.has(identifier): fail("duplicate_delivery",identifier)
		deliveries[identifier] = e.hour
	if e.kind == &"consignment_delivered":
		var identifier := "%s:%s" % [e.details.worker,e.details.id]
		if consignments.has(identifier): fail("duplicate_consignment",identifier)
		consignments[identifier] = e.hour
	if e.kind == &"arrival" and e.details.goods.get(&"tools",0) > 0:
		var worker: StringName = e.details.worker
		tool_receipts[worker] = tool_receipts.get(worker,0)+e.details.goods[&"tools"]
	if e.kind in [&"meal",&"caravan_meal"]:
		var worker: StringName = e.details.worker
		eater_meals[worker] = eater_meals.get(worker,0)+1
	counters[key] = counters.get(key, 0) + 1
	last[key] = e.hour
	if e.kind in [&"caravan_sale",&"caravan_buy",&"caravan_arrival"]:
		var caravan = world.economy.caravans[e.details.worker]
		if caravan.traveling or caravan.position.distance_to(E.MARKETS[e.village]) >= 0.1:
			fail("remote_caravan", e)
		if e.kind != &"caravan_arrival" and not world.residents[E.MERCHANTS[e.village]].at_work:
			fail("unstaffed_caravan", e)
	if e.kind in [&"local_delivery",&"input_purchase",&"food_purchase",&"producer_purchase"]:
		if world.residents[e.details.worker].position.distance_to(E.MARKETS[e.village]) > E.REACH:
			fail("remote_local", e)
	if e.kind not in [&"departure",&"arrival"]: events.append(e.duplicate(true))

func fail(key: String, detail: Variant) -> void:
	violations[key] = violations.get(key, 0) + 1
	if findings.size() < 30:
		findings.append([key, world.clock.hours, detail])

func tick(delta: float, combat_delta: float) -> void:
	world._world_step(delta, combat_delta)
	ticks += 1

func capture(day: int) -> Dictionary:
	var e = world.economy
	var p := {}
	var c := {}
	var members := {}
	for id in e.people:
		var a = e.people[id]
		p[id] = {"hunger":a.hunger,"copper":a.copper,"inventory":a.inventory,"position":world.residents[id].position,"job":a.job,"haul":a.haul}
	for id in e.caravans:
		var a = e.caravans[id]
		c[id] = {"copper":a.copper,"food":a.food,"hunger":a.hunger,"inventory":a.inventory,"journeys":a.journeys,"sales":a.sales,"purchases":a.purchases,"traveling":a.traveling,"position":a.position,"last_plan":a.last_plan,"condition":world.guild.caravan_condition[id]}
	for id in world.guild.members:
		var a = world.guild.members[id]
		members[id] = {"copper":a.copper,"hp":a.hp,"trust":a.trust,"status":a.status,"completions":a.completions}
	for id in world.guild.contracts:
		var a = world.guild.contracts[id]
		old_contracts[id] = a.duplicate(true)
	max_contracts = maxi(max_contracts,world.guild.contracts.size())
	var a: Dictionary = world.world_audit()
	if not a.valid: fail("world_audit",a)
	var ss: Dictionary = world._snapshot.capture(world)
	var valid: Dictionary = world._snapshot.validate(ss)

	if not valid.ok: fail("daily_snapshot",valid.error)
	return {"day":day,"hour":world.clock.hours,"economy":e.audit(),"explanation":a,"site":e.sites,"market":e.trade.villages,"sources":e.trade.sources,"people":p,"caravans":c,"members":members,"guild_next":world.guild.next_contract_id,"guild_escrow_and_purses":world.guild.wallet_escrow_totals(),"economic_recovery":world.economic_recovery.capture_save(),"orders":e.orders,"orders_completed":e.orders_completed,"maintenance":e.maintenance_completed,"counters":counters,"player":e.trade.player,"snapshot_ok":valid.ok,"snapshot_error":valid.error}.duplicate(true)

func disk_roundtrip(day: int) -> void:
	var store = Store.new(world._snapshot.validate,"user://saves/tests/audit-long")
	var initial: Dictionary = world._snapshot.capture(world)
	var saved: Dictionary = store.write(initial)
	var readback: Dictionary = store.read() if saved.ok else {}
	var result := {"day":day,"saved":saved.ok,"error":saved.error,"bytes":saved.get("bytes",0),"read":readback.get("ok",false),"on_disk_equal":readback.get("state",{}) == initial}
	if result.on_disk_equal:
		var clone = new_game(readback.state)
		result.applied = clone.load_result.ok
		result.restore_error = clone.load_result.error
		if result.applied:
			var re: Dictionary = clone._snapshot.capture(clone)
			result.different = initial.keys().filter(func(k): return initial[k] != re.get(k))
			result.audit = clone.world_audit().valid
		root.remove_child(clone)
		clone.free()
	checkpoints.append(result)

func _run() -> void:
	var state := {}
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--from-day="):
			var path := "res://../engineering/evidence/godot06fc/baseline-day%s.carlos" % arg.trim_prefix("--from-day=")
			var decoded := Codec.decode(FileAccess.get_file_as_bytes(path))
			if not decoded.ok: printerr(decoded.error); quit(1); return
			state = decoded.state
	world = new_game(state)
	if not world.load_result.ok: printerr(world.load_result); quit(1); return
	for i in 18: await process_frame
	world.economy.fact.connect(observe)
	baseline_player = world.trade.player.duplicate(true)
	daily.append(capture(0))
	var args := OS.get_cmdline_user_args()
	var fine := true
	var delta := 1.0/60.0 if fine else 0.1
	var per_day := roundi(480.0/delta)
	var n := 90
	if "--30" in args: n = 30
	if "--10" in args: n = 10
	var start := Time.get_ticks_usec()
	for day in range(1,n+1):
		var daystart := Time.get_ticks_usec()
		for j in per_day:
			tick(delta, delta)
			if j % roundi(20.0/delta) == 0:
				if not world.economy._owners_nonnegative() or world._world_explained() != world._world_genesis:
					fail("hourly_ledger", world._world_explained())
				if world.trade.player != baseline_player: fail("player_asset_change",world.trade.player)
			if j % 2048 == 0:
				for id in world.guild.contracts:
					old_contracts[id] = world.guild.contracts[id].duplicate(true)
		world_us += Time.get_ticks_usec() - daystart
		daily.append(capture(day))
		if day in [1,5,30,60,90]:
			print("DAY ",day," ",Time.get_ticks_msec()," bread=",daily[-1].economy.live.bread," guild=",daily[-1].guild_next-1," snapshot=",daily[-1].snapshot_error)
			disk_roundtrip(day)
		await process_frame
	for checkpoint in checkpoints:
		if not checkpoint.get("saved",false) or not checkpoint.get("on_disk_equal",false) or not checkpoint.get("applied",false) \
			or not checkpoint.get("audit",false) or not checkpoint.get("different",["missing"]).is_empty(): fail("roundtrip",checkpoint)
	var result := {"daily":daily,"events":events,"last":last,"violations":violations,"findings":findings,"checkpoints":checkpoints,"contracts":old_contracts,"max_daily_contracts":max_contracts,"ticks":ticks,"delta":delta,"loop_usec":world_us,"elapsed_usec":Time.get_ticks_usec()-start,"loaded_regions":world.stream.loaded.keys(),"player_assets_unchanged":world.trade.player==baseline_player,"tool_receipts":tool_receipts,"eater_meals":eater_meals}
	var output := "user://saves/tests/06fc-endurance.json"
	for arg in args:
		if arg.begins_with("--output="): output = arg.trim_prefix("--output=")
	DirAccess.make_dir_recursive_absolute(output.get_base_dir())
	var file := FileAccess.open(output,FileAccess.WRITE)
	if file == null: printerr("evidence write failed"); quit(1); return
	file.store_string(JSON.stringify(result))
	file.close()
	print("CARLOS_ECONOMIC_ENDURANCE ","PASS" if violations.is_empty() else "FAIL"," days=",n," ticks=",ticks," completed=",world.economy.completed," wages=",world.economy.paid_wages," meals=",world.economy.meals," violations=",violations," output=",output)

	root.remove_child(world)
	world.free()
	quit(0 if violations.is_empty() else 1)
