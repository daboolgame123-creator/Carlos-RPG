extends SceneTree
const CaveMigrationContract = preload("res://test_cave_migration_contract.gd")
const Scene = preload("res://game.tscn")
const Codec = preload("res://save_codec.gd")
const Store = preload("res://save_store.gd")
const V = preload("res://village_livelihood.gd")
var world
var errors := []
var checks := 0
var daily := []
var facts := {}
var peak := {}
var max_movement := 0.0
var outputs := {}
var duty := {}
var food_min := {}

func _initialize() -> void: call_deferred("run")
func expect(ok: bool, message: String) -> void:
	checks += 1
	if not ok and errors.size() < 24: errors.append(message)

func game(data := {}) -> Node:
	var n = Scene.instantiate()
	n.boot_mode = &"fresh" if data.is_empty() else &"resume"
	n.incoming_snapshot = data
	root.add_child(n); n.set_process(false); n.set_physics_process(false)
	return n

func sample(day: int) -> Dictionary:
	var p := {}
	for id in world.economy.people:
		var a: Dictionary = world.economy.people[id]
		p[id] = {"hunger":a.hunger,"copper":a.copper,"inventory":a.inventory.duplicate(),"position":world.residents[id].position,"job":a.job.duplicate(true),"haul":a.haul.duplicate(true)}
	var caravans := {}
	for id in world.economy.caravans:
		var c = world.economy.caravans[id]
		caravans[id] = {"hunger":c.hunger,"food":c.food,"copper":c.copper,"position":c.position,"traveling":c.traveling,"hp":world.guild.caravan_condition[id].hp}
	return {"day":day,"hour":world.clock.hours,"people":p,"caravans":caravans,"duty":duty.duplicate(true),"peak":peak.duplicate(),"food_min_hourly":food_min.duplicate(),"commons":world.village_livelihood.capture_save(),"economy":world.economy.audit(),"world":world.world_audit(),"facts":facts.duplicate()}.duplicate(true)

func directed() -> void:
	var old := Codec.decode(FileAccess.get_file_as_bytes("res://../engineering/evidence/godot06fc/baseline-day5.carlos"))
	expect(old.ok,"authentic old save decode")
	var legacy = game(old.state)
	expect(legacy.load_result.ok,"authentic old save migration")
	var current: Dictionary = legacy._snapshot.capture(legacy)
	var expected: Dictionary = CaveMigrationContract.expected(old.state,legacy._snapshot)
	for section in old.state:
		if section != "extensions": expect(current[section] == expected[section],"legacy core changed beyond cave migration: "+section)
	for key in old.state.extensions:
		expect(current.extensions[key] == expected.extensions[key],"legacy extension changed beyond cave migration: "+str(key))
	var stock: Dictionary = legacy.village_livelihood.live_totals()
	expect(stock.values().all(func(n): return n == 0),"migration invented communal assets")
	expect(legacy.world_audit().valid,"migration ledger")
	legacy.free()
	for v in V.VILLAGES:
		var bag: Dictionary = world.village_livelihood.state.villages[v].inventory
		expect(bag.values().all(func(n): return n == 0),"fresh communal endowment")
	var before: Dictionary = world._snapshot.capture(world)
	for kind in ["negative","source","worker"]:
		var bad: Dictionary = before.duplicate(true)
		if kind == "negative": bad.extensions.village_livelihood.villages.oak.inventory.bread = -1
		if kind == "source": bad.extensions.village_livelihood.villages.oak.wood_harvested = 999999
		if kind == "worker": bad.extensions.village_livelihood.tasks = {&"salma":{}}
		expect(not world._snapshot.validate(bad).ok,"forged module accepted: "+kind)
	# Exact movement/wage unit tests run below with explicit fixtures; no free
	# state is put into the autonomous endurance world.
	var fixture = game()
	var actor = fixture.residents[&"hazem"]
	actor.unbind()
	actor.position = actor.definition.route[-1]; actor._waypoint = actor.definition.route.size()-1
	fixture.economy.now = 8.0
	fixture.village_livelihood.state.now = 8.0
	expect(fixture.village_livelihood.dispatch(&"hazem"),"skill/task admission")
	var bad_task: Dictionary = fixture._snapshot.capture(fixture)
	bad_task.extensions.village_livelihood.tasks[&"hazem"].path[-1] += Vector2(50,0)
	bad_task.residents[&"hazem"].delivery_route = bad_task.extensions.village_livelihood.tasks[&"hazem"].path
	expect(not fixture._snapshot.validate(bad_task).ok,"forged task destination accepted")
	fixture.free()
	fixture = game()
	var a: Dictionary = fixture.village_livelihood.state.villages[&"oak"]
	# Synthetic unit-test stock, recorded in the same produced counters. This
	# fixture is discarded and never enters the autonomous endurance world.
	# Reserve checks and the actual firm purchase are tested without minting cash.
	var endowed := {&"bread":24,&"grain":12,&"wood":8,&"seed":1,&"water":4}
	fixture.economy._transform({},endowed,a.inventory)
	fixture.economy.sites[&"bake"].inventory[&"wood"] -= 3
	fixture.economy.consumed[&"wood"] += 3
	fixture.residents[&"adel"].unbind(); fixture.residents[&"salma"].unbind()
	fixture.residents[&"adel"].position = fixture.economy.MARKETS[&"oak"]
	fixture.residents[&"salma"].position = fixture.economy.MARKETS[&"oak"]
	var budget: int = fixture.trade.villages[&"oak"].sell[&"wood"]
	var haul := {"copper":budget,"inventory":fixture.economy._bag()}
	fixture.economy.sites[&"bake"].copper -= budget
	fixture.village_livelihood.buy_inputs(&"adel",haul)
	expect(haul.inventory[&"wood"] == 1 and a.copper > 0,"real funded surplus purchase")
	expect(a.inventory[&"wood"] >= V.RESERVE[&"wood"],"next cycle sold")
	var paid: int = a.copper
	fixture.village_livelihood.buy_inputs(&"adel",haul)
	expect(a.copper == paid,"duplicate unnecessary purchase")
	var driver = fixture.economy.caravans[&"basil"]
	driver.traveling = true; driver.position = fixture.economy.MARKETS[&"oak"]
	driver.hunger = 12; driver.food = 0
	fixture.village_livelihood.prepare(fixture.economy.now)
	expect(driver.food == 2,"physically present disabled departure denied food")
	driver.food = 0; driver.position += Vector2(100,0)
	fixture.village_livelihood.prepare(fixture.economy.now)
	expect(driver.food == 0,"remote driver received teleported food")
	fixture.free()

