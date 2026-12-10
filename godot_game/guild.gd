extends RefCounted

signal changed
signal notice(text: String)
signal actor_damaged(id: StringName, amount: int)

const Weapons = preload("res://weapons.gd")
const HALL := Vector2(800, 254)
const MARKET := Vector2(354, 274)
const GOBLIN := &"goblin_pass"
const ROAD_TERRITORY := Rect2(1536,0,1536,576)
const MEMBER_IDS := [&"mazen", &"rima", &"tarek"]
const CARAVAN_IDS := [&"basil", &"nadia"]
const PROFILES := {
	&"mazen": {"title": "مازن", "weapon": &"sword", "hp": 8, "strength": 4, "agility": 3, "endurance": 4},
	&"rima": {"title": "ريما", "weapon": &"bow", "hp": 6, "strength": 2, "agility": 5, "endurance": 3},
	&"tarek": {"title": "طارق", "weapon": &"axe", "hp": 10, "strength": 5, "agility": 2, "endurance": 5},
}
const HISTORY_LIMIT := 64
const HOLD_HOURS := 0.9
const APPLY_AFTER := 0.25
const JOIN_REACH := 36.0
const ESCORT_REACH := 100.0
const WALK := 45.0
const ESCORT_WALK := 60.0
const BATTLE_WALK := 72.0
const STATE_FIELDS := ["version", "members", "contracts", "enemy_ai", "missiles", "caravan_condition", "road_reports",
	"public_risk", "player_member", "player_trust", "player_contract", "journal", "reports", "now", "next_think",
	"next_contract_id", "random_state", "risk_rolls", "threat_ready", "risk_opened", "pending_departures"]

var economy
var adapter
var members: Dictionary = {}
var contracts: Dictionary = {}
var enemy_ai: Dictionary = {}
var missiles: Array = []
var caravan_condition: Dictionary = {}
var road_reports: Dictionary = {}
var public_risk: Dictionary = {}
var player_member := false
var player_trust := 0
var player_contract := 0
var journal: Array = []
var reports: Array = []
var now := 7.7
var next_think := 7.7
var next_contract_id := 1
var random_state := 0x13579bdf
var risk_rolls: Dictionary = {}
var threat_ready := 0.0
var risk_opened := -1.0
var clerk := {"title": "جابر", "position": HALL}
var _player_position := Vector2.ZERO
var _player_hp := 8

func configure(world_economy, combat_adapter, start_hour: float) -> void:
	economy = world_economy
	adapter = combat_adapter
	_initialize(start_hour)
	economy.departure_gate = request_departure
	economy.travel_gate = can_caravan_advance
	economy.fact.connect(_economic_fact)

func _initialize(hour: float) -> void:
	members.clear()
	contracts.clear()
	enemy_ai.clear()
	missiles.clear()
	caravan_condition.clear()
	road_reports.clear()
	public_risk.clear()
	journal.clear()
	reports.clear()
	player_member = false
	player_trust = 0
	player_contract = 0
	now = hour
	next_think = hour
	next_contract_id = 1
	random_state = 0x13579bdf
	risk_rolls.clear()
	threat_ready = hour
	risk_opened = -1.0
	for index in MEMBER_IDS.size():
		var id: StringName = MEMBER_IDS[index]
		var profile: Dictionary = PROFILES[id]
		members[id] = {"id": id, "title": profile.title, "weapon": profile.weapon,
			"position": HALL + Vector2((index - 1) * 12, 20), "facing": Vector2.DOWN,
			"hp": profile.hp, "max_hp": profile.hp, "copper": 0, "trust": 0, "status": &"idle",
			"stats": {"strength": profile.strength, "agility": profile.agility, "endurance": profile.endurance},
			"contract_id": 0, "route": PackedVector2Array(), "waypoint": 0,
			"cooldown": 0.0, "windup": 0.0, "aim": Vector2.DOWN, "attack_serial": 0,
			"completions": 0, "return_contract": 0}
	for id in CARAVAN_IDS:
		caravan_condition[id] = {"hp": 6, "max_hp": 6, "paused": false,
			"departure_hour": hour, "journey": 0, "origin": &"oak"}

func join(position: Vector2) -> bool:
	if position.distance_to(HALL) > JOIN_REACH:
		return false
	player_member = true
	changed.emit()
	return true

func accept(identifier: int, position: Vector2) -> bool:
	if not player_member or player_contract != 0 or position.distance_to(HALL) > JOIN_REACH \
		or not contracts.has(identifier):
		return false
	var contract: Dictionary = contracts[identifier]
	if contract.status != &"offered" or now >= contract.due:
		return false
	contract.escort = &"player"
	contract.status = &"accepted"
	player_contract = identifier
	_journal("قبلت مرافقة %s. قابل القافلة عند سوق %s قبل انطلاقها." % [economy.caravans[contract.caravan].title, "السنديان" if contract.origin == &"oak" else "الصفصاف"])
	changed.emit()
	return true

func reject(identifier: int) -> bool:
	if not contracts.has(identifier) or contracts[identifier].status != &"offered":
		return false
	contracts[identifier].player_rejected = true
	changed.emit()
	return true

func abandon(_position := Vector2.ZERO) -> bool:
	if player_contract == 0 or not contracts.has(player_contract):
		return false
	_fail(contracts[player_contract], &"abandoned")
	return true

