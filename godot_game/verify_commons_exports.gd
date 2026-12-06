extends SceneTree
const CaveMigrationContract = preload("res://test_cave_migration_contract.gd")
# Positive proof uses untouched genesis and native NPC decisions only. Deliberate
# negative/disablement cases are isolated clones of that observed world.
const Scene = preload("res://game.tscn")
const Store = preload("res://save_store.gd")
const Codec = preload("res://save_codec.gd")
const V = preload("res://village_livelihood.gd")
var world
var errors := []
var checks := 0
var facts := []
var purchase := {}
var delivery := {}
var inflight := {}
var seller_cash := 0
var negative_done := false
var checkpoints := []
var days := []
var arrival_cash := {}
var disruption := {}

func _initialize() -> void: call_deferred("run")
func expect(ok: bool, label: String) -> void:
	checks += 1
	if not ok and errors.size() < 30: errors.append(label)

func game(data := {}) -> Node:
	var n = Scene.instantiate()
	n.boot_mode = &"fresh" if data.is_empty() else &"resume"
	n.incoming_snapshot = data
	root.add_child(n); n.set_process(false); n.set_physics_process(false)
	return n

func observe(e: Dictionary) -> void:
	if e.kind == &"caravan_arrival": arrival_cash[e.details.worker] = e.details.copper
	if e.kind in [&"caravan_buy",&"caravan_sale",&"caravan_departure",&"caravan_arrival",&"food_purchase",&"input_purchase"]:
		facts.append(e.duplicate(true))
	if e.kind == &"caravan_buy" and e.details.get("seller") == &"commons" and purchase.is_empty():
		var c = world.economy.caravans[e.details.worker]
		# An unmixed shipment gives an unambiguous purchase/cost/settlement proof.
		if c.load_size() != e.details.quantity: return
		purchase = e.duplicate(true)
		purchase.destination = c.last_plan.to
		purchase.quote = c.quotes[c.last_plan.to].duplicate(true)
		purchase.caravan_cash_after = c.copper
		purchase.source_cash_after = world.village_livelihood.state.villages[e.village].copper
		purchase.source_stock_after = world.village_livelihood.state.villages[e.village].inventory.duplicate()
		purchase.cost_basis = c.costs[e.details.resource]
		seller_cash = purchase.source_cash_after
		print("COMMONS PURCHASE ",purchase)
	if not purchase.is_empty() and delivery.is_empty() and e.kind == &"caravan_sale" \
		and e.details.worker == purchase.details.worker and e.details.resource == purchase.details.resource \
		and e.village == purchase.destination and e.details.quantity == purchase.details.quantity:
		var c = world.economy.caravans[e.details.worker]
		var local: Dictionary = world.trade.villages[e.village]
		delivery = e.duplicate(true)
		delivery.buyer_cash_after = local.merchant_copper
		delivery.buyer_stock_after = local.stock[e.details.resource]
		delivery.caravan_cash_after = c.copper
		delivery.cargo_after = c.inventory[e.details.resource]
		delivery.cost_after = c.costs[e.details.resource]
		print("COMMONS DELIVERY ",delivery)

func roundtrip(state: Dictionary, label: String) -> void:
	var valid: Dictionary = world._snapshot.validate(state)
	expect(valid.ok,label+" snapshot: "+valid.error)
	if not valid.ok: return
	var store = Store.new(world._snapshot.validate,"user://saves/tests/06ff3/"+label)
	expect(store.write(state).ok,label+" disk write")
	var readback: Dictionary = store.read()
	expect(readback.ok and readback.state == state,label+" disk parity")
	if not readback.ok: return
	var a = game(readback.state); var b = game(readback.state)
	expect(a.load_result.ok and b.load_result.ok,label+" restore")
	expect(a._snapshot.capture(a) == state,label+" exact restoration")
	for tick in 240:
		a._world_step(1.0/60.0,1.0/60.0); b._world_step(1.0/60.0,1.0/60.0)
	expect(a._snapshot.capture(a) == b._snapshot.capture(b),label+" deterministic resume")
	expect(a.world_audit().valid and b.world_audit().valid,label+" resumed world ledger")
	checkpoints.append(label)
	a.free(); b.free()