func capacity() -> Dictionary:
	var result := {}
	for v in V.VILLAGES:
		var farmer: StringName = &"rashid" if v == &"oak" else &"maryam"
		var baker: StringName = &"adel" if v == &"oak" else &"faris"
		var collector: StringName = &"hazem" if v == &"oak" else &"suhail"
		var budgets := {}
		for pair in [[farmer,[[&"farm",2]]],[baker,[[&"bake",2],[&"bake",1]]],[collector,[[&"wood",4],[&"water",4]]]]:
			var id: StringName = pair[0]
			var d = world.residents[id].definition
			var distance := V.length(d.route)
			var work := 0.0
			for batch in pair[1]:
				var spec: Dictionary = world.village_livelihood._spec(v,batch[0],batch[1])
				var site: Vector2 = V.SITES[spec.site].position
				var first: Vector2 = world.economy.MARKETS[v] if not spec.inputs.is_empty() else site
				distance += V.length(V.route(d.route[-1],first,v))+V.length(V.route(first,site,v))+V.length(V.route(site,world.economy.MARKETS[v],v))+V.length(V.route(world.economy.MARKETS[v],d.route[-1],v))
				work += spec.hours
			var total := work+distance/900.0
			expect(total+0.1 < d.end_hour-d.start_hour,"capacity including walking: "+str(id))
			budgets[id] = {"work":work,"walk":distance/900.0,"total":total,"window":d.end_hour-d.start_hour,"night_rest_lower":24.0-(d.end_hour-d.start_hour)-V.length(d.route)/900.0}
		result[v] = {"daily_bread_required":10,"bread_capacity":12,"grain_produced":8,"grain_used":6,"wood_collected":4,"wood_used":3,"water_collected":4,"water_used":2,"budgets":budgets}
	return result

func roundtrip(day: int) -> void:
	var state: Dictionary = world._snapshot.capture(world)
	var valid: Dictionary = world._snapshot.validate(state)
	expect(valid.ok,"snapshot day%d: %s" % [day,valid.error])
	if not valid.ok: return
	var store = Store.new(world._snapshot.validate,"user://saves/tests/06ff2/"+str(day))
	expect(store.write(state).ok,"disk save")
	var readback: Dictionary = store.read()
	expect(readback.ok and readback.state == state,"disk read parity")
	if not readback.ok: return
	var clone = game(readback.state)
	expect(clone.load_result.ok,"restore day%d: %s" % [day,clone.load_result.error])
	if clone.load_result.ok:
		expect(clone._snapshot.capture(clone) == state,"exact restoration")
		# Compare two independent resumed worlds, avoiding advancement of the run.
		var second = game(readback.state)
		for i in 120:
			clone._world_step(1.0/60.0,1.0/60.0); second._world_step(1.0/60.0,1.0/60.0)
		expect(second._snapshot.capture(second) == clone._snapshot.capture(clone),"resumed determinism")
		second.free()
	clone.free()