func request_departure(caravan, destination: StringName, hour: float) -> float:
	if caravan.village == destination or destination not in [&"oak", &"willow"] or caravan.load_size() == 0 \
		or caravan_condition[caravan.id].hp <= 0 or public_risk.is_empty() \
		or not public_risk.get("alive", false) or hour - public_risk.hour > 48.0:
		return hour
	# A stale but genuinely observed public risk can justify an escort until
	# a physical witness brings newer news. The poster cannot inspect distant
	# current monster hp. Encounters still require that original monster alive.
	var trip: int = caravan.journeys + 1
	for contract in contracts.values():
		if contract.caravan == caravan.id and contract.journey == trip:
			return contract.due if contract.status in [&"offered", &"accepted"] else hour
	var margin: int = caravan.last_plan.get("expected_profit", 0)
	var reward := mini(6, mini(caravan.copper, int(margin / 2)))
	if reward < 2:
		return hour
	var hold := HOLD_HOURS
	if caravan.village == &"willow":
		var joining := _joining_route(HALL, &"willow")
		hold += _route_remaining(HALL, joining, 0) / WALK / 20.0
	var identifier := next_contract_id
	next_contract_id += 1
	caravan.copper -= reward
	contracts[identifier] = {"id": identifier, "caravan": caravan.id, "journey": trip,
		"origin": caravan.village, "destination": destination, "offered": hour, "due": hour + hold,
		"status": &"offered", "escort": &"", "reward": reward, "escrow": reward,
		"custody": caravan.id, "joined": false, "distance": 0.0, "last_caravan_distance": caravan.distance_traveled,
		"away_seconds": 0.0, "settled": false, "reported": false, "player_rejected": false,
		"finished": -1.0, "result": &"", "saw_dead": false}
	_report("طلب %s مرافقًا إلى %s؛ الأجر %d نحاس محجوز من ماله." % [caravan.title, "السنديان" if destination == &"oak" else "الصفصاف", reward])
	_trim()
	changed.emit()
	return hour + hold

func can_caravan_advance(caravan) -> bool:
	return not caravan_condition.has(caravan.id) or \
		(caravan_condition[caravan.id].hp > 0 and not caravan_condition[caravan.id].paused)

func advance(hour: float) -> void:
	if hour < now:
		return
	now = hour
	if now < next_think:
		return
	next_think = now + 0.1
	for caravan in economy.caravans.values():
		_observe_road(caravan)
		_consider_encounter(caravan)
	for contract in contracts.values():
		if contract.status != &"offered" or now < contract.offered + APPLY_AFTER or now >= contract.due:
			continue
		var chosen: StringName = &""
		for id in MEMBER_IDS:
			var member: Dictionary = members[id]
			if member.status != &"idle" or member.hp < 3 or member.position.distance_to(HALL) > 36.0:
				continue
			if chosen == &"" or member.completions < members[chosen].completions:
				chosen = id
		if chosen != &"":
			contract.escort = chosen
			contract.status = &"accepted"
			members[chosen].status = &"joining"
			members[chosen].contract_id = contract.id
			_set_route(members[chosen], _joining_route(members[chosen].position, contract.origin))
	changed.emit()

func tick_travel_and_combat(delta: float, hour: float, player_position: Vector2, player_hp: int, combat_delta := -1.0) -> void:
	if delta <= 0.0:
		return
	now = maxf(now, hour)
	_player_position = player_position
	_player_hp = player_hp
	var battle_delta: float = delta if combat_delta < 0.0 else combat_delta
	for id in MEMBER_IDS:
		var member: Dictionary = members[id]
		member.cooldown = maxf(0.0, member.cooldown - battle_delta)
		if member.hp <= 0:
			member.status = &"dead"
			continue
		if member.status in [&"joining", &"returning"]:
			_walk_route(member, delta)
			if member.waypoint >= member.route.size():
				if member.status == &"returning":
					_finish_return(member)
				else:
					member.status = &"waiting"
		elif member.status == &"escorting":
			_follow_member(member, delta, battle_delta)
	if battle_delta > 0.0:
		for identifier in enemy_ai.keys():
			_tick_enemy(identifier, battle_delta)
		_step_missiles(battle_delta)
	for contract in contracts.values():
		if contract.status != &"active":
			continue
		var caravan = economy.caravans[contract.caravan]
		var position: Vector2 = _escort_position(contract)
		var alive := _escort_hp(contract) > 0
		if not alive or caravan_condition[contract.caravan].hp <= 0:
			_fail(contract, &"dead")
			continue
		if position.distance_to(caravan.position) > 160.0:
			contract.away_seconds += battle_delta if contract.escort == &"player" else delta
		else:
			contract.away_seconds = 0.0
			contract.distance += maxf(0.0, caravan.distance_traveled - contract.last_caravan_distance)
		contract.last_caravan_distance = caravan.distance_traveled
		if contract.away_seconds > 5.0:
			_fail(contract, &"abandoned")

