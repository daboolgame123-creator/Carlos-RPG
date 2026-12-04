extends SceneTree

const Economy = preload("res://economy.gd")
const Trade = preload("res://market.gd")
const Resident = preload("res://resident.gd")
const PEOPLE := [&"salma", &"adel", &"hazem", &"rashid", &"layla", &"faris", &"suhail", &"maryam"]
var _errors: Array[String] = []
var _checks := 0
var _events: Array[Dictionary] = []

func _initialize() -> void:
	call_deferred("_run")

func _fixture() -> Dictionary:
	var models := {}
	for id in PEOPLE:
		var model := Resident.new()
		model.configure(load("res://residents/%s.tres" % id))
		models[id] = model
	var trade := Trade.new()
	var economy := Economy.new()
	economy.configure(trade, models, 7.7, true)
	return {"models": models, "trade": trade, "economy": economy}

func _dispose(fixture: Dictionary) -> void:
	for model in fixture.models.values():
		model.free()

func _run() -> void:
	var fixture := _fixture()
	var economy = fixture.economy
	var hour := 7.7
	var longest_tick := 0
	var began := Time.get_ticks_usec()
	economy.fact.connect(func(entry: Dictionary) -> void:
		_events.append(entry)
		if entry.kind in [&"caravan_buy", &"caravan_sale", &"caravan_arrival"]:
			var caravan = economy.caravans[entry.details.worker]
			_expect(not caravan.traveling and caravan.position.distance_to(Economy.MARKETS[entry.village]) < 0.1,
				"inter-village transaction before actual market arrival")
		if entry.kind in [&"caravan_buy", &"caravan_sale"]:
			_expect(fixture.models[Economy.MERCHANTS[entry.village]].at_work, "unstaffed remote trading")
		if entry.kind == &"caravan_buy" and entry.details.has("expected_profit"):
			_expect(entry.details.expected_profit > 2 and entry.hour - entry.details.quote_hour <= 48.0,
				"purchase not backed by profitable recent personal quote"))
	for iteration in range(5760):
		hour += 0.025
		for model in fixture.models.values():
			model.advance(fposmod(hour, 24.0), 0.5)
		economy.advance_travel(0.5)
		var before := Time.get_ticks_usec()
		economy.advance(hour)
		longest_tick = maxi(longest_tick, Time.get_ticks_usec() - before)
		for caravan in economy.caravans.values():
			_expect(caravan.copper >= 0 and caravan.load_size() <= 8, "negative money or unlimited cargo")
		if iteration % 40 == 0:
			_expect(economy.audit().valid, "six-day global cash/material divergence at %.3fh" % hour)
			for village in fixture.trade.villages:
				var local: Dictionary = fixture.trade.villages[village]
				for item in Trade.RESOURCES:
					_expect(abs(local.buy[item] - Economy.PRICE_BASE[village][item]) <= 2
						and local.sell[item] >= 1 and local.sell[item] < local.buy[item], "unbounded price or inverted spread")
	var result: Dictionary = economy.audit()
	var imported := {}
	var snapshots := {}
	for event in _events:
		if event.kind == &"caravan_sale":
			var key: String = "%s:%s" % [event.village, event.details.resource]
			imported[key] = imported.get(key, 0) + event.details.quantity
	for id in economy.caravans:
		var caravan = economy.caravans[id]
		snapshots[id] = {"copper": caravan.copper, "goods": caravan.inventory, "journeys": caravan.journeys,
			"sales": caravan.sales, "purchases": caravan.purchases, "profit": caravan.profit,
			"distance": caravan.distance_traveled, "hunger": caravan.hunger}
		_expect(caravan.journeys >= 2 and caravan.sales > 0 and caravan.purchases > 0,
			"independent trader did not buy, physically travel and sell")
	_expect(result.valid and result.live[&"copper"] == 624, "opening trader capital or final copper audit")
	_expect(imported.get("oak:grain", 0) > 0 and imported.get("oak:wood", 0) > 0,
		"processing inputs did not physically cross between villages")
	_expect(result.produced[&"bread"] > 12 and result.consumed[&"tools"] > 0,
		"imports did not support actual production and tool demand")
	print("CARLOS_CARAVAN_MULTIDAY ", JSON.stringify({"days": 6, "audit": result,
		"traders": snapshots, "imports": imported, "cpu_ms": (Time.get_ticks_usec() - began) / 1000.0,
		"longest_decision_tick_ms": longest_tick / 1000.0}))
	_dispose(fixture)
	_knowledge_checks()
	_tool_checks()
	_adversarial_checks()
	if _errors.is_empty():
		print("CARLOS_CARAVANS PASS checks=", _checks)
		quit(0)
	else:
		for error in _errors:
			printerr(error)
		print("CARLOS_CARAVANS FAIL checks=", _checks, " errors=", _errors.size())
		quit(1)