func disabled(state: Dictionary) -> void:
	var n = game(state)
	var id: StringName = purchase.details.worker
	var c = n.economy.caravans[id]
	var stock: Dictionary = c.inventory.duplicate(); var costs: Dictionary = c.costs.duplicate()
	var cash: int = c.copper
	var refund := 0
	for contract in n.guild.contracts.values():
		if contract.caravan == id and not contract.settled: refund += contract.escrow
	var common_cash: int = n.village_livelihood.state.villages[purchase.village].copper
	n.guild.caravan_condition[id].hp = 0
	n.guild.caravan_condition[id].paused = true
	for tick in 240: n._world_step(1.0/60.0,1.0/60.0)
	expect(n.economic_recovery.state.caravans[id].mode == &"stranded","native disablement not observed")
	expect(c.inventory == stock and c.costs == costs and c.copper == cash+refund,"disabled cargo/cost/legitimate escrow refund changed")
	expect(n.village_livelihood.state.villages[purchase.village].copper == common_cash,"disabled export paid seller twice/refunded")
	expect(n.world_audit().valid and n.world_audit().explained[&"copper"] == 624,"disabled ownership ledger")
	disruption = {"cash_before":cash,"cash_after":c.copper,"escrow_refund":refund,"cargo":c.inventory.duplicate(),"costs":c.costs.duplicate(),"common_cash":common_cash,"world":n.world_audit()}
	var once: Dictionary = n._snapshot.capture(n)
	for i in 10: n.economic_recovery.advance(n.clock.hours)
	expect(n._snapshot.capture(n) == once,"disabled escrow/seller settlement repeated")
	var saved: Dictionary = n._snapshot.capture(n)
	roundtrip(saved,"disabled-export")
	var bad: Dictionary = saved.duplicate(true)
	bad.caravans[id].inventory[purchase.details.resource] += 1
	expect(not n._snapshot.validate(bad).ok,"duplicated export cargo accepted")
	bad = saved.duplicate(true)
	bad.extensions.village_livelihood.villages[purchase.village].copper += purchase.details.copper
	expect(not n._snapshot.validate(bad).ok,"duplicated seller payment accepted")
	n.free()

func unfunded_destination(state: Dictionary) -> void:
	# Component-level insolvency counterexample on a copy of real owned cargo.
	# Its road model moves normally; this is not the autonomous positive proof.
	var n = game(state); var c = n.economy.caravans[purchase.details.worker]
	for tick in 6000:
		c.advance(1.0/60.0)
		if not c.traveling: break
	expect(not c.traveling and c.village == purchase.destination,"funding fixture did not follow the real road")
	var local: Dictionary = n.trade.villages[c.village]
	var cash: int = local.merchant_copper
	local.merchant_copper = 0 # Deliberately invalid budget input, no financed trade.
	var cargo: Dictionary = c.inventory.duplicate(); var costs: Dictionary = c.costs.duplicate()
	var wallet: int = c.copper; var stock: Dictionary = local.stock.duplicate()
	n.economy._caravan_sell(c,c.village)
	expect(c.inventory == cargo and c.costs == costs and c.copper == wallet and local.stock == stock \
		and local.merchant_copper == 0,"unfunded destination settled/removed cargo")
	local.merchant_copper = cash
	expect(n.world_audit().valid,"rejected funding case changed resource/cash ownership")
	n.free()

func negatives(state: Dictionary, id: StringName, v: StringName, item: StringName) -> void:
	for mode in ["remote","absent","traveling","funds","capacity","price","quantity","no-demand","stale"]:
		var n = game(state); var c = n.economy.caravans[id]
		var offer: Dictionary = n.village_livelihood.caravan_offer(c,v,item)
		expect(not offer.is_empty(),"negative fixture has no real offer: "+mode)
		if offer.is_empty(): n.free(); continue
		var other: StringName = &"willow" if v == &"oak" else &"oak"
		if mode == "remote": c.position += Vector2(100,0)
		if mode == "absent": n.residents[n.economy.MERCHANTS[v]].unbind(); n.residents[n.economy.MERCHANTS[v]].position += Vector2(100,0)
		if mode == "traveling": c.traveling = true
		# Invalid-input unit counterexamples only, never the positive economy run.
		if mode == "funds": c.copper = 4
		if mode == "capacity": c.inventory[&"iron_ore"] = 8
		if mode == "no-demand" or mode == "stale":
			if not c.quotes.has(other): n.free(); continue
			if mode == "no-demand":
				for good in c.quotes[other].demand: c.quotes[other].demand[good] = 0
			else: c.quotes[other].hour = n.economy.now-49
		var before: Dictionary = n._snapshot.capture(n)
		if mode in ["no-demand","stale"]: n.economy._caravan_buy(c,v,other)
		else: expect(not n.village_livelihood.sell_to_caravan(c,v,item,offer.quantity+1 if mode == "quantity" else 1,offer.price+1 if mode == "price" else offer.price),"invalid export accepted: "+mode)
		expect(n._snapshot.capture(n) == before,"rejected export mutated state: "+mode)
		n.free()
	for good in V.RESERVE:
		var n = game(state); var c = n.economy.caravans[id]
		n.village_livelihood.state.villages[v].inventory[good] = V.RESERVE[good]-1
		expect(n.village_livelihood.caravan_offer(c,v,item).is_empty(),"unprotected reserve: "+str(good))
		n.free()
	negative_done = true

