extends SceneTree

const Guild = preload("res://guild.gd")
const Economy = preload("res://economy.gd")
const Trade = preload("res://market.gd")
const Resident = preload("res://resident.gd")
const Combat = preload("res://combat.gd")
const Actor = preload("res://actor.gd")
const IDS := [&"salma", &"adel", &"hazem", &"rashid", &"layla", &"faris", &"suhail", &"maryam"]
var _checks := 0
var _errors: Array[String] = []

class OfflineAdapter:
	extends "res://guild_combat_adapter.gd"
	func terrain_blocked(_from: Vector2, _to: Vector2) -> bool:
		# Real road geometry is independently checked in verify_guild_paths.
		# This test deliberately runs every original threat offscreen.
		return false

func _initialize() -> void:
	call_deferred("_run")

func fixture() -> Dictionary:
	var models := {}
	for id in IDS:
		var model := Resident.new()
		model.configure(load("res://residents/%s.tres" % id))
		models[id] = model
	var economy := Economy.new()
	economy.configure(Trade.new(), models, 7.7, true, true)
	var combat := Combat.new()
	combat.player = Actor.new()
	combat.player.max_hp = 8
	combat.player.hp = 8
	var adapter := OfflineAdapter.new()
	adapter.configure(combat)
	var guild := Guild.new()
	guild.configure(economy, adapter, 7.7)
	return {"models": models, "economy": economy, "combat": combat, "adapter": adapter,
		"guild": guild, "hour": 7.7, "player_position": Guild.HALL, "player_hp": 8, "steps": 0}

func dispose(world: Dictionary) -> void:
	for model in world.models.values():
		model.free()
	world.combat.player.free()
	world.combat.free()

func step(world: Dictionary, delta := 0.1) -> void:
	world.hour += delta / 20.0
	world.player_hp = world.combat.player.hp
	for model in world.models.values():
		model.advance(fposmod(world.hour, 24.0), delta)
	world.guild.tick_travel_and_combat(delta, world.hour, world.player_position, world.player_hp)
	world.economy.advance_travel(delta)
	world.economy.advance(world.hour)
	world.guild.advance(world.hour)
	world.steps += 1
	if world.steps % 20 == 0:
		_expect(world.economy.live_totals()[&"copper"] + world.guild.wallet_escrow_totals()[&"copper"] == 624,
			"guild escrow/wallet changed the 624 actual copper")
		var explanation: Dictionary = world.economy.audited_totals()
		explanation[&"copper"] += world.guild.wallet_escrow_totals()[&"copper"]
		_expect(explanation == world.economy._initial and world.economy._owners_nonnegative(),
			"guild journey changed economic resources or owner nonnegative bounds")
		var valid: Dictionary = world.guild.validate_save(world.guild.capture_save())
		_expect(valid.ok, "own genuine guild snapshot rejected: %s" % valid.error)

func first_offer(world: Dictionary) -> int:
	for attempt in range(18000):
		step(world)
		for contract in world.guild.contracts.values():
			if contract.status == &"offered":
				# A single-convoy combat/settlement fixture: reverse offers can now
				# overlap a second caravan whose NPC kills the same finite goblin.
				# Full multi-caravan traffic remains covered by endurance tests.
				for id in world.economy.caravans:
					if id != contract.caravan: world.guild.caravan_condition[id].paused = true
				return contract.id
	return 0

