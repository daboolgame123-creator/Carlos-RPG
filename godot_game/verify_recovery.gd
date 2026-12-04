extends SceneTree

const Economy = preload("res://economy.gd")
const Trade = preload("res://market.gd")
const Resident = preload("res://resident.gd")
const IDS := [&"salma", &"adel", &"hazem", &"rashid", &"layla", &"faris", &"suhail", &"maryam"]
var _errors: Array[String] = []
var _checks := 0

func _initialize() -> void:
	call_deferred("_run")

func _fixture(recovery := false) -> Dictionary:
	var models := {}
	for id in IDS:
		var model := Resident.new()
		model.configure(load("res://residents/%s.tres" % id))
		models[id] = model
	var trade := Trade.new()
	var economy := Economy.new()
	if recovery:
		economy.call("configure", trade, models, 7.7, true, true)
	else:
		economy.configure(trade, models, 7.7, true)
	return {"economy": economy, "trade": trade, "models": models, "hour": 7.7}

func _dispose(fixture: Dictionary) -> void:
	for model in fixture.models.values():
		model.free()

func _ticks(fixture: Dictionary, hours: float) -> void:
	var count := roundi(hours / 0.025)
	for index in count:
		fixture.hour += 0.025
		for model in fixture.models.values():
			model.advance(fposmod(fixture.hour, 24.0), 0.5)
		fixture.economy.advance_travel(0.5)
		fixture.economy.advance(fixture.hour)
		if index % 40 == 0:
			_expect(fixture.economy.audit().valid, "cash/material/owner audit diverged at %.3fh" % fixture.hour)

func _run() -> void:
	var baseline := _fixture()
	var checkpoints := []
	for day in 30:
		_ticks(baseline, 24.0)
		if day in [0, 4, 9, 29]:
			checkpoints.append({"day": day + 1, "audit": baseline.economy.audit()})
	print("CARLOS_RECOVERY_BASELINE ", JSON.stringify(checkpoints))
	_expect(checkpoints[1].audit.completed == checkpoints[3].audit.completed
		and checkpoints[3].audit.live[&"bread"] == 0, "04 baseline did not reproduce day5-to30 production stall")
	_dispose(baseline)
	var recovery := _fixture()
	_ticks(recovery, 24.0 * 5.0)
	var before: Dictionary = recovery.economy.audit()
	var recovered_bread := [false]
	var order_facts := [0]
	recovery.economy.fact.connect(func(event: Dictionary) -> void:
		if event.kind == &"order_delivered" and event.details.outputs.get(&"bread", 0) > 0:
			recovered_bread[0] = true
		if event.kind in [&"order_placed", &"order_delivered"]:
			order_facts[0] += 1
			_expect(recovery.models[event.details.worker].position.distance_to(Economy.MARKETS[event.village]) <= Economy.REACH,
				"production order changed material custody before actual market presence"))
	recovery.economy._recovery_enabled = true
	_ticks(recovery, 24.0 * 5.0)
	var after: Dictionary = recovery.economy.audit()
	print("CARLOS_RECOVERY_FROM_ZERO ", JSON.stringify({"before": before, "after": after, "physical_order_facts": order_facts[0]}))
	_expect(recovered_bread[0], "no physically delivered bread after enabling funded orders at zero bread")
	_expect(after.completed[&"bake"] >= before.completed[&"bake"] + 2
		and after.completed[&"smith"] >= before.completed[&"smith"] + 2,
		"bread/tools did not repeat beyond day5")
	_expect(after.valid and after.live[&"copper"] == 624, "recovery invented money or unexplained material")
	_expect(after.maintenance_completed >= 2 and after.orders_completed >= 4,
		"recovery did not repeat funded work, physical delivery and manual maintenance")
	_dispose(recovery)
	var fixed := _fixture(true)
	_ticks(fixed, 24.0 * 5.0)
	var fifth: Dictionary = fixed.economy.audit()
	_ticks(fixed, 24.0 * 5.0)
	var tenth: Dictionary = fixed.economy.audit()
	print("CARLOS_RECOVERY_FROM_GENESIS ", JSON.stringify({"fifth": fifth, "tenth": tenth}))
	_expect(tenth.valid and tenth.completed[&"bake"] > fifth.completed[&"bake"]
		and tenth.completed[&"smith"] > fifth.completed[&"smith"], "fixed genesis lost postday5 production")
	_dispose(fixed)
	_manual_checks()
	_order_checks()
	if _errors.is_empty():
		print("CARLOS_RECOVERY PASS checks=", _checks)
		quit(0)
	else:
		for message in _errors:
			printerr(message)
		print("CARLOS_RECOVERY FAIL checks=", _checks, " errors=", _errors.size())
		quit(1)

