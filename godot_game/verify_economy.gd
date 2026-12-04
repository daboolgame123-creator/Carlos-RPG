extends SceneTree

const Economy = preload("res://economy.gd")
const Trade = preload("res://market.gd")
const Resident = preload("res://resident.gd")
const PEOPLE := [&"salma", &"adel", &"hazem", &"rashid", &"layla", &"faris", &"suhail", &"maryam"]
var _errors: Array[String] = []
var _checks := 0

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
	economy.configure(trade, models)
	return {"models": models, "trade": trade, "economy": economy}

func _dispose(fixture: Dictionary) -> void:
	for model in fixture.models.values():
		model.free()

func _run() -> void:
	var fixture := _fixture()
	var economy = fixture.economy
	var trade = fixture.trade
	_expect(economy.audit().valid, "genesis does not balance")
	# No player input; resident models and work continue with no terrain/actor
	# scenes loaded. Advance six complete days with real 45px/s road travel.
	var max_cargo := 0
	var physical_deliveries := 0
	economy.fact.connect(func(entry: Dictionary) -> void:
		if entry.kind == &"local_delivery":
			var worker: StringName = entry.details.worker
			_expect(fixture.models[worker].position.distance_to(Economy.MARKETS[entry.village]) <= Economy.REACH,
				"goods sold before physically reaching local market"))
	var step := 0.025
	var hour := 7.7
	var began := Time.get_ticks_usec()
	for iteration in range(5760):
		hour += step
		for model in fixture.models.values():
			model.advance(fposmod(hour, 24.0), step * 20.0)
		economy.advance(hour)
		var carries := 0
		for person in economy.people.values():
			if not person.haul.is_empty():
				carries += 1
		max_cargo = maxi(max_cargo, carries)
		if iteration % 40 == 0:
			_expect(economy.audit().valid, "multi-day cash/material divergence at %.3fh" % hour)
	for entry in economy.ledger:
		if entry.kind == &"local_delivery":
			physical_deliveries += 1
	var result: Dictionary = economy.audit()
	_expect(result.valid, "six-day final cash/material audit")
	_expect(result.wages > 0 and result.meals > 0 and max_cargo > 0, "autonomous wages/needs/hauling absent")
	for profession in Economy.RECIPES:
		_expect(result.completed[profession] >= 2, "profession did not produce repeatedly: %s" % profession)
	_expect(result.consumed[&"grain"] > 0 and result.consumed[&"wood"] > 0
		and result.produced[&"bread"] > 0 and result.produced[&"tools"] > 0,
		"recipe inputs/outputs were not transformed")
	_expect(economy.ledger.size() <= Economy.LEDGER_LIMIT, "unbounded economic event memory")
	_expect(trade.player[&"copper"] == 14 and trade.player[&"grain"] == 0, "autonomy changed untouched player assets")
	print("CARLOS_ECONOMY_MULTIDAY ", JSON.stringify({"days": 6, "audit": result,
		"max_simultaneous_hauls": max_cargo, "recent_deliveries": physical_deliveries,
		"cpu_ms": (Time.get_ticks_usec() - began) / 1000.0}))
	_dispose(fixture)
	_player_checks()
	_worker_checks()
	if _errors.is_empty():
		print("CARLOS_ECONOMY PASS checks=", _checks)
		quit(0)
	else:
		for error in _errors:
			printerr(error)
		print("CARLOS_ECONOMY FAIL checks=", _checks, " errors=", _errors.size())
		quit(1)

func _player_checks() -> void:
	var fixture := _fixture()
	var economy = fixture.economy
	var trade = fixture.trade
	var initial: Dictionary = economy.audit().initial
	_expect(not economy.begin_player_work(&"mine", 7.7), "remote player work accepted")
	_expect(not economy.begin_player_work(&"forged", 7.7), "unknown recipe accepted")
	economy.set_player_presence(economy.player_site(&"mine"))
	_expect(economy.begin_player_work(&"mine", 7.7), "funded local employment rejected")
	_expect(not economy.begin_player_work(&"mine", 7.7), "double work reserves same materials")
	_expect(economy.audit().valid, "in-progress input/wage escrow missing from audit")
	economy.advance(8.6)
	_expect(trade.player[&"copper"] == 14 and economy.sites[&"mine"].inventory[&"iron_ore"] == 0,
		"arrival paid/produced without duration")
	economy.set_player_presence(Vector2.ZERO)
	_expect(economy.player_job.is_empty() and economy.audit().valid, "leaving site did not refund exact inputs/wage")
	economy.set_player_presence(economy.player_site(&"mine"))
	_expect(economy.begin_player_work(&"mine", 8.6), "second genuine work rejected")
	economy.advance(9.7)
	_expect(trade.player[&"copper"] == 16 and economy.sites[&"mine"].inventory[&"iron_ore"] == 2,
		"completed paid work did not transfer funded wages and employer product")
	economy.advance(9.7)
	_expect(trade.player[&"copper"] == 16, "duplicate due-time paid wage twice")
	_expect(economy.begin_player_work(&"mine", 9.7, true), "independent mining rejected")
	economy.advance(10.8)
	_expect(trade.player[&"iron_ore"] == 2 and trade.player[&"copper"] == 16, "own production paid employer wage or lost owned output")
	economy.set_player_presence(economy.player_site(&"farm"))
	_expect(economy.begin_player_work(&"farm", 10.8, true), "own farming ignored authentic initial seed/water")
	economy.advance(12.9)
	_expect(trade.player[&"grain"] == 4 and trade.player[&"seed"] == 1 and trade.player[&"water"] == 3,
		"farming input consumption/seed return incorrect")
	_expect(economy.audited_totals() == initial, "player work broke conservation")
	economy.sites[&"mine"].copper = 0
	economy.set_player_presence(economy.player_site(&"mine"))
	_expect(not economy.begin_player_work(&"mine", 12.9), "insolvent employer created a wage")
	_dispose(fixture)

func _worker_checks() -> void:
	var fixture := _fixture()
	var economy = fixture.economy
	var miner = fixture.models[&"hazem"]
	miner.position = miner.definition.route[-1]
	economy.advance(9.0)
	_expect(not economy.people[&"hazem"].job.is_empty(), "worker failed to reserve job at actual site")
	var wallet: int = economy.people[&"hazem"].copper
	miner.position = miner.definition.route[0]
	economy.advance(10.2)
	_expect(economy.people[&"hazem"].job.is_empty() and economy.people[&"hazem"].copper == wallet,
		"worker paid despite abandoning actual worksite")
	_expect(economy.audit().valid, "abandoned work did not return escrow")
	_dispose(fixture)

func _expect(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_errors.append(message)