func _economic_fact(event: Dictionary) -> void:
	if event.kind not in [&"caravan_departure", &"caravan_arrival"]:
		return
	var id: StringName = event.details.worker
	if not economy.caravans.has(id):
		return
	var caravan = economy.caravans[id]
	if event.kind == &"caravan_arrival":
		if road_reports.has(id):
			var seen: Dictionary = road_reports[id]
			public_risk = {"hour": event.hour, "alive": seen.alive, "seen": seen.hour, "position": seen.position}
			if risk_opened < 0.0 and seen.alive:
				risk_opened = event.hour
			_report("أبلغ %s عند السوق عن %s في ممر الغابة." % [caravan.title, "كوبلن" if seen.alive else "كوبلن مقتول"])
			road_reports.erase(id)
		for contract in contracts.values():
			if contract.caravan == id and contract.status == &"active" and contract.destination == event.village:
				_complete(contract)
		return
	caravan_condition[id].departure_hour = event.hour
	caravan_condition[id].journey = caravan.journeys
	caravan_condition[id].origin = event.village
	for contract in contracts.values():
		if contract.caravan != id or contract.journey != caravan.journeys or contract.status not in [&"offered", &"accepted"]:
			continue
		if contract.status != &"accepted" or _escort_hp(contract) <= 0 \
			or _escort_position(contract).distance_to(caravan.position) > ESCORT_REACH:
			_fail(contract, &"not_joined")
			continue
		contract.status = &"active"
		contract.joined = true
		contract.last_caravan_distance = caravan.distance_traveled
		if contract.escort != &"player":
			members[contract.escort].status = &"escorting"
			members[contract.escort].route = caravan.route.duplicate()
			members[contract.escort].waypoint = 1
		_report("انطلقت قافلة %s بمرافق من النقابة." % caravan.title)

func _observe_road(caravan) -> void:
	if not caravan.traveling:
		return
	var threat: Dictionary = adapter.snapshot_threat(GOBLIN)
	if threat.is_empty() or caravan.position.distance_to(threat.position) > threat.profile.detect:
		return
	road_reports[caravan.id] = {"hour": now, "position": threat.position, "alive": threat.hp > 0}

func _consider_encounter(caravan) -> void:
	if not caravan.traveling or caravan.load_size() == 0 or public_risk.is_empty() \
		or risk_opened < 0.0 or caravan_condition[caravan.id].departure_hour <= risk_opened \
		or caravan_condition[caravan.id].hp <= 0 or enemy_ai.has(GOBLIN) or now < threat_ready:
		return
	var threat: Dictionary = adapter.snapshot_threat(GOBLIN)
	if threat.is_empty() or threat.hp <= 0 or caravan.position.distance_to(threat.home) > threat.profile.detect:
		return
	# A local pursuer outside the road map remains owned by local combat.
	# Defer BEFORE spending the journey risk roll or threat cooldown.
	if not ROAD_TERRITORY.has_point(threat.position):
		return
	var token := "%s:%d" % [caravan.id, caravan.journeys]
	if risk_rolls.has(token):
		return
	random_state = (random_state * 1103515245 + 12345) & 0x7fffffff
	var attack := random_state % 100 < 55
	risk_rolls[token] = attack
	while risk_rolls.size() > HISTORY_LIMIT:
		risk_rolls.erase(risk_rolls.keys()[0])
	threat_ready = now + 4.0
	var owner := maxi(1, token.hash() & 0x7fffffff)
	if not attack or not adapter.claim_threat(GOBLIN, owner):
		return
	enemy_ai[GOBLIN] = {"owner": owner, "caravan": caravan.id, "position": threat.position,
		"home": threat.home, "cooldown": threat.get("cooldown", 0.0), "windup": 0.0,
		"aim": Vector2.DOWN, "target": caravan.id}
	caravan_condition[caravan.id].paused = true

func _tick_enemy(identifier: StringName, delta: float) -> void:
	var state: Dictionary = enemy_ai[identifier]
	var threat: Dictionary = adapter.snapshot_threat(identifier)
	var caravan = economy.caravans[state.caravan]
	if threat.is_empty() or threat.hp <= 0 or caravan_condition[state.caravan].hp <= 0:
		_release_enemy(identifier, threat.get("hp", 0) <= 0)
		return
	# Player attacks update the same actual hp through the existing combat
	# adapter. There is no second monster health pool or replacement spawn.
	state.position = threat.position
	var profile: Dictionary = threat.profile
	state.cooldown = maxf(0.0, state.cooldown - delta)
	var target := _enemy_target(state, profile)
	var offset: Vector2 = target.position - state.position
	if state.windup > 0.0:
		state.windup = maxf(0.0, state.windup - delta)
		if state.windup <= 0.0:
			var current := _target_pose(state.target)
			var impact: Vector2 = current.position - state.position
			if current.hp > 0 and impact.length() <= profile.reach \
				and (impact.is_zero_approx() or impact.normalized().dot(state.aim) >= profile.cone):
				_hurt_target(state.target, profile.damage,state.position)
			state.cooldown = profile.cooldown
	elif offset.length() <= profile.reach and state.cooldown <= 0.0:
		state.windup = profile.tell
		state.aim = offset.normalized() if not offset.is_zero_approx() else Vector2.DOWN
		state.target = target.id
	else:
		var destination: Vector2 = state.position.move_toward(target.position, profile.speed * delta)
		destination.x = clampf(destination.x, 1544.0, 3064.0)
		destination.y = clampf(destination.y, 8.0, 568.0)
		if destination.distance_to(state.home) <= profile.leash and not _blocked(state.position, destination):
			state.position = destination
	adapter.sync_road_state(identifier, state)