func _run() -> void:
	var world := fixture()
	_expect(world.guild.wallet_escrow_totals()[&"copper"] == 0 and world.combat.threats.size() == 8,
		"guild created starting money or new enemies")
	_expect(world.guild.validate_save(world.guild.capture_save()).ok, "fresh module snapshot rejected")
	var identifier := first_offer(world)
	_expect(identifier > 0 and not world.guild.public_risk.is_empty(), "real empty-road exploration did not publish a local offer")
	if identifier > 0:
		var contract: Dictionary = world.guild.contracts[identifier]
		_expect(contract.escrow > 0 and contract.custody == contract.caravan
			and world.economy.pending_departures.has(contract.caravan), "offer not backed by traveling merchant's actual reserved funds")
		var old_cargo: Dictionary = world.economy.caravans[contract.caravan].inventory.duplicate()
		for attempt in range(20):
			step(world)
		_expect(world.economy.caravans[contract.caravan].inventory == old_cargo,
			"held caravan resold/rebought its planned cargo before departure")
		for attempt in range(20000):
			step(world)
			if contract.settled:
				break
		_expect(contract.status == &"completed" and contract.escort in Guild.MEMBER_IDS,
			"autonomous local NPC did not join, physically escort and complete a real trip")
		if contract.status == &"completed":
			var member: Dictionary = world.guild.members[contract.escort]
			_expect(member.copper == contract.reward and member.trust == 1 and contract.escrow == 0,
				"NPC reward/trust not paid once from the contract escrow")
			var rows: Array = world.guild.board_entries()
			var concealed := false
			for row in rows:
				if row.id == identifier:
					concealed = row.status == &"departed"
			_expect(concealed and not contract.reported, "Oak board disclosed unreported remote NPC result")
			world.guild._complete(contract)
			_expect(member.copper == contract.reward and member.trust == 1, "arrival paid NPC reward twice")
			for attempt in range(16000):
				step(world)
				if contract.reported:
					break
			_expect(contract.reported and member.position.distance_to(Guild.HALL) < 1.0,
				"NPC outcome was reported without actual return to the guild")
		print("CARLOS_GUILD_AUTONOMOUS ", JSON.stringify({"hour": world.hour, "contract": contract,
			"goblin_hp": world.adapter.snapshot_threat(Guild.GOBLIN).hp,
			"members": world.guild.members, "wallets": world.guild.wallet_escrow_totals(),
			"core_copper": world.economy.live_totals()[&"copper"]}))
	_expect(world.combat.threats.size() == 8, "escort encounter created replacement enemies")
	dispose(world)
	_npc_profile(&"rima")
	_npc_profile(&"tarek")
	_player_checks()
	_player_journey(false)
	_player_journey(true)
	_bow_checks()
	_save_checks()
	_visitor_claim_checks()
	if _errors.is_empty():
		print("CARLOS_GUILD PASS checks=", _checks)
		quit(0)
	else:
		for message in _errors:
			printerr(message)
		print("CARLOS_GUILD FAIL checks=", _checks, " errors=", _errors.size())
		quit(1)

func _player_checks() -> void:
	var world := fixture()
	var guild = world.guild
	_expect(not guild.join(Vector2.ZERO), "remote membership accepted")
	_expect(guild.join(Guild.HALL) and guild.player_member and guild.player_trust == 0,
		"optional free membership failed")
	var identifier := first_offer(world)
	_expect(identifier > 0, "player test missing genuine contract")
	if identifier > 0:
		var contract: Dictionary = guild.contracts[identifier]
		var cash: int = world.economy.trade.player[&"copper"]
		_expect(guild.reject(identifier) and guild.player_trust == 0 and world.economy.trade.player[&"copper"] == cash,
			"rejecting a public offer charged money or reputation")
		_expect(guild.accept(identifier, Guild.HALL) and not guild.accept(identifier, Guild.HALL),
			"local contract acceptance failed or accepted same work twice")
		_expect(guild.abandon(Guild.HALL) and contract.settled and contract.escrow == 0
			and guild.player_trust == 0 and guild.player_contract == 0,
			"abandon did not return actual caravan escrow without a penalty")
		var copper: int = world.economy.caravans[contract.caravan].copper
		guild._fail(contract, &"abandoned")
		_expect(world.economy.caravans[contract.caravan].copper == copper, "failed contract refunded twice")
	dispose(world)

func _npc_profile(chosen: StringName) -> void:
	var world := fixture()
	for id in Guild.MEMBER_IDS:
		if id != chosen:
			# Existing pre-injured colleagues choose rest rather than a contract;
			# no one is teleported, funded or granted a substitute monster.
			world.guild.members[id].hp = 2
	var identifier := first_offer(world)
	_expect(identifier > 0, "profile run missing actual public contract")
	var arrows := 0
	if identifier > 0:
		var contract: Dictionary = world.guild.contracts[identifier]
		for iteration in range(20000):
			step(world, 1.0 / 60.0 if not world.guild.enemy_ai.is_empty() else 0.1)
			arrows = maxi(arrows, world.guild.missiles.size())
			if contract.settled:
				break
		var member: Dictionary = world.guild.members[chosen]
		_expect(contract.escort == chosen and contract.status == &"completed" and member.attack_serial > 0,
			"independent %s profile did not accept, physically fight and complete" % chosen)
		_expect(member.copper == contract.reward and world.adapter.snapshot_threat(Guild.GOBLIN).hp == 0,
			"weapon profile did not resolve the existing goblin or exact reward")
		if chosen == &"rima":
			_expect(arrows > 0, "natural bow escort omitted projectile travel")
		print("CARLOS_GUILD_PROFILE ", JSON.stringify({"member": chosen, "hp": member.hp, "attacks": member.attack_serial,
			"arrows": arrows, "reward": member.copper, "status": contract.status}))
	dispose(world)

