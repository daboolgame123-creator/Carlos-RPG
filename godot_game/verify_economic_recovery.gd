extends SceneTree
const CaveMigrationContract = preload("res://test_cave_migration_contract.gd")

const Scene = preload("res://game.tscn")
const Codec = preload("res://save_codec.gd")
const Store = preload("res://save_store.gd")
const E = preload("res://economy.gd")
const Guild = preload("res://guild.gd")
const Recovery = preload("res://economic_recovery.gd")
var checks := 0
var errors: Array[String] = []

func _initialize() -> void: call_deferred("_run")

func expect(value: bool, message: String) -> void:
	checks += 1
	if not value and errors.size() < 30: errors.append(message)

func game(state := {}):
	var node = Scene.instantiate()
	node.boot_mode = &"resume" if not state.is_empty() else &"fresh"
	node.incoming_snapshot = state
	root.add_child(node)
	node.set_process(false)
	node.set_physics_process(false)
	return node

func fixture(day := 5) -> Dictionary:
	var path := "res://../engineering/evidence/godot06fc/baseline-day%d.carlos" % day
	var decoded := Codec.decode(FileAccess.get_file_as_bytes(path))
	expect(decoded.ok,"authentic collapse save failed to decode")
	return decoded.get("state",{})

func roundtrip(world, label: String) -> void:
	var before: Dictionary = world._snapshot.capture(world)
	var checked: Dictionary = world._snapshot.validate(before)
	expect(checked.ok,label+": "+checked.error)
	if not checked.ok: return
	var store := Store.new(world._snapshot.validate,"user://saves/tests/06fc/"+label)
	expect(store.write(before).ok,label+": disk save failed")
	var readback := store.read()
	expect(readback.ok and readback.state == before,label+": disk state changed")
	if not readback.ok: return
	var clone = game(readback.state)
	expect(clone.load_result.ok and clone._snapshot.capture(clone) == before,label+": restored state changed")
	for tick in 120:
		world._world_step(1.0/60.0,1.0/60.0)
		clone._world_step(1.0/60.0,1.0/60.0)
	expect(world._snapshot.capture(world) == clone._snapshot.capture(clone),label+": replay diverged")
	expect(clone.world_audit().valid,label+": restored ownership failed")
	root.remove_child(clone)
	clone.free()

func _run() -> void:
	var legacy := fixture()
	var world = game(legacy)
	expect(world.load_result.ok and world.world_audit().valid,"old collapse not restored intact")
	var current: Dictionary = world._snapshot.capture(world)
	var expected: Dictionary = CaveMigrationContract.expected(legacy,world._snapshot)
	for section in legacy:
		if section != "extensions": expect(current[section] == expected[section],"legacy core reset beyond cave migration: "+section)
	var positions := {}
	for id in Recovery.IDS: positions[id] = world.economy.caravans[id].position
	var tools: int = world.economy.consumed[&"tools"]
	world._world_step(1.0/60.0,1.0/60.0)
	for id in Recovery.IDS:
		var entry: Dictionary = world.economic_recovery.state.caravans[id]
		expect(entry.mode == &"repairing" and entry.failures == 1 and entry.spent_tools == 1,"repair not funded once")
		expect(world.economy.caravans[id].position == positions[id] and world.guild.caravan_condition[id].hp == 0,"repair teleported or instantly healed")
	expect(world.economy.consumed[&"tools"] == tools+2,"real repair tools not consumed")
	roundtrip(world,"repairing")
	var kit: Dictionary = world.economic_recovery.capture_save()
	for i in 10: world.economic_recovery.advance(world.clock.hours)
	expect(world.economic_recovery.capture_save() == kit,"repeated same-time repair changed state")
	var returning := false
	for i in 8000:
		var before: Vector2 = world.economy.caravans[&"basil"].position
		world._world_step(1.0/60.0,1.0/60.0)
		expect(before.distance_to(world.economy.caravans[&"basil"].position) <= 0.751,"caravan teleported")
		if world.economic_recovery.state.caravans[&"basil"].mode == &"returning":
			returning = true
			break
	expect(returning,"repair did not finish at its real due time")
	if returning:
		roundtrip(world,"returning")
		var bad: Dictionary = world._snapshot.capture(world)
		bad.caravans[&"basil"].route[0] += Vector2(50,50)
		expect(not world._snapshot.validate(bad).ok,"forged return route accepted")
	expect(world.world_audit().valid,"repair changed world capital/materials")
	root.remove_child(world); world.free()
	_no_remote_repair()
	_consignment_once()
	await _bidirectional()
	await _player_timeout()
	var late = game(fixture(30))
	expect(late.load_result.ok and late.world_audit().valid,"day30 accepted collapse rejected")
	late._world_step(1.0/60.0,1.0/60.0)
	roundtrip(late,"old-day30")
	root.remove_child(late); late.free()
	if errors.is_empty(): print("CARLOS_ECONOMIC_RECOVERY PASS checks=",checks)
	else:
		for error in errors: printerr(error)
	quit(0 if errors.is_empty() else 1)

func _no_remote_repair() -> void:
	var world = game(fixture())
	for id in Recovery.IDS:
		world.economy.caravans[id].inventory[&"tools"] -= 1
		world.economy.sites[&"smith"].inventory[&"tools"] += 1
		world.economy.caravans[id].costs[&"tools"] = 0
	var tools: int = world.economy.consumed[&"tools"]
	world.economic_recovery.advance(world.clock.hours)
	world.economic_recovery.advance(world.clock.hours+20.0)
	expect(world.economy.consumed[&"tools"] == tools,"stranded caravan remotely consumed a workshop tool")
	for id in Recovery.IDS: expect(world.guild.caravan_condition[id].hp == 0,"unfunded repair granted health")
	expect(world.world_audit().valid,"stranded ownership failed")
	root.remove_child(world); world.free()