func _enemy_target(state: Dictionary, profile: Dictionary) -> Dictionary:
	var caravan = economy.caravans[state.caravan]
	var result := {"id": state.caravan, "position": caravan.position, "hp": caravan_condition[state.caravan].hp}
	var nearest: float = state.position.distance_squared_to(caravan.position)
	for member in members.values():
		if member.status != &"escorting" or member.hp <= 0:
			continue
		var distance: float = state.position.distance_squared_to(member.position)
		if distance < nearest:
			nearest = distance
			result = {"id": member.id, "position": member.position, "hp": member.hp}
	if _player_hp > 0 and ROAD_TERRITORY.has_point(_player_position) \
		and _player_position.distance_to(state.home) <= profile.leash \
		and state.position.distance_squared_to(_player_position) < nearest:
		result = {"id": &"player", "position": _player_position, "hp": _player_hp}
	return result

func _target_pose(id: StringName) -> Dictionary:
	if id == &"player":
		return {"position": _player_position, "hp": _player_hp}
	if members.has(id):
		return {"position": members[id].position, "hp": members[id].hp}
	return {"position": economy.caravans[id].position, "hp": caravan_condition[id].hp}

func _hurt_target(id: StringName, damage: int, source := Vector2.INF) -> void:
	if id == &"player":
		var dealt := damage
		if source.is_finite() and adapter.has_method("hurt_player_from"):
			dealt=adapter.hurt_player_from(damage,source)
		elif adapter.has_method("hurt_player"):
			adapter.hurt_player(damage)
		_player_hp = maxi(0, _player_hp - dealt)
	elif members.has(id):
		var before: int = members[id].hp
		members[id].hp = maxi(0, members[id].hp - damage)
		if before > members[id].hp: actor_damaged.emit(id, before - members[id].hp)
	else:
		var before: int = caravan_condition[id].hp
		caravan_condition[id].hp = maxi(0, caravan_condition[id].hp - damage)
		if before > caravan_condition[id].hp: actor_damaged.emit(id, before - caravan_condition[id].hp)
		if caravan_condition[id].hp == 0:
			caravan_condition[id].paused = true

func _release_enemy(identifier: StringName, dead: bool) -> void:
	var state: Dictionary = enemy_ai[identifier]
	caravan_condition[state.caravan].paused = caravan_condition[state.caravan].hp <= 0
	for contract in contracts.values():
		if contract.caravan == state.caravan and contract.status == &"active":
			contract.saw_dead = contract.saw_dead or dead
	adapter.release_threat(identifier)
	enemy_ai.erase(identifier)

func _follow_member(member: Dictionary, delta: float, combat_delta := -1.0) -> void:
	if not contracts.has(member.contract_id):
		return
	var contract: Dictionary = contracts[member.contract_id]
	var caravan = economy.caravans[contract.caravan]
	if enemy_ai.has(GOBLIN) and enemy_ai[GOBLIN].caravan == contract.caravan:
		if combat_delta != 0.0: _fight_member(member, GOBLIN, delta if combat_delta < 0.0 else combat_delta)
		return
	# Follow the road's actual corners, never the straight chord between
	# widely separated points on either side of the river or village walls.
	var own_remaining := _route_remaining(member.position, member.route, member.waypoint)
	var merchant_remaining := _route_remaining(caravan.position, caravan.route, caravan.waypoint)
	var allowance := maxf(0.0, own_remaining - merchant_remaining + 12.0)
	_walk_route(member, minf(delta, allowance / ESCORT_WALK), ESCORT_WALK)

func _fight_member(member: Dictionary, identifier: StringName, delta: float) -> void:
	var threat: Dictionary = adapter.snapshot_threat(identifier)
	if threat.is_empty() or threat.hp <= 0:
		return
	var weapon: Dictionary = Weapons.DATA[member.weapon]
	var offset: Vector2 = threat.position - member.position
	var desired: float = 120.0 if member.weapon == &"bow" else weapon.range * 0.78
	if member.windup > 0.0:
		member.windup = maxf(0.0, member.windup - delta)
		if member.windup <= 0.0:
			_resolve_member_attack(member, identifier)
		return
	if offset.length() > desired:
		var next: Vector2 = member.position.move_toward(threat.position, BATTLE_WALK * delta)
		if not _blocked(member.position, next):
			member.position = next
		member.facing = offset.normalized()
	elif member.cooldown <= 0.0:
		member.aim = offset.normalized()
		member.facing = member.aim
		member.cooldown = weapon.cooldown
		member.windup = weapon.windup
		member.attack_serial += 1
		if weapon.windup == 0.0:
			_resolve_member_attack(member, identifier)

func _resolve_member_attack(member: Dictionary, identifier: StringName) -> void:
	var weapon: Dictionary = Weapons.DATA[member.weapon]
	if member.weapon == &"bow":
		if missiles.size() < 16:
			missiles.append({"owner": member.id, "position": member.position, "direction": member.aim,
				"speed": weapon.speed, "range_left": weapon.range, "damage": weapon.damage})
		return
	var threat: Dictionary = adapter.snapshot_threat(identifier)
	if threat.is_empty() or threat.hp <= 0:
		return
	var offset: Vector2 = threat.position - member.position
	if offset.length() <= weapon.range and (offset.is_zero_approx() or offset.normalized().dot(member.aim) >= weapon.cone) \
		and not _blocked(member.position, threat.position):
		adapter.apply_road_damage(identifier, weapon.damage, member.position)