func run() -> void:
	world = game()
	var old := Codec.decode(FileAccess.get_file_as_bytes("res://../engineering/evidence/godot06ff3/legacy-f2-day7.carlos"))
	expect(old.ok,"authentic F2 save decode")
	if old.ok:
		var legacy = game(old.state)
		expect(legacy.load_result.ok and legacy._snapshot.capture(legacy) == CaveMigrationContract.expected(old.state,legacy._snapshot),"F2 save assets/progress/contracts changed beyond cave migration")
		expect(legacy.world_audit().valid,"F2 migration ledger")
		legacy.free()
	var player: Dictionary = world.trade.player.duplicate(true)
	world.economy.fact.connect(observe)
	for day in range(1,31):
		for tick in 28800:
			world._world_step(1.0/60.0,1.0/60.0)
			if tick % 1200 == 0:
				expect(world.world_audit().valid and world.world_audit().explained[&"copper"] == 624,"hourly world ledger")
				expect(world.trade.player == player,"idle player purse/assets changed")
				if not negative_done:
					for c in world.economy.caravans.values():
						if not c.knows(&"willow" if c.village == &"oak" else &"oak",world.economy.now): continue
						for item in [&"bread",&"grain",&"wood"]:
							if not world.village_livelihood.caravan_offer(c,c.village,item).is_empty():
								negatives(world._snapshot.capture(world),c.id,c.village,item); break
						if negative_done: break
			if not purchase.is_empty() and inflight.is_empty():
				var c = world.economy.caravans[purchase.details.worker]
				if c.traveling and c.position.distance_to(world.economy.MARKETS[purchase.village]) > 100:
					inflight = world._snapshot.capture(world)
					roundtrip(inflight,"inflight-export"); disabled(inflight); unfunded_destination(inflight)
			if not delivery.is_empty(): break
			if not errors.is_empty(): break
		days.append({"day":day,"hour":world.clock.hours,"meals":world.economy.meals,"wages":world.economy.paid_wages,"commons":world.village_livelihood.capture_save(),"ledger":world.world_audit()})
		print("EXPORT DAY ",day," purchase=",not purchase.is_empty()," delivery=",not delivery.is_empty()," errors=",errors)
		if not delivery.is_empty() or not errors.is_empty(): break
		await process_frame
	expect(not purchase.is_empty(),"no autonomous common export from untouched genesis within30days")
	expect(not delivery.is_empty(),"no external settlement of common shipment")
	expect(not inflight.is_empty(),"no physical transport checkpoint")
	expect(negative_done,"negative offer cases not reached")
	if not delivery.is_empty():
		expect(purchase.village != delivery.village,"external buyer is not external")
		expect(purchase.details.quoted_demand >= purchase.details.quantity,"purchase exceeded observed demand")
		expect(purchase.quote.hour <= purchase.hour and purchase.hour-purchase.quote.hour <= 48,"remote knowledge was not observed/recent")
		var depletion := facts.any(func(e): return e.village == purchase.destination and e.hour <= purchase.quote.hour \
			and e.details.get("resource") == purchase.details.resource and (e.kind in [&"food_purchase",&"input_purchase"] \
			or e.kind == &"caravan_buy" and e.details.get("purpose") == &"food"))
		expect(depletion,"external restock demand has no prior real consumer/input purchase")
		expect(delivery.details.cost == purchase.cost_basis,"cost basis not settled once")
		expect(delivery.cargo_after == 0 and delivery.cost_after == 0,"delivered cargo/cost remained owned")
		expect(delivery.caravan_cash_after == arrival_cash[purchase.details.worker]+delivery.details.copper,"buyer payment did not reach carrier")
		var before: Dictionary = world._snapshot.capture(world)
		world.economy._caravan_sell(world.economy.caravans[purchase.details.worker],delivery.village)
		expect(before == world._snapshot.capture(world),"repeat settlement paid twice")
		roundtrip(before,"delivered-export")
	var output := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="): output = arg.trim_prefix("--output=")
	if not output.is_empty():
		var f := FileAccess.open(output,FileAccess.WRITE)
		if f: f.store_string(JSON.stringify({"checks":checks,"errors":errors,"purchase":purchase,"delivery":delivery,"checkpoints":checkpoints,"disruption":disruption,"days":days,"facts":facts,"world":world.world_audit()})); f.close()
	print("CARLOS_COMMONS_EXPORTS ","PASS" if errors.is_empty() else "FAIL"," checks=",checks," errors=",errors)
	world.free(); quit(0 if errors.is_empty() else 1)