func _bow_checks() -> void:
	var world := fixture()
	var guild = world.guild
	var rima: Dictionary = guild.members[&"rima"]
	var threat: Dictionary = world.adapter.snapshot_threat(Guild.GOBLIN)
	_expect(world.adapter.claim_threat(Guild.GOBLIN, 777), "existing goblin claim failed")
	rima.position = threat.position + Vector2(0, 110)
	rima.aim = Vector2.UP
	var hp: int = threat.hp
	guild._fight_member(rima, Guild.GOBLIN, 0.01)
	_expect(guild.missiles.is_empty() and rima.windup > 0.0
		and world.adapter.snapshot_threat(Guild.GOBLIN).hp == hp, "bow hit immediately before weapon windup")
	guild._fight_member(rima, Guild.GOBLIN, 0.18)
	_expect(guild.missiles.size() == 1 and world.adapter.snapshot_threat(Guild.GOBLIN).hp == hp,
		"bow had no real projectile travel")
	guild._step_missiles(0.1)
	_expect(world.adapter.snapshot_threat(Guild.GOBLIN).hp == hp and not guild.missiles.is_empty(),
		"distant bow arrow hit before traveling to the target")
	guild._step_missiles(0.25)
	_expect(world.adapter.snapshot_threat(Guild.GOBLIN).hp == hp - 2 and guild.missiles.is_empty(),
		"bow projectile did not damage the same existing goblin once")
	guild._step_missiles(1.0)
	_expect(world.adapter.snapshot_threat(Guild.GOBLIN).hp == hp - 2, "spent bow projectile damaged twice")
	dispose(world)

func _save_checks() -> void:
	var world := fixture()
	var guild = world.guild
	var saved: Dictionary = guild.capture_save()
	var forged: Dictionary = saved.duplicate(true)
	forged.player_contract = 999
	_expect(not guild.validate_save(forged).ok, "dangling player contract accepted")
	forged = saved.duplicate(true)
	forged.members[&"mazen"].contract_id = 999
	_expect(not guild.validate_save(forged).ok, "dangling NPC contract accepted")
	forged = saved.duplicate(true)
	forged.members[&"rima"].copper = -1
	_expect(not guild.validate_save(forged).ok, "negative guild wallet accepted")
	var before: Dictionary = world.economy.live_totals()
	world.economy.now = 35.0
	_expect(guild.apply_save({}).ok and guild.now == 35.0 and guild.wallet_escrow_totals()[&"copper"] == 0
		and world.economy.live_totals() == before, "missing B extension reset core world or granted guild money")
	dispose(world)