func _step_missiles(delta: float) -> void:
	for index in range(missiles.size() - 1, -1, -1):
		var missile: Dictionary = missiles[index]
		var step: float = minf(missile.range_left, missile.speed * delta)
		var next: Vector2 = missile.position + missile.direction * step
		var hit := false
		var threat: Dictionary = adapter.snapshot_threat(GOBLIN)
		if not threat.is_empty() and threat.hp > 0:
			var nearest := Geometry2D.get_closest_point_to_segment(threat.position, missile.position, next)
			if nearest.distance_to(threat.position) <= 10.0 and not _blocked(missile.position, nearest):
				adapter.apply_road_damage(GOBLIN, missile.damage, missile.position)
				hit = true
		if hit or _blocked(missile.position, next) or missile.range_left <= step:
			missiles.remove_at(index)
		else:
			missile.position = next
			missile.range_left -= step

func _blocked(from: Vector2, to: Vector2) -> bool:
	if adapter.has_method("terrain_blocked"):
		return adapter.terrain_blocked(from, to)
	return adapter.blocked(from, to) if adapter.has_method("blocked") else false

func _complete(contract: Dictionary) -> void:
	var caravan = economy.caravans[contract.caravan]
	if not contract.joined or _escort_hp(contract) <= 0 or caravan_condition[contract.caravan].hp <= 0 \
		or _escort_position(contract).distance_to(caravan.position) > ESCORT_REACH or contract.distance < 2000.0:
		_fail(contract, &"not_present")
		return
	if contract.settled:
		return
	var reward: int = contract.escrow
	contract.escrow = 0
	contract.settled = true
	contract.status = &"completed"
	contract.result = &"success"
	contract.finished = now
	if contract.escort == &"player":
		economy.trade.player[&"copper"] += reward
		player_trust += 1
		player_contract = 0
		contract.reported = true
		_journal("وصلت القافلة. استلمت %d نحاسًا من مال التاجر؛ الثقة +1." % reward)
	else:
		var member: Dictionary = members[contract.escort]
		member.copper += reward
		member.trust += 1
		member.completions += 1
		_return_member(member, contract)
	changed.emit()

func _fail(contract: Dictionary, reason: StringName) -> void:
	if contract.settled:
		return
	economy.caravans[contract.caravan].copper += contract.escrow
	contract.escrow = 0
	contract.settled = true
	contract.status = &"failed"
	contract.result = reason
	contract.finished = now
	if not contract.joined and economy.caravans[contract.caravan].position.distance_to(economy.MARKETS[contract.origin]) <= JOIN_REACH:
		contract.reported = true
	if contract.escort == &"player":
		player_contract = 0
		contract.reported = true
		_journal("انتهت المرافقة دون أجر؛ عاد الحجز إلى التاجر.")
	elif members.has(contract.escort):
		var member: Dictionary = members[contract.escort]
		if member.hp > 0:
			_return_member(member, contract)
		else:
			member.status = &"dead"
	changed.emit()

func _return_member(member: Dictionary, contract: Dictionary) -> void:
	member.status = &"returning"
	member.return_contract = contract.id
	member.contract_id = 0
	var road: PackedVector2Array = economy.caravan_route(&"oak", &"willow")
	var nearest := INF
	var index := 0
	var projection: Vector2 = member.position
	for part in range(road.size()-1):
		var point := Geometry2D.get_closest_point_to_segment(member.position, road[part], road[part+1])
		var distance: float = point.distance_to(member.position)
		if distance < nearest:
			nearest = distance
			index = part
			projection = point
	var path := PackedVector2Array([member.position, projection])
	for part in range(index,-1,-1): path.append(road[part])
	for point in _market_to_hall(): path.append(point)
	_set_route(member, path)

func _finish_return(member: Dictionary) -> void:
	if contracts.has(member.return_contract):
		var contract: Dictionary = contracts[member.return_contract]
		if not contract.reported:
			contract.reported = true
			_report("عاد %s: %s." % [member.title, "وصلت القافلة بسلام" if contract.status == &"completed" else "لم تكتمل المرافقة"])
			if contract.saw_dead:
				public_risk = {"hour": now, "alive": false, "seen": now, "position": Vector2(2436, 120)}
	member.return_contract = 0
	member.status = &"idle"
	changed.emit()

func _escort_position(contract: Dictionary) -> Vector2:
	if contract.escort == &"player":
		return _player_position
	return members[contract.escort].position if members.has(contract.escort) else Vector2(INF, INF)

func _escort_hp(contract: Dictionary) -> int:
	return _player_hp if contract.escort == &"player" else (members[contract.escort].hp if members.has(contract.escort) else 0)

func _set_route(member: Dictionary, path: PackedVector2Array) -> void:
	member.route = path
	member.waypoint = 0

func _walk_route(member: Dictionary, delta: float, speed := WALK) -> void:
	var remaining: float = speed * delta
	while remaining > 0.0 and member.waypoint < member.route.size():
		var point: Vector2 = member.route[member.waypoint]
		var offset: Vector2 = point - member.position
		var step: float = minf(remaining, offset.length())
		if not offset.is_zero_approx():
			member.facing = offset.normalized()
		member.position = member.position.move_toward(point, step)
		remaining -= step
		if step >= offset.length():
			member.waypoint += 1

func _route_remaining(position: Vector2, route: PackedVector2Array, waypoint: int) -> float:
	if waypoint >= route.size():
		return 0.0
	var distance := position.distance_to(route[waypoint])
	for index in range(waypoint, route.size() - 1):
		distance += route[index].distance_to(route[index + 1])
	return distance