func run() -> void:
	var days := 7
	var scenario := "normal"
	var output := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--days="): days = int(arg.trim_prefix("--days="))
		if arg.begins_with("--scenario="): scenario = arg.trim_prefix("--scenario=")
		if arg.begins_with("--output="): output = arg.trim_prefix("--output=")
	world = game()
	var capacity_proof := capacity()
	if scenario == "tool_shortage":
		for site in world.economy.sites.values(): site.tool_uses = 0
	if scenario == "concentrated":
		var cash := 0
		for site in world.economy.sites.values(): cash += site.copper; site.copper = 0
		for market in world.trade.villages.values(): cash += market.merchant_copper; market.merchant_copper = 0
		world.trade.villages[&"willow"].merchant_copper = cash
	if scenario == "normal": directed()
	var player: Dictionary = world.trade.player.duplicate(true)
	var xp: int = world.progression.state.total_xp
	world.economy.fact.connect(func(e): facts[str(e.kind)] = facts.get(str(e.kind),0)+1)
	var start := Time.get_ticks_msec()
	daily.append(sample(0))
	for day in range(1,days+1):
		peak.clear()
		duty.clear()
		food_min.clear()
		for v in V.VILLAGES: food_min[v] = world.village_livelihood.state.villages[v].inventory[&"bread"]
		for id in world.residents: duty[id] = {"work":0.0,"walk":0.0,"home_rest":0.0,"merchant_present":0.0}
		if day == 6 and scenario == "caravan_loss":
			# Lose road access after departure, rather than freezing a driver at
			# the public warehouse and confusing transport with local food access.
			world.economy.travel_gate = func(c): return c.position.distance_to(world.economy.MARKETS[c.village]) < 100.0
		for tick in 28800:
			var positions := {}
			for id in world.residents: positions[id] = world.residents[id].position
			world._world_step(1.0/60.0,1.0/60.0)
			for id in world.economy.people:
				var a: Dictionary = world.economy.people[id]
				var n = world.residents[id]
				peak[id] = maxf(peak.get(id,0.0),a.hunger)
				var moved: float = positions[id].distance_to(n.position)
				max_movement = maxf(max_movement,moved)
				if moved > 0.00001: duty[id].walk += 1.0/1200.0
				if not a.job.is_empty() or world.village_livelihood.state.tasks.get(id,{}).get("phase") == &"work": duty[id].work += 1.0/1200.0
				if n.at_home and not world.economy._working(n): duty[id].home_rest += 1.0/1200.0
				if n.at_work and world.economy._working(n): duty[id].merchant_present += 1.0/1200.0
			if tick % 1200 == 0:
				for v in V.VILLAGES: food_min[v] = mini(food_min[v],world.village_livelihood.state.villages[v].inventory[&"bread"])
				expect(world.world_audit().valid,"hourly world ledger day%d tick%d" % [day,tick])
				expect(world.trade.player == player and world.progression.state.total_xp == xp,"idle player assets/progress")
				for id in world.village_livelihood.state.tasks:
					expect(world.economy.people[id].job.is_empty() and world.economy.people[id].haul.is_empty(),"overlapping job")
			if errors.size() >= 24: break
		daily.append(sample(day))
		if day >= 3:
			for id in duty: expect(duty[id].home_rest >= 8.0,"minimum daily rest: "+str(id))
		if day in [1,7,30,60,90]: print("06FF2 DAY ",day," meals=",world.economy.meals," bread=",[world.village_livelihood.state.villages[&"oak"].inventory[&"bread"],world.village_livelihood.state.villages[&"willow"].inventory[&"bread"]]," errors=",errors.size()," elapsed_ms=",Time.get_ticks_msec()-start)
		if day in [1,7,30,60,90]: roundtrip(day)
		if not errors.is_empty(): break
		await process_frame
	expect(max_movement < 0.76,"resident movement exceeds one step plus collision separation")
	if days >= 7 and daily.size() >= 8:
		for id in world.economy.people: expect(world.economy.people[id].hunger < 24,"seven-day food access: "+str(id))
		for v in V.VILLAGES: expect(world.village_livelihood.state.villages[v].inventory[&"bread"] >= 4,"seven-day common food buffer: "+str(v))
	var result := {"days":days,"scenario":scenario,"capacity":capacity_proof,"daily":daily,"checks":checks,"errors":errors,"max_movement":max_movement,"elapsed_ms":Time.get_ticks_msec()-start}
	if not output.is_empty():
		var file := FileAccess.open(output,FileAccess.WRITE)
		if file: file.store_string(JSON.stringify(result)); file.close()
	print("CARLOS_VILLAGE_LIVELIHOOD ","PASS" if errors.is_empty() else "FAIL"," checks=",checks," errors=",errors)
	world.free()
	quit(0 if errors.is_empty() else 1)