func _knowledge_checks() -> void:
	var fixture := _fixture()
	var economy = fixture.economy
	var basil = economy.caravans[&"basil"]
	for model in fixture.models.values():
		model.position = model.definition.route[-1]
	economy.advance(8.0)
	_expect(basil.traveling and basil.quotes.has(&"oak") and not basil.quotes.has(&"willow")
		and basil.load_size() == 0 and basil.last_plan.mode == &"explore", "trader invented foreign market knowledge")
	var position: Vector2 = basil.position
	var copper: int = basil.copper
	var total: Dictionary = economy.audited_totals()
	economy.advance(10.0)
	_expect(basil.position == position and basil.copper == copper and not basil.quotes.has(&"willow"),
		"economic clock teleported merchant or observed remote quote")
	economy.advance_travel(100.0)
	_expect(not basil.traveling and basil.arrival_pending and not basil.quotes.has(&"willow"),
		"renderer-free road arrival incorrectly settled economic goods")
	economy.advance(13.0)
	_expect(basil.quotes.has(&"willow") and basil.last_plan.mode == &"profit", "arrival did not obtain local quote and plan actual profitable purchase")
	var after: Dictionary = economy.live_totals()
	economy.advance(13.0)
	_expect(economy.live_totals() == after and economy.audited_totals() == total, "same due time duplicated money or cargo")
	# Cached evidence remains fixed even if the world elsewhere changes.
	var old_quote: Dictionary = basil.quotes[&"oak"].duplicate(true)
	fixture.trade.villages[&"oak"].buy[&"wood"] += 100
	fixture.trade.villages[&"oak"].stock[&"wood"] += 100
	_expect(basil.quotes[&"oak"] == old_quote, "cached quote aliased live distant stock/price")
	_expect(not basil.knows(&"oak", old_quote.hour + 49.0), "expired private quote treated as current knowledge")
	_dispose(fixture)

func _tool_checks() -> void:
	var fixture := _fixture()
	var economy = fixture.economy
	var site: Dictionary = economy.sites[&"mine"]
	economy.set_player_presence(economy.player_site(&"mine"))
	var hour := 8.0
	for attempt in range(4):
		_expect(economy.begin_player_work(&"mine", hour, true), "initial independent tool condition unavailable")
		hour += 1.1
		economy.advance(hour)
	_expect(not economy.begin_player_work(&"mine", hour, true), "fifth own batch bypassed exhausted production tool")
	# Move a real already-produced tool from the smith's opening test fixture
	# through an audited recipe; no fabricated item/count in this probe.
	economy.set_player_presence(economy.player_site(&"smith"))
	_expect(economy.begin_player_work(&"smith", hour), "funded smith work unavailable")
	hour += 2.1
	economy.advance(hour)
	_expect(economy.sites[&"smith"].inventory[&"tools"] == 1, "tool production failed")
	# A test-only custody transfer isolates wear/cancel semantics; gameplay
	# transfers require the existing market and physical delivery paths.
	economy.sites[&"smith"].inventory[&"tools"] -= 1
	fixture.trade.player[&"tools"] += 1
	economy.set_player_presence(economy.player_site(&"mine"))
	_expect(economy.begin_player_work(&"mine", hour, true), "owned replacement tool not usable")
	_expect(economy.consumed[&"tools"] == 1 and fixture.trade.player[&"tools"] == 0, "tool service did not consume real owned tool")
	economy.cancel_player_work()
	_expect(economy.player_tool_uses[&"mine"] == 4 and economy.audit().valid,
		"cancel lost reserved tool condition or broke material explanation")
	_expect(site.tool_uses == 4, "independent production consumed employer equipment condition")
	_dispose(fixture)