func _hall_to_market(position: Vector2) -> PackedVector2Array:
	return PackedVector2Array([position, Vector2(position.x, 306), Vector2(354, 306), MARKET])

func _joining_route(position: Vector2, village: StringName) -> PackedVector2Array:
	var path := _hall_to_market(position)
	if village == &"willow":
		for point in economy.caravan_route(&"oak", &"willow"): path.append(point)
	return path

func _market_to_hall() -> PackedVector2Array:
	return PackedVector2Array([MARKET, Vector2(354, 306), Vector2(800, 306), HALL])

func board_entries() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for contract in contracts.values():
		# An NPC's distant outcome is not local knowledge until their report
		# physically returns. The player's own observed outcome is immediate.
		var status: StringName = contract.status
		if status in [&"completed", &"failed"] and not contract.reported:
			status = &"departed"
		rows.append({"id": contract.id, "caravan": contract.caravan, "title": economy.caravans[contract.caravan].title,
			"reward": contract.reward, "status": status, "due": contract.due, "escort": contract.escort,
			"reported": contract.reported, "destination": contract.destination, "risk": "كوبلن شوهد على الطريق",
			"departure": contract.due, "participant": contract.escort})
	return rows

func wallet_escrow_totals() -> Dictionary:
	var copper := 0
	for member in members.values():
		copper += member.copper
	for contract in contracts.values():
		copper += contract.escrow
	return {&"copper": copper}

func _journal(text: String) -> void:
	journal.append(text)
	while journal.size() > 32:
		journal.pop_front()
	notice.emit(text)

func _report(text: String) -> void:
	reports.append({"hour": now, "text": text})
	while reports.size() > 32:
		reports.pop_front()
	changed.emit()

func _trim() -> void:
	for id in contracts.keys():
		if contracts.size() <= HISTORY_LIMIT:
			return
		if contracts[id].settled and contracts[id].reported:
			contracts.erase(id)

func capture_save() -> Dictionary:
	return {"version": 1, "members": members.duplicate(true), "contracts": contracts.duplicate(true),
		"enemy_ai": enemy_ai.duplicate(true), "missiles": missiles.duplicate(true),
		"caravan_condition": caravan_condition.duplicate(true), "road_reports": road_reports.duplicate(true),
		"public_risk": public_risk.duplicate(true), "player_member": player_member, "player_trust": player_trust,
		"player_contract": player_contract, "journal": journal.duplicate(true), "reports": reports.duplicate(true),
		"now": now, "next_think": next_think, "next_contract_id": next_contract_id, "random_state": random_state,
		"risk_rolls": risk_rolls.duplicate(true), "threat_ready": threat_ready,
		"risk_opened": risk_opened,
		"pending_departures": economy.pending_departures.duplicate(true)}

