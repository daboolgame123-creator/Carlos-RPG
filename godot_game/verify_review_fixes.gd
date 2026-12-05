extends SceneTree
# Bounded component scenarios only; no multi-day simulation or owner save writes.
const Scene = preload("res://game.tscn")
const V = preload("res://village_livelihood.gd")
var checks := 0
var errors := []
var facts := []

func _initialize() -> void: call_deferred("run")

func expect(ok: bool, label: String) -> void:
	checks += 1
	if not ok: errors.append(label)

func game() -> Node:
	var n = Scene.instantiate()
	n.boot_mode = &"fresh"
	root.add_child(n)
	n.set_process(false); n.set_physics_process(false)
	return n

func budget(n: Node, village: StringName, amount: int) -> void:
	# Move existing copper; the synthetic fixture never mints money.
	var local: Dictionary = n.trade.villages[village]
	n.trade.player[&"copper"] += local.merchant_copper - amount
	local.merchant_copper = amount

func stock(n: Node, village: StringName, item: StringName, amount: int) -> void:
	var bag: Dictionary = n.trade.villages[village].stock
	if bag[item] > amount:
		n.trade.player[item] += bag[item] - amount
		bag[item] = amount
	else:
		# Explicit synthetic production, accounted in the normal resource ledger.
		n.economy._transform({}, {item:amount-bag[item]}, bag)

func demand_boundaries() -> void:
	var n = game(); var e = n.economy
	for village in V.VILLAGES:
		var local: Dictionary = n.trade.villages[village]
		var bid: int = local.sell[&"bread"]
		var prices := {"buy":local.buy.duplicate(),"sell":local.sell.duplicate()}
		for loaves in [0,1,2,3]:
			stock(n,village,&"bread",loaves)
			for cash in [0,bid-1,bid,2*bid-1,2*bid]:
				budget(n,village,cash)
				var before: Dictionary = n._snapshot.capture(n)
				var demand: Dictionary = e._local_demand(village)
				var expected := mini(maxi(0,2-loaves),int(cash/bid))
				expect(demand[&"bread"] == expected,"budget/stock demand %s:%d:%d" % [village,loaves,cash])
				expect(n._snapshot.capture(n) == before,"demand observation mutated state")
				expect(local.buy == prices.buy and local.sell == prices.sell,"observation changed prices")
				# Observe at the actual destination; quote retains the budget bound.
				var c = e.caravans[&"basil" if village == &"oak" else &"nadia"]
				c.observe(local,demand,e.now)
				expect(c.quotes[village].demand[&"bread"] == expected,"quote lost funded demand")
		# The bread cap also applies if only the village policy is installed.
		var recovery = e.recovery_policy
		e.recovery_policy = null
		stock(n,village,&"bread",0); budget(n,village,0)
		expect(e._local_demand(village)[&"bread"] == 0,"village-only unfunded bread demand")
		e.recovery_policy = recovery
		expect(n.world_audit().valid,"demand fixture conservation")
	n.free()

func trade_case(cash_loaves: int, exhaust_in_transit := false) -> void:
	var n = game(); var e = n.economy
	var c = e.caravans[&"basil"]
	var target: Dictionary = n.trade.villages[&"willow"]
	# Isolated financed fixture, not a claim of untouched autonomous genesis.
	# Use unchanged native prices and purchase selection with real common surplus.
	for item in n.trade.RESOURCES:
		stock(n,&"willow",item,0 if item == &"bread" else e.MARKET_TARGET[&"willow"][item])
	stock(n,&"oak",&"bread",e.MARKET_TARGET[&"oak"][&"bread"])
	e._refresh_prices()
	var shared: Dictionary = n.village_livelihood.state.villages[&"oak"]
	var produced: Dictionary = V.RESERVE.duplicate()
	produced[&"bread"] += 2
	e._transform({},produced,shared.inventory)
	n.residents[&"salma"].unbind(); n.residents[&"salma"].position = e.MARKETS[&"oak"]
	var bid: int = target.sell[&"bread"]
	budget(n,&"willow",cash_loaves*bid)
	var wallet: int = c.copper
	# Visit the destination using the actual road model, then return to buy.
	expect(c.begin_journey(&"willow",e.caravan_route(&"oak",&"willow")),"quote journey start")
	travel(c)
	c.observe(target,e._local_demand(&"willow"),e.now)
	expect(c.quotes[&"willow"].demand[&"bread"] == cash_loaves,"funded quote quantity")
	expect(c.begin_journey(&"oak",e.caravan_route(&"willow",&"oak")),"return journey start")
	travel(c)
	var events := []
	e.fact.connect(func(entry: Dictionary): events.append(entry.duplicate(true)))
	var ask: int = n.trade.villages[&"oak"].sell[&"bread"]
	e._caravan_buy(c,&"oak",&"willow")
	expect(c.inventory[&"bread"] == cash_loaves,"purchase exceeded/ignored funded quote")
	expect(c.copper == wallet-cash_loaves*ask and shared.copper == cash_loaves*ask,"purchase cash transfer")
	expect(c.costs[&"bread"] == cash_loaves*ask,"owned cargo cost")
	if cash_loaves == 0:
		expect(events.is_empty() and c.last_plan.is_empty(),"unfunded quote caused speculative purchase")
	else:
		expect(c.last_plan.seller == &"commons","common surplus purchase path")
		expect(c.begin_journey(&"willow",e.caravan_route(&"oak",&"willow")),"delivery journey start")
		c.advance(1.0)
		expect(c.traveling and c.position != e.MARKETS[&"oak"],"physical transport did not start")
		if exhaust_in_transit: budget(n,&"willow",0)
		expect(c.quotes[&"willow"].demand[&"bread"] == cash_loaves,"remote budget change rewrote personal quote")
		travel(c)
		e._caravan_sell(c,&"willow")
		var sold := 0 if exhaust_in_transit else cash_loaves
		expect(target.stock[&"bread"] == sold and c.inventory[&"bread"] == cash_loaves-sold,"delivery custody")
		expect(c.costs[&"bread"] == (cash_loaves-sold)*ask,"delivery cost settlement")
		expect(c.copper == wallet-cash_loaves*ask+sold*bid and target.merchant_copper == 0,"delivery actual funding")
		expect(shared.copper == cash_loaves*ask,"destination failure refunded seller")
		var before: Dictionary = n._snapshot.capture(n)
		e._caravan_sell(c,&"willow")
		expect(n._snapshot.capture(n) == before,"repeated settlement changed state")
	expect(n.world_audit().valid and n.world_audit().explained[&"copper"] == 624,"trade conservation")
	facts.append({"budget_loaves":cash_loaves,"exhausted_in_transit":exhaust_in_transit,
		"ask":ask,"bid":bid,"events":events,"audit":n.world_audit()})
	n.free()

