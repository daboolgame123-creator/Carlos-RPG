extends RefCounted

const Combat = preload("res://combat.gd")
const Cave = preload("res://cave_interior.gd")
const RESPAWN_HOURS := 12.0
const PLAYER_CLEARANCE := 400.0
const CORPSE_CLEARANCE := 80.0
const MAX_GENERATION := 100000
const GOODS := [&"gel", &"hide", &"iron_ore"]
var state: Dictionary = {}
var combat: Node
var can_respawn: Callable
# Explicit read-only owner playtest, never part of canonical saved rules.
var cave_playtest:=false

func configure(model: Node, hour: float, guard: Callable) -> void:
	combat = model
	can_respawn = guard
	combat.lifecycle = self
	initialize(hour)

func initialize(hour: float) -> void:
	state = {"version": 1, "lives": {}, "created": _bag(), "discarded": _bag()}
	for threat in combat.threats:
		state.lives[threat.id] = {"generation": 0, "died_at": hour if threat.hp == 0 else -1.0,
			"due": hour + RESPAWN_HOURS if threat.hp == 0 else -1.0}
	for threat in combat.extra_threats:
		threat.hp = 0
		threat.loot = false
		state.lives[threat.id] = {"generation": -1, "died_at": -1.0, "due": hour}
	combat.progression.enable_lifecycle(combat.all_threats())

func on_death(threat: Dictionary, hour: float) -> void:
	var life: Dictionary = state.lives[threat.id]
	if life.generation >= 0 and life.died_at < 0.0:
		life.died_at = hour
		life.due = -1.0 if threat.id == Cave.GUARDIAN_ID else hour + RESPAWN_HOURS

func advance(hour: float, player_position: Vector2) -> void:
	for threat in combat.all_threats():
		var life: Dictionary = state.lives[threat.id]
		if threat.hp > 0:
			continue
		if life.generation >= 0 and life.died_at < 0.0:
			on_death(threat, hour)
		# A guardian is a finite encounter: first life uses the ordinary
		# accounted spawn, but death permanently retains its corpse/custody.
		if threat.id == Cave.GUARDIAN_ID and life.generation >= 0: continue
		var home: Vector2 = combat._west_wolf_home if threat.id == Combat.WestLayout.WOLF else threat.home
		if hour < life.due or life.generation >= MAX_GENERATION \
			or player_position.distance_to(home) < PLAYER_CLEARANCE \
			or player_position.distance_to(threat.position) < CORPSE_CLEARANCE \
			or combat.road_claims.has(threat.id) or (can_respawn.is_valid() and not can_respawn.call(threat.id)):
			continue
		_respawn(threat,life)

func _respawn(threat: Dictionary,life: Dictionary) -> void:
	var item: StringName = Combat.SPECIES[threat.kind].loot
	if life.generation >= 0 and threat.loot:
		state.discarded[item] += 1
	life.generation += 1
	life.died_at = -1.0
	life.due = -1.0
	state.created[item] += 1
	combat.respawn_threat(threat, life.generation)

# Invoke only after a successful portal entry in an explicitly unsavable
# test session. Use the same accounting and generation/XP custody as
# ordinary renewal. No teleporting, healing or duplication of living mobs.
func respawn_cave_playtest(arrival: Vector2) -> int:
	if not cave_playtest or arrival!=Cave.ARRIVAL: return 0
	var count:=0
	for threat in combat.all_threats():
		if threat.region!=Cave.REGION_ID or threat.hp>0: continue
		var life: Dictionary=state.lives[threat.id]
		if life.generation>=MAX_GENERATION or arrival.distance_to(threat.home)<CORPSE_CLEARANCE or combat.road_claims.has(threat.id) or (can_respawn.is_valid() and not can_respawn.call(threat.id)): continue
		_respawn(threat,life)
		count+=1
	return count