func validate_save(data: Dictionary) -> Dictionary:
	# Pure plain-value validation: background writers never inspect live
	# models, load resources, traverse scene trees or mutate any module state.
	if data.is_empty():
		return {"ok": true, "error": "", "totals": {&"copper": 0}}
	if data.size() != STATE_FIELDS.size():
		return _invalid("GUILD_FIELDS")
	for key in STATE_FIELDS:
		if not data.has(key):
			return _invalid("GUILD_FIELD_MISSING")
	if data.version != 1 or not _number(data.now, 0, 10000000) or not _number(data.next_think, 0, 10000000) \
		or not _number(data.threat_ready, 0, 10000000) or not _number(data.risk_opened, -1, data.now) \
		or not _integer(data.next_contract_id, 1, 10000000) \
		or not _integer(data.random_state, 0, 0x7fffffff) or not data.player_member is bool \
		or not _integer(data.player_trust, 0, 1000000) or not _integer(data.player_contract, 0, 10000000):
		return _invalid("GUILD_SCALARS")
	if not data.members is Dictionary or data.members.size() != 3 or not data.contracts is Dictionary \
		or data.contracts.size() > HISTORY_LIMIT or not data.caravan_condition is Dictionary or data.caravan_condition.size() != 2 \
		or not data.enemy_ai is Dictionary or data.enemy_ai.size() > 1 or not data.missiles is Array or data.missiles.size() > 16 \
		or not data.pending_departures is Dictionary or data.pending_departures.size() > 2 \
		or not data.road_reports is Dictionary or data.road_reports.size() > 2 \
		or not data.public_risk is Dictionary or not data.risk_rolls is Dictionary or data.risk_rolls.size() > HISTORY_LIMIT \
		or not data.journal is Array or data.journal.size() > 32 or not data.reports is Array or data.reports.size() > 32:
		return _invalid("GUILD_COLLECTIONS")
	var copper := 0
	var trips := {}
	for id in MEMBER_IDS:
		if not data.members.has(id) or not data.members[id] is Dictionary:
			return _invalid("GUILD_MEMBER_MISSING")
		var member: Dictionary = data.members[id]
		for key in ["id", "title", "weapon", "position", "facing", "hp", "max_hp", "copper", "trust", "status", "stats",
			"contract_id", "route", "waypoint", "cooldown", "windup", "aim", "attack_serial", "completions", "return_contract"]:
			if not member.has(key):
				return _invalid("GUILD_MEMBER_FIELDS")
		if member.size() != 20 or member.id != id or member.title != PROFILES[id].title or member.weapon != PROFILES[id].weapon \
			or member.max_hp != PROFILES[id].hp or not _integer(member.hp, 0, member.max_hp) \
			or not _integer(member.copper, 0, 624) or not _integer(member.trust, 0, 1000000) \
			or not _point(member.position) or not _point(member.facing, false) or not _point(member.aim, false) \
			or member.status not in [&"idle", &"joining", &"waiting", &"escorting", &"returning", &"dead"] \
			or not member.route is PackedVector2Array or member.route.size() > 32 \
			or not _integer(member.waypoint, 0, member.route.size()) \
			or not _number(member.cooldown, 0, 2) or not _number(member.windup, 0, 1) \
			or not _integer(member.contract_id, 0, 10000000) or not _integer(member.return_contract, 0, 10000000) \
			or not _integer(member.attack_serial, 0, 10000000) or not _integer(member.completions, 0, 1000000):
			return _invalid("GUILD_MEMBER_VALUE")
		for point in member.route:
			if not _point(point):
				return _invalid("GUILD_MEMBER_ROUTE")
		if not member.stats is Dictionary or member.stats != {"strength": PROFILES[id].strength, "agility": PROFILES[id].agility, "endurance": PROFILES[id].endurance}:
			return _invalid("GUILD_STATS")
		copper += member.copper
	for id in data.contracts:
		var contract: Variant = data.contracts[id]
		if not _integer(id, 1, data.next_contract_id - 1) or not contract is Dictionary:
			return _invalid("GUILD_CONTRACT_ID")
		for key in ["id", "caravan", "journey", "origin", "destination", "offered", "due", "status", "escort", "reward", "escrow",
			"custody", "joined", "distance", "last_caravan_distance", "away_seconds", "settled", "reported", "player_rejected",
			"finished", "result", "saw_dead"]:
			if not contract.has(key):
				return _invalid("GUILD_CONTRACT_FIELDS")
		if contract.size() != 22 or contract.id != id or contract.caravan not in CARAVAN_IDS or contract.custody != contract.caravan \
			or contract.origin not in [&"oak", &"willow"] or contract.destination not in [&"oak", &"willow"] or contract.origin == contract.destination or not _integer(contract.journey, 1, 1000000) \
			or contract.escort not in [&"", &"player", &"mazen", &"rima", &"tarek"] \
			or not _integer(contract.reward, 2, 6) or not _integer(contract.escrow, 0, 6) \
			or not _number(contract.offered, 0, data.now) or not _number(contract.due, contract.offered, 10000000) \
			or not _number(contract.distance, 0, 10000000) or not _number(contract.last_caravan_distance, 0, 100000000) \
			or not _number(contract.away_seconds, 0, 100000) or not _number(contract.finished, -1, data.now) \
			or not contract.joined is bool or not contract.settled is bool or not contract.reported is bool \
			or not contract.player_rejected is bool or not contract.saw_dead is bool \
			or contract.status not in [&"offered", &"accepted", &"active", &"completed", &"failed"] \
			or contract.result not in [&"", &"success", &"abandoned", &"dead", &"not_joined", &"not_present"]:
			return _invalid("GUILD_CONTRACT_VALUE")
		if contract.settled != (contract.status in [&"completed", &"failed"]) \
			or contract.escrow != (0 if contract.settled else contract.reward):
			return _invalid("GUILD_SETTLEMENT")
		if (contract.status == &"offered" and (contract.escort != &"" or contract.joined)) \
			or (contract.status == &"accepted" and (contract.escort == &"" or contract.joined)) \
			or (contract.status == &"active" and (contract.escort == &"" or not contract.joined)) \
			or (contract.status == &"completed" and (not contract.joined or contract.result != &"success")) \
			or (contract.status == &"failed" and contract.result in [&"", &"success"]):
			return _invalid("GUILD_CONTRACT_TRANSITION")
		var trip := "%s:%d" % [contract.caravan, contract.journey]
		if trips.has(trip):
			return _invalid("GUILD_DUPLICATE_JOURNEY")
		trips[trip] = true
		copper += contract.escrow
	for id in MEMBER_IDS:
		var member: Dictionary = data.members[id]
		if member.contract_id != 0:
			if not data.contracts.has(member.contract_id) or data.contracts[member.contract_id].escort != id \
				or (member.status != &"dead" and data.contracts[member.contract_id].status not in [&"accepted", &"active"]):
				return _invalid("GUILD_MEMBER_CONTRACT")
		elif member.status in [&"joining", &"waiting", &"escorting"]:
			return _invalid("GUILD_MEMBER_CONTRACT_MISSING")
		if member.return_contract != 0 and (not data.contracts.has(member.return_contract) \
			or data.contracts[member.return_contract].escort != id or not data.contracts[member.return_contract].settled):
			return _invalid("GUILD_RETURN_CONTRACT")
	if data.player_contract != 0 and (not data.player_member or not data.contracts.has(data.player_contract) \
		or data.contracts[data.player_contract].escort != &"player" \
		or data.contracts[data.player_contract].status not in [&"accepted", &"active"]):
		return _invalid("GUILD_PLAYER_CONTRACT")
	for id in CARAVAN_IDS:
		if not data.caravan_condition.has(id):
			return _invalid("GUILD_CARAVAN")
		var condition: Variant = data.caravan_condition[id]
		if not condition is Dictionary or condition.size() != 6:
			return _invalid("GUILD_CARAVAN_FIELDS")
		for key in ["hp", "max_hp", "paused", "departure_hour", "journey", "origin"]:
			if not condition.has(key):
				return _invalid("GUILD_CARAVAN_FIELDS")
		if condition.max_hp != 6 or not _integer(condition.hp, 0, 6) or not condition.paused is bool \
			or not _number(condition.departure_hour, 0, data.now) or not _integer(condition.journey, 0, 1000000) \
			or condition.origin not in [&"oak", &"willow"] or (condition.hp == 0 and not condition.paused):
			return _invalid("GUILD_CARAVAN_VALUE")
	for id in data.pending_departures:
		var pending: Variant = data.pending_departures[id]
		if id not in CARAVAN_IDS or not pending is Dictionary or pending.size() != 2 \
			or not pending.has("target") or not pending.has("due") or pending.target not in [&"oak", &"willow"] \
			or not _number(pending.due, 0, 10000000):
			return _invalid("GUILD_DEPARTURE")
		var matched := false
		for contract in data.contracts.values():
			if contract.caravan == id and contract.due == pending.due \
				and contract.status in [&"offered", &"accepted", &"failed"]:
				matched = true
		if not matched:
			return _invalid("GUILD_DEPARTURE_CONTRACT")
	for item in data.journal:
		if not item is String or item.length() > 500:
			return _invalid("GUILD_JOURNAL")
	for report in data.reports:
		if not report is Dictionary or report.size() != 2 or not report.has("hour") or not report.has("text") \
			or not _number(report.hour, 0, data.now) or not report.text is String or report.text.length() > 500:
			return _invalid("GUILD_REPORT")
	for id in data.road_reports:
		if id not in CARAVAN_IDS or not _risk_report(data.road_reports[id], data.now) or data.road_reports[id].size() != 3:
			return _invalid("GUILD_ROAD_REPORT")
	if not data.public_risk.is_empty():
		if data.public_risk.size() != 4 or not data.public_risk.has("seen") or not _number(data.public_risk.seen, 0, data.now) \
			or not _risk_report(data.public_risk, data.now):
			return _invalid("GUILD_PUBLIC_RISK")
	for token in data.risk_rolls:
		if not token is String or token.length() > 40 or not data.risk_rolls[token] is bool:
			return _invalid("GUILD_ROLL")
	for id in data.enemy_ai:
		var state: Variant = data.enemy_ai[id]
		if id != GOBLIN or not state is Dictionary or state.size() != 8:
			return _invalid("GUILD_ENEMY")
		for key in ["owner", "caravan", "position", "home", "cooldown", "windup", "aim", "target"]:
			if not state.has(key):
				return _invalid("GUILD_ENEMY_FIELDS")
		if not _integer(state.owner, 1, 0x7fffffff) or state.caravan not in CARAVAN_IDS \
			or not _point(state.position) or state.home != Vector2(2436, 120) or not _point(state.aim, false) \
			or not _number(state.cooldown, 0, 2) or not _number(state.windup, 0, 1) \
			or state.target not in [&"player", &"basil", &"nadia", &"mazen", &"rima", &"tarek"]:
			return _invalid("GUILD_ENEMY_VALUE")
	for missile in data.missiles:
		if not missile is Dictionary or missile.size() != 6:
			return _invalid("GUILD_MISSILE")
		for key in ["owner", "position", "direction", "speed", "range_left", "damage"]:
			if not missile.has(key):
				return _invalid("GUILD_MISSILE_FIELDS")
		if missile.owner != &"rima" or missile.speed != 340.0 or missile.damage != 2 \
			or not _point(missile.position) or not _point(missile.direction, false) \
			or not _number(missile.range_left, 0, 254):
			return _invalid("GUILD_MISSILE_VALUE")
	return {"ok": true, "error": "", "totals": {&"copper": copper}}