func travel(c) -> void:
	for tick in 6000:
		c.advance(1.0/60.0)
		if not c.traveling: break
	expect(not c.traveling and c.position == c.route[-1],"road arrival")

func meals() -> void:
	var n = game(); var e = n.economy
	e._transform({}, {&"bread":10}, n.trade.player)
	for hunger in [0.001,1.0,11.999,12.0,20.0]:
		e.player_hunger = hunger
		var bread: int = n.trade.player[&"bread"]
		var consumed: int = e.consumed[&"bread"]
		var seq: int = e._sequence
		expect(e.bread_reason() == &"" and e.eat_player_bread(),"manual meal at positive hunger %f" % hunger)
		expect(n.trade.player[&"bread"] == bread-1 and e.consumed[&"bread"] == consumed+1,"manual single loaf accounting")
		expect(is_equal_approx(e.player_hunger,maxf(0,hunger-12)) and e._sequence == seq+1,"manual hunger/event")
	e.player_hunger = 0
	var before: Dictionary = n._snapshot.capture(n)
	expect(e.bread_reason() == &"not_hungry" and not e.consume_player_bread(),"zero hunger direct guard")
	expect(not e.eat_player_bread() and e.last_error == &"not_hungry","zero hunger public rejection")
	expect(n._snapshot.capture(n) == before,"zero hunger consumed food")
	# Direct consumer shares the positive-hunger rule.
	e.player_hunger = 0.5
	expect(e.consume_player_bread() and e.player_hunger == 0,"direct positive manual meal")
	n.trade.villages[&"oak"].stock[&"bread"] += n.trade.player[&"bread"]
	n.trade.player[&"bread"] = 0; e.player_hunger = 1
	before = n._snapshot.capture(n)
	expect(e.bread_reason() == &"no_food" and not e.eat_player_bread() and not e.consume_player_bread(),"no bread rejection")
	expect(n._snapshot.capture(n) == before,"no bread mutated state")
	# Autonomous residents and drivers retain their exact 12 threshold.
	var p: Dictionary = e.people[&"adel"]
	e._transform({}, {&"bread":1}, p.inventory)
	p.hunger = 11.999
	var bread: int = p.inventory[&"bread"]
	e._eat(&"adel")
	expect(p.inventory[&"bread"] == bread and p.hunger == 11.999,"resident ate below12")
	p.hunger = 12; e._eat(&"adel")
	expect(p.inventory[&"bread"] == bread-1 and p.hunger == 0,"resident did not eat at12")
	var c = e.caravans[&"basil"]
	c.traveling = true; c.last_need = e.now; c.hunger = 11.999
	bread = c.food
	e._advance_caravan(c)
	expect(c.food == bread and is_equal_approx(c.hunger,11.999),"driver ate below12")
	c.hunger = 12; e._advance_caravan(c)
	expect(c.food == bread-1 and c.hunger == 0,"driver did not eat at12")
	expect(n.world_audit().valid,"meal resource accounting")
	n.free()

func run() -> void:
	demand_boundaries()
	trade_case(0); trade_case(1); trade_case(2); trade_case(2,true)
	meals()
	var result := {"checks":checks,"errors":errors,"trades":facts,"version":Engine.get_version_info().string}
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):
			var file := FileAccess.open(arg.trim_prefix("--output="),FileAccess.WRITE)
			file.store_string(JSON.stringify(result,"\t"))
	print("CARLOS_REVIEW_FIXES ",JSON.stringify(result))
	quit(0 if errors.is_empty() else 1)