func can_test_respawn(threat: Dictionary,region: StringName,position: Vector2) -> bool:
	if threat.region!=region or threat.hp>0: return false
	var life: Dictionary=state.lives[threat.id]
	return life.generation<MAX_GENERATION and position.distance_to(threat.home)>=36.0 and not combat.road_claims.has(threat.id) and (not can_respawn.is_valid() or can_respawn.call(threat.id))

func test_respawn_region(region: StringName,position: Vector2) -> int:
	var count:=0
	for threat in combat.all_threats():
		if not can_test_respawn(threat,region,position): continue
		var life: Dictionary=state.lives[threat.id]
		if threat.id==Cave.GUARDIAN_ID and life.generation>=0 and not cave_playtest: continue
		_respawn(threat,life)
		count+=1
	return count

func spawned(id: StringName) -> bool:
	return state.lives[id].generation >= 0

static func _bag() -> Dictionary:
	return {&"gel": 0, &"hide": 0, &"iron_ore": 0}

static func validate(data: Variant, core: Array, extra: Array, hour: float, cave_playtest:=false) -> bool:
	if not data is Dictionary or data.size() != 7 or data.get("version") != 1 \
		or not data.get("lives") is Dictionary or data.lives.size() != core.size() + extra.size() \
		or typeof(data.get("speed")) != TYPE_INT or data.speed not in [1, 2, 4] or not data.get("enemy_shots") is Array or data.enemy_shots.size() > 32:
		return false
	for field in ["created", "discarded"]:
		if not data.get(field) is Dictionary or data[field].size() != GOODS.size(): return false
		for item in GOODS:
			if not _int(data[field].get(item), 0, 1000000): return false
	var created := _bag()
	var expired_limit := _bag()
	for threat in core + extra:
		var life: Variant = data.lives.get(threat.id)
		var is_extra: bool = threat in extra
		var max_generation := 0 if threat.id == Cave.GUARDIAN_ID and not cave_playtest else MAX_GENERATION
		if not life is Dictionary or life.size() != 3 or not _int(life.get("generation"), -1 if is_extra else 0, max_generation): return false
		var generation: int = life.generation
		for field in ["died_at", "due"]:
			if typeof(life.get(field)) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(life[field])): return false
		if generation < 0:
			if threat.hp != 0 or threat.loot or life.died_at != -1.0 or life.due < 7.7 or life.due > hour + 0.001: return false
		elif threat.hp == 0:
			var expected_due: float = -1.0 if threat.id == Cave.GUARDIAN_ID else life.died_at + RESPAWN_HOURS
			if life.died_at < 7.7 or life.died_at > hour + 0.001 or not is_equal_approx(life.due, expected_due): return false
		elif life.died_at != -1.0 or life.due != -1.0:
			return false
		var item: StringName = Combat.SPECIES[threat.kind].loot
		created[item] += generation + 1 if is_extra else generation
		expired_limit[item] += maxi(0, generation)
	for item in GOODS:
		if data.created[item] != created[item] or data.discarded[item] > expired_limit[item]: return false
	for shot in data.enemy_shots:
		if not shot is Dictionary or shot.size() != 6 or not data.lives.has(shot.get("owner")) \
			or shot.owner not in [&"archer_ridge", Cave.ARCHER_ID, Cave.DEEP_ARCHER_ID] or not _int(shot.get("generation"), 0, data.lives[shot.owner].generation) \
			or not shot.get("position") is Vector2 or not shot.position.is_finite() \
			or not shot.get("direction") is Vector2 or not shot.direction.is_finite() or absf(shot.direction.length() - 1.0) > 0.001 \
			or typeof(shot.get("range_left")) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(shot.range_left)) \
			or shot.range_left <= 0 or shot.range_left > 230.001 or not _int(shot.get("damage"), 1, 2 if shot.owner in [Cave.ARCHER_ID,Cave.DEEP_ARCHER_ID] else 1): return false
	return true

static func _int(value: Variant, minimum: int, maximum: int) -> bool:
	return typeof(value) == TYPE_INT and value >= minimum and value <= maximum