func apply_save(data: Dictionary) -> Dictionary:
	var checked := validate_save(data)
	if not checked.ok:
		return checked
	if data.is_empty():
		_initialize(economy.now)
		economy.pending_departures.clear()
		return {"ok": true, "error": ""}
	for key in STATE_FIELDS:
		if key not in ["version", "pending_departures"]:
			set(key, data[key].duplicate(true) if data[key] is Dictionary or data[key] is Array else data[key])
	economy.pending_departures = data.pending_departures.duplicate(true)
	for id in enemy_ai:
		var current: Dictionary = adapter.snapshot_threat(id)
		if not current.is_empty() and current.hp > 0:
			if not adapter.claim_threat(id, enemy_ai[id].owner):
				return _invalid("GUILD_ENEMY_CLAIM")
			adapter.sync_road_state(id, enemy_ai[id])
	return {"ok": true, "error": ""}

func _risk_report(value: Variant, hour: float) -> bool:
	return value is Dictionary and value.has("hour") and value.has("alive") and value.has("position") \
		and _number(value.hour, 0, hour) and value.alive is bool and _point(value.position)

func _number(value: Variant, minimum: float, maximum: float) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and value >= minimum and value <= maximum

func _integer(value: Variant, minimum: int, maximum: int) -> bool:
	return value is int and value >= minimum and value <= maximum

func _point(value: Variant, bounds := true) -> bool:
	return value is Vector2 and value.is_finite() and (value.length_squared() <= 1.001 if not bounds else \
		(value.x >= 0 and value.x <= 3072 and value.y >= -576 and value.y <= 1152))

func _invalid(reason: String) -> Dictionary:
	return {"ok": false, "error": reason, "totals": {}}