func _player_journey(wounded_merchant: bool) -> void:
	var world := fixture()
	var guild = world.guild
	guild.join(Guild.HALL)
	var identifier := first_offer(world)
	_expect(identifier > 0, "player journey missing genuine offer")
	if identifier == 0:
		dispose(world)
		return
	var contract: Dictionary = guild.contracts[identifier]
	_expect(guild.accept(identifier, Guild.HALL), "player could not accept actual funded journey")
	var caravan = world.economy.caravans[contract.caravan]
	if wounded_merchant:
		# A declared pre-injured merchant is a rejection/failure probe, not a
		# second world genesis or a resource/capital change.
		guild.caravan_condition[caravan.id].hp = 1
	var approach: PackedVector2Array = guild._joining_route(world.player_position,contract.origin)
	var waypoint := 0
	var attack_cooldown := 0.0
	var alive_before: int = world.adapter.snapshot_threat(Guild.GOBLIN).hp
	for iteration in range(24000):
		var delta := 0.05
		attack_cooldown = maxf(0.0, attack_cooldown - delta)
		var target: Vector2 = caravan.position
		if contract.status == &"accepted" and waypoint < approach.size():
			target = approach[waypoint]
			if world.player_position.distance_to(target) < 0.01:
				waypoint += 1
		elif not wounded_merchant and guild.enemy_ai.has(Guild.GOBLIN):
			var threat: Dictionary = world.adapter.snapshot_threat(Guild.GOBLIN)
			if threat.hp > 0:
				target = threat.position
				if world.player_position.distance_to(target) <= 36.0:
					target = world.player_position
					if attack_cooldown <= 0.0:
						world.adapter.apply_road_damage(Guild.GOBLIN, 2, world.player_position)
						attack_cooldown = 0.32
		var old: Vector2 = world.player_position
		world.player_position = old.move_toward(target, 108.0 * delta)
		_expect(old.distance_to(world.player_position) <= 108.0 * delta + 0.001, "player escort probe teleported to merchant")
		step(world, delta)
		if contract.settled:
			break
	if wounded_merchant:
		_expect(contract.status == &"failed" and contract.result == &"dead" and contract.escrow == 0,
			"actual monster impact on wounded trader did not fail and refund active escort")
		_expect(guild.caravan_condition[caravan.id].hp == 0 and not guild.can_caravan_advance(caravan) and caravan.traveling,
			"incapacitated merchant teleported or lost its canonical pending road journey")
		var position: Vector2 = caravan.position
		var cargo: Dictionary = caravan.inventory.duplicate()
		var copper: int = caravan.copper
		for attempt in range(30):
			step(world)
		_expect(caravan.position == position and caravan.inventory == cargo and caravan.copper == copper,
			"stranded trader's physical goods/cash moved or duplicated")
	else:
		_expect(contract.status == &"completed" and guild.player_trust == 1 and guild.player_contract == 0,
			"actual player escort did not complete and earn one trust")
		_expect(world.economy.trade.player[&"copper"] == 14 + contract.reward,
			"player escort payment did not come from the actual existing escrow")
		var copper: int = world.economy.trade.player[&"copper"]
		guild._complete(contract)
		_expect(world.economy.trade.player[&"copper"] == copper and guild.player_trust == 1,
			"same player arrival paid twice")
		_expect(alive_before == 7 and world.adapter.snapshot_threat(Guild.GOBLIN).hp == 0,
			"player journey did not use the existing finite live goblin")
	dispose(world)

func _expect(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_errors.append(message)

# Isolated road-trigger fixture. A valid visiting goblin is not teleported
# back to the road, and the same risk roll stays available after its return.
func _visitor_claim_checks() -> void:
	var world:=fixture()
	var guild=world.guild
	var threat:Dictionary=world.adapter._find(Guild.GOBLIN)
	var caravan=world.economy.caravans[&"basil"]
	var home:Vector2=threat.home
	var away:=Vector2(home.x,-32.0)
	threat.position=away
	_expect(Combat.valid_threat_position(threat),"visiting goblin is valid")
	_expect(not world.adapter.claim_threat(Guild.GOBLIN,777) and world.combat.road_claims.is_empty(),"road adapter refuses visiting goblin")
	# Controlled departure/cargo and deterministic positive roll; no
	# canonical save, time advance or economy accounting in this fixture.
	caravan.position=home
	caravan.traveling=true
	caravan.journeys=1
	caravan.inventory[caravan.inventory.keys()[0]]=1
	guild.now=8.0
	guild.risk_opened=7.7
	guild.public_risk={"hour":7.7,"position":home,"alive":true,"seen":7.7}
	guild.caravan_condition[caravan.id].departure_hour=8.0
	guild.random_state=0
	var ready:float=guild.threat_ready
	guild._consider_encounter(caravan)
	_expect(guild.enemy_ai.is_empty() and world.combat.road_claims.is_empty() and threat.position==away,"visitor keeps local custody and position")
	_expect(guild.random_state==0 and guild.risk_rolls.is_empty() and guild.threat_ready==ready and not guild.caravan_condition[caravan.id].paused,"deferred visitor spends no roll/cooldown and does not pause road")
	threat.position=home
	guild._consider_encounter(caravan)
	_expect(guild.enemy_ai.has(Guild.GOBLIN) and world.combat.road_claims.has(Guild.GOBLIN) and guild.risk_rolls.size()==1 and guild.caravan_condition[caravan.id].paused,"original risk and claim resume at home")
	print("CARLOS_GUILD_VISITOR ",JSON.stringify({"outside":str(away),"home":str(home),"claimed_after_return":guild.enemy_ai.has(Guild.GOBLIN),"risk_rolls":guild.risk_rolls.size(),"errors":_errors.size()}))
	dispose(world)