func _adversarial_checks() -> void:
	var fixture := _fixture()
	var economy = fixture.economy
	var trade = fixture.trade
	# A globally balanced sum must not hide a negative individual account.
	economy.people[&"hazem"].copper -= 7
	economy.sites[&"mine"].copper += 7
	_expect(economy.audited_totals() == economy.audit().initial and not economy.audit().valid,
		"negative owner wallet hidden by compensating treasury balance")
	economy.people[&"hazem"].copper += 7
	economy.sites[&"mine"].copper -= 7
	economy.people[&"hazem"].inventory[&"wood"] -= 1
	trade.sources[&"wood"] += 1
	_expect(not economy.audit().valid, "negative personal item hidden by positive global stock")
	economy.people[&"hazem"].inventory[&"wood"] += 1
	trade.sources[&"wood"] -= 1
	_expect(economy.audit().valid, "owner audit did not recover after exact reversal")
	# A mixed-price load must release the entire original cost when its final
	# unit sells, including the division remainder after a partial sale.
	var nadia = economy.caravans[&"nadia"]
	var local: Dictionary = trade.villages[&"willow"]
	local.stock[&"grain"] -= 3
	nadia.inventory[&"grain"] += 3
	nadia.costs[&"grain"] = 10
	nadia.copper -= 10
	local.merchant_copper += 10
	var price: int = local.sell[&"grain"]
	economy._caravan_sell(nadia, &"willow")
	_expect(nadia.inventory[&"grain"] == 1 and nadia.costs[&"grain"] == 4, "partial mixed-price sale lost acquisition-cost remainder")
	var moved: int = local.stock[&"grain"]
	local.stock[&"grain"] = 0
	economy.sites[&"farm"].inventory[&"grain"] += moved
	economy._caravan_sell(nadia, &"willow")
	_expect(nadia.inventory[&"grain"] == 0 and nadia.costs[&"grain"] == 0
		and nadia.profit == 3 * price - 10, "final mixed-price sale left phantom cost or overstated profit")
	var cash: int = nadia.copper
	economy._caravan_sell(nadia, &"willow")
	_expect(nadia.copper == cash and economy.audit().valid, "sold cargo paid twice or mixed-cost test broke cash/material conservation")
	_dispose(fixture)

	fixture = _fixture()
	economy = fixture.economy
	# Reserving the final production-tool cycle for the player must leave no
	# cycle for a simultaneous employee. Cancellation returns exactly one.
	economy.sites[&"mine"].tool_uses = 1
	fixture.models[&"hazem"].position = economy.player_site(&"mine")
	economy.set_player_presence(economy.player_site(&"mine"))
	_expect(economy.begin_player_work(&"mine", 8.0), "last affordable workshop cycle unavailable to player")
	economy.advance(8.0)
	_expect(economy.sites[&"mine"].tool_uses == 0 and economy.people[&"hazem"].job.is_empty(),
		"employee and player duplicated the final tool cycle")
	economy.cancel_player_work()
	_expect(economy.sites[&"mine"].tool_uses == 1 and economy.audit().valid, "cancelled player work did not refund reserved tool cycle")
	_dispose(fixture)

	fixture = _fixture()
	economy = fixture.economy
	trade = fixture.trade
	for id in [&"salma", &"adel"]:
		fixture.models[id].position = fixture.models[id].definition.route[-1]
	var baker: Dictionary = economy.people[&"adel"]
	economy.sites[&"bake"].inventory[&"bread"] += baker.inventory[&"bread"]
	baker.inventory[&"bread"] = 0
	baker.hunger = 12.0
	trade.sources[&"bread"] += trade.villages[&"oak"].stock[&"bread"]
	trade.villages[&"oak"].stock[&"bread"] = 0
	economy._shop_person(&"adel", &"oak")
	_expect(baker.next_food_trip > economy.now, "physically failed food shopping did not set bounded retry time")
	economy.advance(9.0)
	_expect(not baker.job.is_empty() and baker.haul.is_empty(), "hungry baker with real inputs trapped retrying known empty bread stall")
	_expect(economy.audit().valid, "failed-food retry rule invented food/money")
	_dispose(fixture)

func _expect(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_errors.append(message)