func reverse_fixture():
	var world = game(fixture())
	var caravan = world.economy.caravans[&"nadia"]
	caravan.position = E.MARKETS[&"willow"]
	caravan.village = &"willow"; caravan.destination = &"willow"
	caravan.traveling = false; caravan.arrival_pending = false
	caravan.route = PackedVector2Array(); caravan.waypoint = 0
	world.guild.caravan_condition[caravan.id].hp = 6
	world.guild.caravan_condition[caravan.id].paused = false
	world.guild.public_risk = {"hour":world.clock.hours,"alive":true,"seen":world.clock.hours,"position":Vector2(2436,120)}
	caravan.last_plan = {"expected_profit":12}
	return world

func _bidirectional() -> void:
	var world = reverse_fixture()
	var caravan = world.economy.caravans[&"nadia"]
	var copper: int = caravan.copper
	world.economy._depart_caravan(caravan,&"oak")
	var contract: Dictionary = world.guild.contracts[world.guild.next_contract_id-1]
	expect(contract.origin == &"willow" and contract.destination == &"oak" and caravan.copper == copper-contract.reward,"reverse escort not actually funded")
	var old_positions := {}
	for id in Guild.MEMBER_IDS: old_positions[id] = world.guild.members[id].position
	for tick in 8500:
		world._world_step(1.0/60.0,1.0/60.0)
		for id in Guild.MEMBER_IDS:
			var position: Vector2 = world.guild.members[id].position
			expect(position.distance_to(old_positions[id]) <= 1.21,"escort teleported to reverse market")
			old_positions[id] = position
		if contract.status not in [&"offered",&"accepted"]: break
	expect(contract.joined and contract.status == &"active","reverse guard could not physically join before departure")
	roundtrip(world,"reverse-escort")
	var before: Dictionary = world._world_explained()
	world.guild._fail(contract,&"abandoned")
	var refunded: int = caravan.copper
	world.guild._fail(contract,&"abandoned")
	expect(caravan.copper == refunded and contract.escrow == 0 and world._world_explained() == before,"escrow settled more than once")
	root.remove_child(world); world.free()
	await process_frame

func _player_timeout() -> void:
	for rate in [1,2,4]:
		var world = reverse_fixture()
		var caravan = world.economy.caravans[&"nadia"]
		world.economy._depart_caravan(caravan,&"oak")
		var contract: Dictionary = world.guild.contracts[world.guild.next_contract_id-1]
		world.guild.join(Guild.HALL)
		expect(world.guild.accept(contract.id,Guild.HALL),"player reverse offer unavailable")
		world.guild._player_position = caravan.position
		world.guild._player_hp = 8
		world.economy._depart_caravan(caravan,&"oak",true)
		for tick in 299:
			world.guild.tick_travel_and_combat(rate/60.0,world.clock.hours,Guild.HALL,8,1.0/60.0)
		expect(not contract.settled,"player escort timeout accelerated by world rate")
		for tick in 3: world.guild.tick_travel_and_combat(rate/60.0,world.clock.hours,Guild.HALL,8,1.0/60.0)
		expect(contract.settled and contract.result == &"abandoned","player timeout did not resolve after five real seconds")
		root.remove_child(world); world.free()
		await process_frame

func _consignment_once() -> void:
	# Unit setup relocates an existing, fully audited caravan and its real tool.
	# Endurance tests use the untouched accepted collapse file instead.
	var world = game(fixture())
	var caravan = world.economy.caravans[&"basil"]
	caravan.position = E.MARKETS[&"willow"]
	caravan.village = &"willow"; caravan.destination = &"willow"
	caravan.traveling = false; caravan.arrival_pending = false
	caravan.route = PackedVector2Array(); caravan.waypoint = 0
	world.guild.caravan_condition[caravan.id].hp = 6
	world.guild.caravan_condition[caravan.id].paused = false
	world.residents[&"layla"].unbind()
	world.residents[&"layla"].position = E.MARKETS[&"willow"]
	var customer: Dictionary = world.trade.villages[&"willow"]
	caravan.inventory[&"tools"] -= 1
	caravan.costs[&"tools"] = 0
	customer.stock[&"tools"] += 1
	var before: int = customer.merchant_copper
	var stock: Dictionary = customer.stock.duplicate()
	expect(not world.economic_recovery.advance_consignment(caravan) and customer.merchant_copper == before,"obsolete survival commission still created")
	# Generate the authentic legacy contract with the legacy factory, then put
	# the current dispatcher back before testing once-only carried settlement.
	var current_policy = world.economy.village_policy
	world.economy.village_policy = null
	expect(world.economic_recovery.advance_consignment(caravan),"real customer request was not funded")
	world.economy.village_policy = current_policy
	expect(customer.merchant_copper == before-9 and customer.stock[&"grain"] == stock[&"grain"]-2 \
		and customer.stock[&"wood"] == stock[&"wood"]-1 and customer.stock[&"tools"] == stock[&"tools"]-1,"customer input/cash settlement changed")
	var funded: Dictionary = world.economic_recovery.capture_save()
	for i in 5: world.economy._advance_caravan(caravan)
	expect(customer.merchant_copper == before-9 and world.economic_recovery.capture_save() == funded,"same commission funded twice")
	expect(world.world_audit().valid,"customer advance minted cash or cargo")
	roundtrip(world,"customer-funded")
	root.remove_child(world); world.free()