func _expect(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_errors.append(message)

func _manual_checks() -> void:
	var fixture := _fixture(true)
	var economy = fixture.economy
	var site: Dictionary = economy.sites[&"smith"]
	var smith = fixture.models[&"rashid"]
	smith.position = economy.player_site(&"smith")
	site.tool_uses = 0
	var before: Dictionary = economy.audit()
	_expect(economy._begin_maintenance(&"rashid"), "manual maintenance requires its own output tool to start")
	_expect(not economy._begin_maintenance(&"rashid"), "duplicate manual maintenance reserved materials twice")
	economy.advance(8.2)
	_expect(site.tool_uses == 0 and economy.maintenance_completed == 0 and economy.audit().valid,
		"manual maintenance finished before actual duration")
	smith.position = smith.definition.route[0]
	economy.advance(8.8)
	_expect(economy.manual_maintenance.is_empty() and economy.people[&"rashid"].job.is_empty()
		and economy.audit().explained == before.explained and economy.paid_wages == 0,
		"abandoned manual maintenance did not refund exact inputs and funded wage")
	smith.position = economy.player_site(&"smith")
	_expect(economy._begin_maintenance(&"rashid"), "genuine second maintenance attempt rejected")
	economy.advance(9.9)
	_expect(site.tool_uses == 4 and economy.maintenance_completed == 1
		and economy.consumed[&"iron_ore"] == 1 and economy.consumed[&"wood"] == 1
		and economy.produced[&"tools"] == 0 and economy.paid_wages == 1 and economy.audit().valid,
		"manual maintenance invented a tool, skipped ingredients or paid an unfunded wage")
	economy.advance(9.9)
	_expect(site.tool_uses == 4 and economy.maintenance_completed == 1, "manual due time repaired twice")
	_dispose(fixture)

func _order_checks() -> void:
	var fixture := _fixture(true)
	var economy = fixture.economy
	var trade = fixture.trade
	var baker = fixture.models[&"adel"]
	var market: Dictionary = trade.villages[&"oak"]
	# An isolated balanced test setup transfers existing goods to a buyer's
	# stall; no creation/top-up is used in the autonomous recovery runs above.
	trade.sources[&"bread"] += market.stock[&"bread"]
	market.stock[&"bread"] = 0
	for item in [&"grain", &"wood"]:
		trade.sources[item] -= 1
		market.stock[item] += 1
	fixture.models[&"salma"].position = Economy.MARKETS[&"oak"]
	baker.position = Economy.MARKETS[&"oak"]
	economy.sites[&"mine"].copper += economy.sites[&"bake"].copper
	economy.sites[&"bake"].copper = 0
	var haul := {"profession": &"bake", "stage": &"back", "inventory": economy._bag(), "copper": 0}
	var before: Dictionary = economy.audit()
	var copper: int = market.merchant_copper
	_expect(economy._place_order(&"adel", haul), "present buyer could not fund one genuine batch")
	var identifier: int = economy.people[&"adel"].order_id
	var order: Dictionary = economy.orders[identifier]
	_expect(order.cash == 3 and market.merchant_copper == copper - 3 and order.inventory == Economy.RECIPES[&"bake"].inputs,
		"order did not reserve exact buyer funds and already-owned physical inputs")
	_expect(economy.sites[&"bake"].copper == 0, "order silently refilled an insolvent producer's wallet")
	_expect(not economy._place_order(&"adel", haul) and economy.audit().valid,
		"buyer reserved duplicate order or escrow was double counted")
	economy.people[&"adel"].haul = haul
	baker.position = economy.player_site(&"bake")
	economy._advance_haul(&"adel")
	economy.now = 9.0
	_expect(economy._start_order_work(&"adel"), "physically delivered buyer inputs could not start funded production")
	_expect(order.cash == 1 and economy.people[&"adel"].job.wage == 2 and economy.audit().valid,
		"commissioned wage was not transferred from escrow to one pending job")
	baker.position = baker.definition.route[0]
	economy.advance(9.5)
	_expect(order.state == &"ready" and order.cash == 3 and order.inventory == Economy.RECIPES[&"bake"].inputs
		and economy.paid_wages == 0 and economy.audit().valid, "abandoned funded job lost buyer cash/material or paid wage")
	baker.position = economy.player_site(&"bake")
	_expect(economy._start_order_work(&"adel"), "cancelled order could not resume with its original resources")
	economy.advance(10.6)
	_expect(order.state == &"delivering" and order.inventory[&"bread"] == 4 and market.stock[&"bread"] == 0
		and order.cash == 1 and economy.people[&"adel"].copper == 8, "output ownership/payout changed before physical delivery")
	var delivery: Dictionary = economy.people[&"adel"].haul
	baker.position = baker.definition.route[0]
	_expect(not economy._deliver_order(&"adel", delivery), "distant order delivery transferred title/goods remotely")
	# A closed evening stall must return its goods to the workshop and retry
	# the same ownership contract, rather than silently losing the delivery.
	fixture.models[&"salma"].position = fixture.models[&"salma"].definition.route[0]
	baker.position = Economy.MARKETS[&"oak"]
	economy.now = 19.0
	economy._advance_haul(&"adel")
	_expect(delivery.stage == &"back" and order.state == &"delivering", "closed market did not send buyer-owned cargo home")
	baker.position = economy.player_site(&"bake")
	economy._advance_haul(&"adel")
	_expect(order.state == &"produced" and order.custody == &"site" and economy.people[&"adel"].haul.is_empty(),
		"night return stranded commissioned goods in a nonretryable delivering state")
	economy.now = 33.0
	fixture.models[&"salma"].position = Economy.MARKETS[&"oak"]
	_expect(economy._start_order_work(&"adel") and order.state == &"delivering" and economy.paid_wages == 2,
		"next-day retry reproduced output or repaid the original work")
	delivery = economy.people[&"adel"].haul
	baker.position = Economy.MARKETS[&"oak"]
	_expect(economy._deliver_order(&"adel", delivery) and order.inventory.is_empty() and order.cash == 0,
		"present buyer did not receive its commissioned output exactly once")
	var once: Dictionary = economy.live_totals()
	_expect(not economy._deliver_order(&"adel", delivery) and economy.orders_completed == 1 and economy.live_totals() == once,
		"duplicate delivery paid processing fee or output twice")
	_expect(economy.audit().valid and economy.audit().explained == before.explained,
		"funded order broke total cash/material explanation")
	_dispose(fixture)
