extends RefCounted

const Exploration = preload("res://exploration_ledger.gd")
const Journey = preload("res://journey_state.gd")
const HeroKit = preload("res://hero_kit.gd")
const AdventureBag = preload("res://adventure_bag.gd")
const Codec = preload("res://save_codec.gd")
const Economy = preload("res://economy.gd")
const EconomicRecovery = preload("res://economic_recovery.gd")
const Trade = preload("res://market.gd")
const Resident = preload("res://resident.gd")
const Combat = preload("res://combat.gd")
const Projectile = preload("res://projectile.gd")
const Weapons = preload("res://weapons.gd")
const LocalNews = preload("res://local_news.gd")
const Progression = preload("res://progression.gd")
const Armory = preload("res://armory.gd")
const Lifecycle = preload("res://monster_lifecycle.gd")
const Recovery = preload("res://recovery.gd")
const Dodge = preload("res://player_dodge.gd")
const Guard = preload("res://player_guard.gd")
const Special = preload("res://player_special.gd")
const Resources = preload("res://combat_resources.gd")
const SwordCombo = preload("res://sword_combo.gd")
const Mount = preload("res://mount.gd")
const TerrainResume = preload("res://terrain_resume.gd")
const CaveInterior = preload("res://cave_interior.gd")
const PEOPLE := [&"salma", &"adel", &"hazem", &"rashid", &"layla", &"faris", &"suhail", &"maryam"]
const VILLAGES := [&"oak", &"willow"]
const ACTIVITY := [&"idle", &"mine", &"farm", &"chop", &"bake", &"smith", &"trade", &"hungry"]
const ECONOMY_FIELDS := ["people", "sites", "ledger", "produced", "consumed", "completed", "paid_wages", "meals",
	"player_job", "player_hunger", "_last_player_need", "now", "_next_think", "_player_position", "_initial", "_sequence",
	"_caravans_enabled", "_next_prices", "player_tool_uses", "orders", "manual_maintenance", "orders_completed",
	"maintenance_completed", "_next_order_id", "_recovery_enabled"]
const CARAVAN_FIELDS := ["id", "title", "position", "inventory", "copper", "food", "hunger", "last_need", "village",
	"destination", "traveling", "arrival_pending", "route", "waypoint", "quotes", "costs", "last_plan", "next_decision",
	"journeys", "sales", "purchases", "profit", "distance_traveled"]
const POSE_FIELDS := ["position", "velocity", "facing", "moving", "running", "stride", "swing", "attack_facing", "flash", "max_hp", "hp", "home"]
const EFFECT_FIELDS := ["time_left", "_weapon", "_facing", "_attack", "_direction", "_tell", "_duration", "_reach"]
const THREAT_FIELDS := ["id", "region", "kind", "home", "position", "hp", "cooldown", "windup", "aim", "lunge", "step_clock", "engaged", "loot"]
const SHOT_FIELDS := ["position", "direction", "speed", "range_left", "damage", "finished"]
const ROOT_FIELDS := ["format", "rules", "clock", "player", "trade", "residents", "economy", "caravans", "combat", "news", "world", "extensions"]
const ORDER_FIELDS := ["id", "worker", "profession", "buyer", "placed", "state", "custody", "inventory", "cash", "wage",
	"processing_fee", "material_value", "batch_cost", "inputs", "outputs", "manual", "supplied_tool", "delivered"]

# Prepared once on the main thread from trusted project resources. validate()
# subsequently uses only these immutable plain values and the supplied state.
var _routes: Dictionary = {}
var _professions: Dictionary = {}
var _initial: Dictionary = {}
var _world_initial: Dictionary = {}
var _threat_templates: Array = []
var _extra_templates: Array = []
var _bounds: Array[Rect2] = []
var _region_ids: Array[StringName] = []
const RegionStream = preload("res://region_stream.gd")
const P8SliceLandmark = preload("res://world/p8c_slice_landmark.gd")
var _places: Array = []
var _module_models: Dictionary = {}
# Runtime-only validator setting, enabled exclusively in a non-writing
# cave playtest session. Ordinary saves still reject repeated guardians.
var cave_playtest:=false
const WorldDefinition = preload("res://world/world_definition.gd")
var _world: WorldDefinition
var _dormant_economy := {}
var _rest_points := Journey.POINTS
var _starting_rest := &"oak"

func _init(world: WorldDefinition = null) -> void:
	_world = world
	if world != null:
		_rest_points = world.rest_points
		_starting_rest = world.starting_rest
	var models := {}
	for id in PEOPLE:
		var model := Resident.new()
		model.configure(load("res://residents/%s.tres" % id))
		_routes[id] = model.definition.route.duplicate()
		models[id] = model
	var economy := Economy.new()
	economy.configure(Trade.new(), models, 7.7, true, true)
	_initial = economy._initial.duplicate(true)
	_world_initial = _initial.duplicate(true)
	for id in PEOPLE:
		_professions[id] = economy.people[id].profession
	if _world != null:
		# Keep the accounting baselines for player goods. There are no live
		# residents, jobs or caravans in this world until they are authored.
		_dormant_economy = _economy_record(economy, models)
	var combat := Combat.new(_world != null, null if _world == null else _world.region(_world.entry_region))
	for threat in combat.threats:
		_threat_templates.append(_fields(threat, THREAT_FIELDS))
	for threat in combat.extra_threats:
		_extra_templates.append(_fields(threat, THREAT_FIELDS))
	for item in combat.loot_reserve():
		_world_initial[item] += combat.loot_reserve()[item]
	combat.free()
	for model in models.values():
		model.free()
	if _world != null:
		for region in _world.regions: _register_region(region)
		return
	for path in RegionStream.REGION_PATHS:
		_register_region(load(path))
	_region_ids.append(CaveInterior.REGION_ID)
	_places.append(CaveInterior.REGION_ID)
	_places.append(CaveInterior.INSCRIPTION_ID)
	_places.append(CaveInterior.SECRET_ID)
	_places.append(Exploration.QUIET_ID)
	_places.append(P8SliceLandmark.RUINS_ID)
	_places.append(P8SliceLandmark.POOL_ID)
	_places.append(Combat.WestLayout.TALLY)

func _register_region(region: Resource) -> void:
	_bounds.append(region.bounds)
	_region_ids.append(region.id)
	_places.append(region.id)
	for place in region.places:
		_places.append(place.id)

func configure_modules(modules: Dictionary) -> void:
	_module_models = modules.duplicate()

func _economy_record(economy, models: Dictionary) -> Dictionary:
	var residents := {}
	for id in PEOPLE:
		var resident = models[id]
		residents[id] = {"position": resident.position, "waypoint": resident._waypoint,
			"delivery_route": resident.delivery_route.duplicate(), "delivery_waypoint": resident._delivery_waypoint,
			"activity": resident.activity}
	var caravans := {}
	for id in economy.caravans:
		caravans[id] = _fields(economy.caravans[id], CARAVAN_FIELDS)
	return {"residents": residents, "economy": _fields(economy, ECONOMY_FIELDS), "caravans": caravans}

func capture(game: Node) -> Dictionary:
	var local_economy := _economy_record(game.economy, game.residents)
	var combat := {"weapon_id": game.combat.weapon_id, "attack_cooldown": game.combat._attack_cooldown,
		"pending_weapon": game.combat._pending_weapon, "pending_direction": game.combat._pending_direction,
		"pending_time": game.combat._pending_time, "effect": _fields(game.combat._effect, EFFECT_FIELDS),
		"shots": [], "threats": []}
	for shot in game.combat._shots:
		var data:=_fields(shot,SHOT_FIELDS)
		if shot.piercing: data.pierced_id=shot.pierced_id
		if shot.third: data.third=true
		if shot.art_terrain != null: data.launch_height=shot.launch_height
		combat.shots.append(data)
	for threat in game.combat.threats:
		var saved := _fields(threat, THREAT_FIELDS)
		saved.pose = {}
		if is_instance_valid(threat.actor):
			saved.position = threat.actor.position
			saved.hp = threat.actor.hp
			saved.pose = _fields(threat.actor, POSE_FIELDS)
			saved.pose.warning = {"time": threat.actor._warn_time, "duration": threat.actor._warn_duration,
				"aim": threat.actor._warn_aim, "loot_visible": threat.actor.loot_visible}
		combat.threats.append(saved)
	var extensions := {}
	if game.hero_kit.enabled:
		extensions[&"hero_kit"]=game.hero_kit.state.duplicate(true)
		extensions[&"journey"]=game.journey.state.duplicate(true)
		extensions[&"exploration"]=game.exploration.capture(game.clock.hours)
	if game.adventure_bag.content(): extensions[&"adventure_bag"] = game.adventure_bag.capture()
	if game.combat.arcana_enabled: extensions[&"arcana"]=game.combat.capture_arcana()
	if not game.combat.balance.states.is_empty(): extensions[&"impact_balance"]=game.combat.balance.states.duplicate(true)
	extensions[&"recovery"] = game.recovery.state.duplicate()
	# Idle dodge is omitted: every older snapshot keeps its exact shape.
	if game.dodge.state.cooldown > 0.0: extensions[&"dodge"] = game.dodge.state.duplicate()
	# Held physical input is never written as a timed action. Old guard
	# extensions are validated on read and retired without refunding stamina.
	if game.combat.special.state.cooldown>0.0: extensions[&"special"]=game.combat.special.state.duplicate()
	if game.combat.momentum.enabled:
		extensions[&"momentum"]=game.combat.momentum.capture()
		if game.combat.ability.family!=&"" and game.combat.ability.family==game.combat.pending_ability_family():
			extensions[&"ability_commitment"]=game.combat.ability.capture()
	var bow_cycle: Dictionary=game.combat.bow_cycle.capture()
	if not bow_cycle.is_empty(): extensions[&"bow_cycle"]=bow_cycle
	if not game.combat.resources.full(): extensions[&"combat_resources"]=game.combat.resources.state.duplicate()
	if game.combat.sword_combo.active(): extensions[&"sword_combo"]=game.combat.sword_combo.capture()
	var poise: Dictionary=game.combat.goblin_poise.capture()
	if not poise.is_empty(): extensions[&"goblin_poise"]=poise
	if not game.combat.hammer_stuns.is_empty(): extensions[&"hammer_stuns"]=game.combat.hammer_stuns.duplicate()
	if not game.combat.spear_bleeds.is_empty(): extensions[&"spear_bleeds"]=game.combat.spear_bleeds.duplicate()
	if not game.combat.ranged_alerts.is_empty(): extensions[&"ranged_alerts"]=game.combat.ranged_alerts.duplicate()
	if not game.combat.pursuit_memory.is_empty(): extensions[&"pursuit_memory"]=game.combat.pursuit_memory.duplicate(true)
	if _world == null:
		extensions[&"mount"] = game.mount.state.duplicate()
		if game.mount.state.mounted: extensions[&"mount"].position = game.player.position
	extensions[&"progression"] = game.progression.state.duplicate(true)
	extensions[&"armory"] = game.armory.state.duplicate(true)
	var recurrent: Dictionary = game.lifecycle.state.duplicate(true)
	recurrent.speed = game.clock.rate
	recurrent.enemy_shots = game.combat.enemy_shots.duplicate(true)
	recurrent.extra = []
	for threat in game.combat.extra_threats:
		recurrent.extra.append(_capture_threat(threat))
	extensions[&"lifecycle"] = recurrent
	var modules: Variant = game.get("persistence_modules")
	if modules is Dictionary:
		for name in modules:
			if name in [&"guild", &"economic_recovery", &"village_livelihood"] and modules[name].has_method("capture_save"):
				extensions[name] = modules[name].capture_save()
	var world_record := {"genesis": game._world_genesis.duplicate(true), "discovered": game.discovered.duplicate(),
		"selected_resource": game.selected_resource, "market_village": game.market_village, "current_region": game.current_region}
	if _world != null:
		world_record["id"] = _world.id
		if game._rest_fees > 0: world_record["rest_fees"] = game._rest_fees
	return {"format": 1, "rules": Codec.SOUL_RULES if game.hero_kit.enabled else Codec.LEGACY_RULES, "clock": {"hours": game.clock.hours, "economy_elapsed": game._economy_elapsed},
		"player": _fields(game.player, POSE_FIELDS), "trade": _fields(game.trade, ["player", "used_gel", "villages", "sources"]),
		"residents": local_economy.residents, "economy": local_economy.economy, "caravans": local_economy.caravans,
		"combat": combat, "news": {"entries": game.news.entries.duplicate(true), "seen": game.news._seen.duplicate(true)},
		"world": world_record,
		"extensions": extensions}

func validate(state: Dictionary) -> Dictionary:
	var plain := Codec.check_plain(state)
	if not plain.ok:
		return plain
	if not _shape(state, ROOT_FIELDS) or state.format != 1 or state.rules not in [Codec.LEGACY_RULES, Codec.SOUL_RULES]:
		return _bad("SNAPSHOT_VERSION_OR_ROOT_INVALID")
	var world_fields := ["genesis", "discovered", "selected_resource", "market_village", "current_region"]
	if _world != null: world_fields.append("id")
	var optional_world_fields := ["rest_fees"] if _world != null else []
	if not _shape(state.world, world_fields, optional_world_fields):
		return _bad("SNAPSHOT_WORLD_ID_INVALID" if _world != null or (state.world is Dictionary and state.world.has("id")) else "SNAPSHOT_WORLD_INVALID")
	if _world != null and (state.world.id != _world.id or state.rules != Codec.SOUL_RULES):
		return _bad("SNAPSHOT_WORLD_ID_INVALID")
	var fees: Variant = state.world.get("rest_fees", 0)
	if not _integer(fees):
		return _bad("SNAPSHOT_WORLD_INVALID")
	var modern: bool = state.rules == Codec.SOUL_RULES
	if not _shape(state.clock, ["hours", "economy_elapsed"]) or not _num(state.clock.hours, 7.7, 10000000.0) \
		or not _num(state.clock.economy_elapsed, 0.0, 0.25):
		return _bad("SNAPSHOT_CLOCK_INVALID")
	var hour: float = state.clock.hours
	if not _combat_valid(state.combat):
		return _bad("SNAPSHOT_COMBAT_INVALID")
	if not preload("res://hammer_action.gd").valid_finish(state.combat):
		return _bad("SNAPSHOT_HAMMER_FINISH_INVALID")
	if not preload("res://dagger_action.gd").valid_combo(state.combat):
		return _bad("SNAPSHOT_DAGGER_COMBO_INVALID")
	if not preload("res://spear_action.gd").valid_finish(state.combat):
		return _bad("SNAPSHOT_SPEAR_FINISH_INVALID")
	if not state.extensions is Dictionary:
		return _bad("SNAPSHOT_EXTENSION_INVALID")
	if modern and (not state.extensions.has(&"hero_kit") or not state.extensions.has(&"journey") \
		or not state.extensions.has(&"progression") or not state.extensions.has(&"lifecycle")):
		return _bad("SNAPSHOT_SOUL_EXTENSIONS_MISSING")
	if state.extensions.has(&"hero_kit") and not HeroKit.valid(state.extensions[&"hero_kit"], not modern):
		return _bad("SNAPSHOT_HERO_KIT_INVALID")
	var hero: Dictionary = state.extensions.get(&"hero_kit",{})
	if state.extensions.has(&"exploration"):
		var bounds := _bounds.duplicate()
		if _world == null: bounds.append(CaveInterior.BOUNDS)
		if hero.is_empty() or not Exploration.valid(state.extensions[&"exploration"],hour,bounds): return _bad("SNAPSHOT_EXPLORATION_INVALID")
	if state.extensions.has(&"journey"):
		var itinerary: Variant = state.extensions[&"journey"]
		if hero.is_empty() or not Journey.valid(itinerary, modern, _rest_points, _starting_rest) or (not itinerary.drop.is_empty() and not _player_area(itinerary.drop.point)):
			return _bad("SNAPSHOT_JOURNEY_INVALID")
		if itinerary.sources.has(&"guardian") and not hero.merits.has(&"guardian"): return _bad("SNAPSHOT_ESSENCE_SOURCE_INVALID")
		var bag: Variant=state.extensions.get(&"adventure_bag",{})
		if itinerary.sources.has(&"spring_pearl") and (not bag is Dictionary or not AdventureBag.valid(bag, not modern) or not bag.finds.has(&"spring_pearl")): return _bad("SNAPSHOT_ESSENCE_SOURCE_INVALID")
		if not modern and itinerary.spent > 0 and not hero.owned.has(&"pendant"): return _bad("SNAPSHOT_ESSENCE_SPEND_INVALID")
	var attrs: Variant = state.extensions.get(&"progression",{})
	# Resources are validated before full progression; fail closed on
	# malformed inputs without indexing an unvalidated Variant.
	var raw_attrs: Variant = attrs.get("attributes",{}) if attrs is Dictionary else {}
	var known_attrs := {}
	if raw_attrs is Dictionary and raw_attrs.get(&"endurance",0) is int:
		known_attrs[&"endurance"] = clampi(raw_attrs.get(&"endurance",0),0,5)
	var caps := Vector2(100, 100)
	if not hero.is_empty():
		caps = HeroKit.caps(hero, known_attrs) if modern else HeroKit.legacy_caps(hero, known_attrs)
	if state.extensions.has(&"adventure_bag") and not AdventureBag.valid(state.extensions[&"adventure_bag"], not modern):
		return _bad("SNAPSHOT_ADVENTURE_BAG_INVALID")
	if state.extensions.has(&"recovery") and not Recovery.validate(state.extensions[&"recovery"]):
		return _bad("SNAPSHOT_RECOVERY_INVALID")
	if state.extensions.has(&"dodge") and not Dodge.validate(state.extensions[&"dodge"]):
		return _bad("SNAPSHOT_DODGE_INVALID")
	if state.extensions.has(&"guard") and not Guard.validate(state.extensions[&"guard"]):
		return _bad("SNAPSHOT_GUARD_INVALID")
	if state.extensions.has(&"special") and not Special.validate(state.extensions[&"special"]):
		return _bad("SNAPSHOT_SPECIAL_INVALID")
	if state.extensions.has(&"momentum") and not Combat.Momentum.valid(state.extensions[&"momentum"]):
		return _bad("SNAPSHOT_MOMENTUM_INVALID")
	if state.extensions.has(&"bow_cycle") and not Combat.BowCycle.valid(state.extensions[&"bow_cycle"]):
		return _bad("SNAPSHOT_BOW_CYCLE_INVALID")
	var bow_slots: int=state.extensions.get(&"bow_cycle",{}).get("remaining",Combat.BowCycle.CAPACITY)
	if state.combat.pending_weapon==&"bow":
		var effect: Dictionary=state.combat.effect
		var third:=Combat.BowCycle.third_effect(effect._attack,effect._duration,effect._tell)
		if bow_slots==0 or third!=(bow_slots==1): return _bad("SNAPSHOT_BOW_COMMITMENT_INVALID")
		if third and (state.combat.weapon_id!=&"bow" or state.combat.pending_time<=0.0 or state.combat.pending_time>effect._tell+0.000001 or effect._tell<=Combat.BowCycle.EXTRA_DRAW or effect._tell>0.30+0.000001 or effect.time_left<=0.0): return _bad("SNAPSHOT_BOW_THIRD_DRAW_INVALID")
	if state.extensions.has(&"combat_resources") and not Resources.validate(state.extensions[&"combat_resources"],caps):
		return _bad("SNAPSHOT_COMBAT_RESOURCES_INVALID")
	if state.extensions.has(&"sword_combo"):
		var combo: Variant=state.extensions[&"sword_combo"]
		if not SwordCombo.validate(combo) or combo.move not in [1,2,3,SwordCombo.FOCUS]:
			return _bad("SNAPSHOT_SWORD_COMBO_INVALID")
		if state.combat.weapon_id!=&"sword" or state.combat.pending_weapon!=&"" or state.combat.effect.time_left>0.0 or absf(state.combat.attack_cooldown-(SwordCombo.duration(combo.move,combo.period)-combo.elapsed))>0.00001:
			return _bad("SNAPSHOT_SWORD_COMBO_CLOCK_INVALID")
		if combo.move==SwordCombo.FOCUS:
			var shared: Dictionary=state.extensions.get(&"special",{})
			if shared.is_empty() or shared.remaining!=0.0 or absf(shared.cooldown-(Special.COOLDOWN-combo.elapsed))>0.00001:
				return _bad("SNAPSHOT_SWORD_FOCUS_CLOCK_INVALID")
	if state.extensions.has(&"ability_commitment"):
		var armed: StringName=&""
		var action: Dictionary=state.extensions.get(&"special",{})
		var combo: Dictionary=state.extensions.get(&"sword_combo",{})
		if not combo.is_empty() and combo.move==SwordCombo.FOCUS and combo.elapsed<SwordCombo.contact_time(combo.move,combo.period):
			armed=&"sword"
		elif not action.is_empty() and action.remaining>0.0:
			armed=action.family
		var funded: bool=state.extensions.get(&"momentum",{}).get("points",0)==Combat.Momentum.MAX_POINTS
		if not Combat.Ability.valid(state.extensions[&"ability_commitment"],armed,funded):
			return _bad("SNAPSHOT_ABILITY_COMMITMENT_INVALID")
	var growth: Variant = state.extensions.get(&"progression", {})
	var has_lifecycle: bool = state.extensions.has(&"lifecycle")
	var lifecycle: Variant = state.extensions.get(&"lifecycle", {})
	var all_threats: Array = state.combat.threats.duplicate()
	if has_lifecycle:
		if not lifecycle is Dictionary or not lifecycle.get("extra") is Array:
			return _bad("SNAPSHOT_LIFECYCLE_INVALID")
		# Only known historical exact ordered rosters (2, 3, 4, 6, 9, 10, 12 extras)
		# and the current roster are accepted. Validate before appending.
		var counts := [2,3,4,6,9,10,12,_extra_templates.size()] if _world == null else [_extra_templates.size()]
		if lifecycle.extra.size() not in counts: return _bad("SNAPSHOT_LIFECYCLE_INVALID")
		var templates := _extra_templates.slice(0,lifecycle.extra.size())
		if not _threats_valid(lifecycle.extra, templates) \
			or not Lifecycle.validate(lifecycle, state.combat.threats, lifecycle.extra, hour,cave_playtest):
			return _bad("SNAPSHOT_LIFECYCLE_INVALID")
		for shot in lifecycle.enemy_shots:
			if shot.owner in [CaveInterior.ARCHER_ID,CaveInterior.DEEP_ARCHER_ID]:
				if not CaveInterior.contains(shot.position): return _bad("SNAPSHOT_ENEMY_SHOT_INVALID")
			elif not _inside(shot.position): return _bad("SNAPSHOT_ENEMY_SHOT_INVALID")
		all_threats.append_array(lifecycle.extra)
	if state.extensions.has(&"arcana"):
		if not Combat.valid_arcana(state.extensions[&"arcana"],all_threats):
			return _bad("SNAPSHOT_ARCANA_INVALID")
		if not state.extensions[&"arcana"].cast.is_empty() and (not state.player is Dictionary or not state.player.get("hp") is int or state.player.hp<=0 or state.combat.pending_weapon!=&"" or state.extensions.get(&"special",{}).get("remaining",0.0)>0.0 or state.extensions.has(&"ability_commitment") or state.extensions.has(&"sword_combo")):
			return _bad("SNAPSHOT_CAST_CONTEXT_INVALID")
	if state.extensions.has(&"impact_balance") and not Combat.Balance.valid(state.extensions[&"impact_balance"],all_threats,state.player.get("hp",0) if state.player is Dictionary else 0):
		return _bad("SNAPSHOT_IMPACT_BALANCE_INVALID")
	if state.extensions.has(&"goblin_poise") and not preload("res://goblin_poise.gd").valid(state.extensions[&"goblin_poise"],all_threats):
		return _bad("SNAPSHOT_GOBLIN_POISE_INVALID")
	if state.extensions.has(&"hammer_stuns") and not preload("res://hammer_action.gd").valid_stuns(state.extensions[&"hammer_stuns"],all_threats):
		return _bad("SNAPSHOT_HAMMER_STUN_INVALID")
	if state.extensions.has(&"ranged_alerts"):
		var guild_alert_data: Variant=state.extensions.get(&"guild",{})
		if not guild_alert_data is Dictionary or not guild_alert_data.get("enemy_ai",{}) is Dictionary: return _bad("SNAPSHOT_RANGED_ALERTS_INVALID")
		if not Combat.valid_ranged_alerts(state.extensions[&"ranged_alerts"],all_threats,guild_alert_data.get("enemy_ai",{})): return _bad("SNAPSHOT_RANGED_ALERTS_INVALID")
	if state.extensions.has(&"pursuit_memory"):
		var guild_memory_data: Variant=state.extensions.get(&"guild",{})
		if not guild_memory_data is Dictionary or not guild_memory_data.get("enemy_ai",{}) is Dictionary: return _bad("SNAPSHOT_PURSUIT_MEMORY_INVALID")
		var projected: Rect2 = Rect2() if _world == null else _world.region(_world.entry_region).bounds
		if not Combat.valid_pursuit_memory(state.extensions[&"pursuit_memory"],all_threats,guild_memory_data.get("enemy_ai",{}),state.extensions.get(&"ranged_alerts",{}),projected): return _bad("SNAPSHOT_PURSUIT_MEMORY_INVALID")
	if state.extensions.has(&"spear_bleeds"):
		if not preload("res://spear_action.gd").valid_bleeds(state.extensions[&"spear_bleeds"],all_threats):
			return _bad("SNAPSHOT_SPEAR_BLEED_INVALID")
		var guild_data: Variant=state.extensions.get(&"guild",{})
		if guild_data is Dictionary and guild_data.get("enemy_ai",{}) is Dictionary:
			for id in state.extensions[&"spear_bleeds"]:
				if guild_data.get("enemy_ai",{}).has(id): return _bad("SNAPSHOT_SPEAR_BLEED_CLAIMED")
	var soul_level := 0
	if modern:
		var journey: Dictionary = state.extensions[&"journey"]
		if not _souls_match(journey, growth, lifecycle, all_threats, hero):
			return _bad("SNAPSHOT_SOUL_LEDGER_INVALID")
		soul_level = journey.start_level + journey.purchases
	if state.extensions.has(&"progression") and (not state.combat is Dictionary or not state.combat.get("threats") is Array \
		or not Progression.validate(growth, all_threats, HeroKit.reward_xp(hero), int(hero.get("intellect",0)), soul_level)):
		return _bad("SNAPSHOT_PROGRESSION_INVALID")
	if has_lifecycle:
		if growth.get("version") != 3: return _bad("SNAPSHOT_LIFECYCLE_PROGRESSION_INVALID")
		var archived_limit := 0
		for threat in all_threats:
			var life: Dictionary = lifecycle.lives[threat.id]
			if growth.encounters[threat.id].cycle != life.generation: return _bad("SNAPSHOT_CYCLE_INVALID")
			archived_limit += maxi(0, life.generation) * Combat.SPECIES[threat.kind].hp
		if Progression._sum(growth.archived_damage) > archived_limit: return _bad("SNAPSHOT_ARCHIVED_DAMAGE_INVALID")
	elif growth.get("version") == 3:
		return _bad("SNAPSHOT_LIFECYCLE_MISSING")
	if state.extensions.has(&"armory"):
		var ownership: Variant = state.extensions[&"armory"]
		if not Armory.validate(ownership) or not state.extensions.has(&"progression") or growth.version not in [2, 3] \
			or Armory.family_of(ownership.equipped) != state.combat.weapon_id \
			or (state.combat.pending_weapon != &"" and state.combat.pending_weapon != state.combat.weapon_id):
			return _bad("SNAPSHOT_ARMORY_INVALID")
	elif state.combat.weapon_id not in Weapons.LEGACY_IDS or (not growth.is_empty() and growth.version != 1):
		return _bad("SNAPSHOT_ARMORY_MISSING")
	var health: int = 8 + growth.attributes[&"vitality"] * 2 if state.extensions.has(&"progression") else 8
	var arrow_profile: Dictionary=Progression.profile_for(growth,&"bow") if state.extensions.has(&"progression") else Weapons.DATA[&"bow"]
	for shot in state.combat.shots:
		if shot.has("pierced_id") and shot.pierced_id!=&"":
			var known:=false
			for threat in all_threats:
				if threat.id==shot.pierced_id: known=true; break
			if not known: return _bad("SNAPSHOT_PROJECTILE_PIERCE_TARGET_INVALID")
		var focused: bool=shot.speed==Projectile.FOCUSED_SPEED
		var max_damage: int=arrow_profile.damage+(Special.DATA[&"bow"].bonus if focused else (Combat.BowCycle.BONUS if shot.get("third",false) else 0))
		if shot.damage>max_damage:
			return _bad("SNAPSHOT_PROJECTILE_DAMAGE_INVALID")
		if focused and shot.range_left>arrow_profile.range+Special.DATA[&"bow"].reach_bonus+0.001:
			return _bad("SNAPSHOT_PROJECTILE_RANGE_INVALID")
	if not _pose(state.player, health) or not _player_area(state.player.position):
		return _bad("SNAPSHOT_PLAYER_INVALID")
	for shot in state.combat.shots:
		if not Combat.same_space(state.player.position,shot.position): return _bad("SNAPSHOT_SHOT_SPACE_INVALID")
	if has_lifecycle:
		for shot in lifecycle.enemy_shots:
			if not Combat.same_space(state.player.position,shot.position): return _bad("SNAPSHOT_ENEMY_SHOT_SPACE_INVALID")
	if state.extensions.has(&"mount"):
		var mount: Variant = state.extensions[&"mount"]
		if _world != null or not Mount.validate(mount, state.player.position, state.player.hp) or not _inside(mount.position):
			return _bad("SNAPSHOT_MOUNT_INVALID")
		if mount.mounted and (state.combat.pending_weapon != &"" or state.combat.attack_cooldown > 0.0 \
			or not state.combat.shots.is_empty()):
			return _bad("SNAPSHOT_MOUNT_COMBAT_INVALID")
	if not _trade_valid(state.trade, hour):
		return _bad("SNAPSHOT_TRADE_INVALID")
	if _world == null:
		if not _shape(state.economy, ECONOMY_FIELDS) or not _economy_valid(state.economy, state.residents, hour, state.extensions.has(&"economic_recovery"),state.extensions.get(&"village_livelihood",{})):
			return _bad("SNAPSHOT_ECONOMY_INVALID")
	elif {"economy": state.economy, "residents": state.residents, "caravans": state.caravans} != _dormant_economy:
		return _bad("SNAPSHOT_ECONOMY_INVALID")
	if state.extensions.has(&"dodge") and state.extensions[&"dodge"].remaining > 0.0:
		if state.player.hp <= 0 or state.extensions.get(&"mount",{}).get("mounted",false) or not state.economy.player_job.is_empty() or state.combat.pending_weapon != &"":
			return _bad("SNAPSHOT_DODGE_CONTEXT_INVALID")
		var motion: Dictionary=state.extensions[&"dodge"]
		if motion.version==Dodge.STEP_VERSION and (state.combat.weapon_id!=&"dagger" or not state.player.facing.is_equal_approx(motion.facing)):
			return _bad("SNAPSHOT_SIDESTEP_CONTEXT_INVALID")
	if state.extensions.has(&"guard") and state.extensions[&"guard"].remaining>0.0:
		if state.player.hp<=0 or state.combat.weapon_id!=&"sword" or state.combat.pending_weapon!=&"" or state.combat.attack_cooldown>0.0 or state.extensions.get(&"mount",{}).get("mounted",false) or not state.economy.player_job.is_empty() or state.extensions.get(&"dodge",{}).get("remaining",0.0)>0.0:
			return _bad("SNAPSHOT_GUARD_CONTEXT_INVALID")
	if state.extensions.has(&"special") and state.extensions[&"special"].remaining>0.0:
		if state.player.hp<=0 or state.combat.weapon_id!=state.extensions[&"special"].family or state.combat.pending_weapon!=&"" or state.combat.attack_cooldown>0.0 or state.extensions.get(&"mount",{}).get("mounted",false) or not state.economy.player_job.is_empty() or state.extensions.get(&"dodge",{}).get("remaining",0.0)>0.0 or state.extensions.get(&"guard",{}).get("remaining",0.0)>0.0:
			return _bad("SNAPSHOT_SPECIAL_CONTEXT_INVALID")
	if state.extensions.has(&"sword_combo"):
		if state.player.hp<=0 or state.extensions.get(&"mount",{}).get("mounted",false) or state.extensions.get(&"dodge",{}).get("remaining",0.0)>0.0 or state.extensions.get(&"guard",{}).get("remaining",0.0)>0.0 or state.extensions.get(&"special",{}).get("remaining",0.0)>0.0:
			return _bad("SNAPSHOT_SWORD_COMBO_CONTEXT_INVALID")
		if state.extensions[&"sword_combo"].move==SwordCombo.FOCUS and not state.economy.player_job.is_empty():
			return _bad("SNAPSHOT_SWORD_FOCUS_CONTEXT_INVALID")
	if state.extensions.has(&"mount") and state.extensions[&"mount"].mounted and not state.economy.player_job.is_empty():
		return _bad("SNAPSHOT_MOUNT_WORK_INVALID")
	if state.extensions.has(&"economic_recovery"):
		var economic: Variant = state.extensions[&"economic_recovery"]
		if not economic is Dictionary or not _module_models.has(&"economic_recovery") \
			or not _module_models[&"economic_recovery"].validate_save(economic).ok:
			return _bad("SNAPSHOT_ECONOMIC_RECOVERY_INVALID")
	if _world == null and not _caravans_valid(state.caravans, state.economy.now, state.extensions.get(&"economic_recovery", {})):
		return _bad("SNAPSHOT_CARAVAN_INVALID")
	if not _news_valid(state.news, state.economy._sequence, hour):
		return _bad("SNAPSHOT_NEWS_INVALID")
	if state.world.genesis != _world_initial or not state.world.discovered is Array \
		or state.world.discovered.size() > _places.size() or state.world.selected_resource not in Trade.RESOURCES \
		or state.world.market_village not in VILLAGES or state.world.current_region not in _region_ids:
		return _bad("SNAPSHOT_WORLD_INVALID")
	if _world != null and not _world.region(state.world.current_region).bounds.has_point(state.player.position):
		return _bad("SNAPSHOT_WORLD_POSITION_INVALID")
	var seen := {}
	for place in state.world.discovered:
		if place not in _places or seen.has(place):
			return _bad("SNAPSHOT_DISCOVERY_INVALID")
		seen[place] = true
	if state.extensions.get(&"adventure_bag", {}).get("finds", {}).has(&"traveler_rubbing") and not seen.has(CaveInterior.INSCRIPTION_ID):
		return _bad("SNAPSHOT_INSCRIPTION_CUSTODY_INVALID")
	var has_river_votive: bool = state.extensions.get(&"adventure_bag", {}).get("finds", {}).has(&"river_votive")
	if has_river_votive != seen.has(P8SliceLandmark.POOL_ID) \
		or (has_river_votive and (hero.is_empty() or not state.extensions.has(&"arcana"))) \
		or (seen.has(P8SliceLandmark.RUINS_ID) and hero.is_empty()):
		return _bad("SNAPSHOT_RIVER_DISCOVERY_INVALID")
	var has_west_tally: bool = state.extensions.get(&"adventure_bag", {}).get("finds", {}).has(Combat.WestLayout.TALLY)
	if has_west_tally != seen.has(Combat.WestLayout.TALLY) or (has_west_tally and hero.is_empty()):
		return _bad("SNAPSHOT_WEST_DISCOVERY_INVALID")
	if hero.get("merits",{}).has(&"inscription") and not seen.has(CaveInterior.INSCRIPTION_ID): return _bad("SNAPSHOT_HERO_MERIT_INVALID")
	if hero.get("merits",{}).has(&"wind_cache") and not seen.has(&"wind_cache"): return _bad("SNAPSHOT_HERO_MERIT_INVALID")
	if hero.get("merits",{}).has(&"guardian"):
		var guardian_claimed := false
		for threat in all_threats:
			if threat.id == CaveInterior.GUARDIAN_ID and threat.hp == 0 and not threat.loot: guardian_claimed = true
		if not guardian_claimed: return _bad("SNAPSHOT_HERO_MERIT_INVALID")
	var secret_known := seen.has(CaveInterior.SECRET_ID)
	if _world == null and CaveInterior.secret_position(state.player.position) and not secret_known:
		return _bad("SNAPSHOT_SECRET_POSITION_INVALID")
	if secret_known and (not state.extensions.has(&"armory") or state.extensions[&"armory"].version < 4):
		return _bad("SNAPSHOT_SECRET_DISCOVERY_INVALID")
	if state.extensions.has(&"armory") and state.extensions[&"armory"].version >= 4 \
		and state.extensions[&"armory"].owners[Armory.SECRET_DAGGER] != Armory.CAVE_OWNER and not secret_known:
		return _bad("SNAPSHOT_SECRET_CUSTODY_INVALID")
	var wind_known:=seen.has(&"wind_cache")
	if wind_known and (not seen.has(&"wind") or not state.extensions.has(&"armory") or state.extensions[&"armory"].version<5):
		return _bad("SNAPSHOT_WIND_DISCOVERY_INVALID")
	if state.extensions.has(&"armory") and state.extensions[&"armory"].version>=5 and state.extensions[&"armory"].owners[Armory.WIND_SPEAR]!=Armory.WIND_OWNER and not wind_known:
		return _bad("SNAPSHOT_WIND_CUSTODY_INVALID")
	if not state.extensions is Dictionary:
		return _bad("SNAPSHOT_EXTENSION_INVALID")
	var extra := {}
	for name in state.extensions:
		if name in [&"exploration", &"journey", &"hero_kit", &"adventure_bag", &"progression", &"armory", &"lifecycle", &"recovery", &"mount", &"dodge", &"guard", &"special", &"combat_resources", &"sword_combo", &"goblin_poise", &"hammer_stuns", &"spear_bleeds", &"momentum", &"ranged_alerts", &"bow_cycle", &"pursuit_memory", &"impact_balance", &"ability_commitment", &"arcana"]:
			continue
		if name not in [&"guild", &"economic_recovery", &"village_livelihood"] or not _module_models.has(name) or not state.extensions[name] is Dictionary:
			return _bad("SNAPSHOT_EXTENSION_UNSUPPORTED")
		var checked: Variant = _module_models[name].validate_save(state.extensions[name])
		if not checked is Dictionary or not checked.get("ok", false):
			return _bad("SNAPSHOT_EXTENSION_INVALID")
		if not state.extensions[name].is_empty() and not _num(state.extensions[name].get("now", -1), state.economy.now - 0.1, state.clock.hours + 0.001):
			return _bad("SNAPSHOT_EXTENSION_CLOCK_INVALID")
		var totals: Variant = checked.get("totals", {})
		if not _bag(totals, true, false):
			return _bad("SNAPSHOT_EXTENSION_TOTALS_INVALID")
		_add(extra, totals)
	var actual := _explained(state)
	_add(actual, extra)
	if fees > 0: actual[&"copper"] += fees
	if has_lifecycle:
		for threat in lifecycle.extra:
			if threat.loot: actual[Combat.SPECIES[threat.kind].loot] += 1
		for item in Lifecycle.GOODS:
			actual[item] += lifecycle.discarded[item] - lifecycle.created[item]
	if actual != _world_initial:
		return _bad("SNAPSHOT_CONSERVATION_INVALID")
	return {"ok": true, "error": ""}

static func _souls_match(journey: Dictionary, growth: Variant, lifecycle: Dictionary, threats: Array, hero: Dictionary) -> bool:
	if not growth is Dictionary or not Progression._int(growth.get("total_xp"), 1000000000): return false
	if journey.legacy_bonus > HeroKit.reward_xp(hero): return false
	var origin := Progression.track(growth.total_xp + journey.legacy_bonus)
	if origin.level != journey.start_level or origin.xp != journey.credit_xp or origin.needed != journey.credit_needed:
		return false
	var archived_limit := 0
	var known := {}
	for threat in threats:
		var id: StringName = threat.id
		var generation: int = lifecycle.lives[id].generation
		known[id] = threat
		archived_limit += maxi(0, generation) * Journey.SOULS[threat.kind]
		if not journey.kills.has(id): continue
		var entry: Dictionary = journey.kills[id]
		var max_hp: int = Combat.SPECIES[threat.kind].hp
		if entry.generation != generation or entry.damage > max_hp - threat.hp: return false
		var expected := Journey.share(threat.kind, entry.damage, max_hp) if threat.hp == 0 else -1
		if entry.amount != expected: return false
	if journey.archived_souls > archived_limit: return false
	for id in journey.kills:
		if not known.has(id): return false
	for source in journey.legacy_pending:
		if not Journey.SOURCE_THREATS.has(source) or journey.sources.has(source): return false
		var id: StringName = Journey.SOURCE_THREATS[source]
		if not known.has(id) or not Journey._int(journey.legacy_pending[source], 0, lifecycle.lives[id].generation):
			return false
		if journey.legacy_pending[source] == lifecycle.lives[id].generation \
			and (known[id].hp != 0 or not known[id].loot or journey.kills.has(id)): return false
	return true

static func _migrate_souls(source: Dictionary) -> Dictionary:
	var state := source.duplicate(true)
	state.rules = Codec.SOUL_RULES
	var extensions: Dictionary = state.extensions
	var hero: Dictionary = extensions.get(&"hero_kit", HeroKit.initial())
	var bonus := HeroKit.reward_xp(hero)
	var growth: Dictionary = extensions[&"progression"]
	var track := Progression.track(growth.total_xp + bonus)
	var threats: Array = state.combat.threats.duplicate()
	threats.append_array(extensions.lifecycle.extra)
	extensions[&"journey"] = Journey.migrate(extensions.get(&"journey", Journey.legacy_initial()),
		track, bonus, growth, threats, extensions.lifecycle.lives)
	HeroKit.strip_retired(hero)
	extensions[&"hero_kit"] = hero
	if extensions.has(&"adventure_bag"):
		for id in HeroKit.RETIRED_SLOTS: extensions.adventure_bag.favorites.erase(id)
		if extensions.adventure_bag.favorites.is_empty() and extensions.adventure_bag.finds.is_empty():
			extensions.erase(&"adventure_bag")
	if extensions.has(&"combat_resources"):
		var resources := Resources.new()
		resources.state = Resources.upgrade_save(extensions[&"combat_resources"])
		resources.set_caps(HeroKit.caps(hero, growth.attributes))
		if resources.full(): extensions.erase(&"combat_resources")
		else: extensions[&"combat_resources"] = resources.state
	return state

func apply_validated(game: Node, state: Dictionary) -> Dictionary:
	var checked := validate(state)
	if not checked.ok:
		return checked
	# The exact legacy signature is the migration discriminator. Validate before
	# copying; never mutate the caller's save or create a new encounter/reward.
	for threat in state.combat.threats:
		if CaveInterior.legacy_goblin(threat):
			state = _relocate_cave_goblin(state)
			checked = validate(state)
			if not checked.ok: return checked
			break
	if state.extensions.has(&"lifecycle") and state.extensions[&"lifecycle"].extra.size() < _extra_templates.size():
		state = _expand_cave_roster(state)
		checked = validate(state)
		if not checked.ok: return checked
	if state.extensions.has(&"armory") and state.extensions[&"armory"].version in [1,2,3,4]:
		state = _upgrade_cave_rewards(state)
		checked = validate(state)
		if not checked.ok: return checked
	# New authored water may cover a previously legal saved position.
	# This is a main-thread resume transformation, not save validation.
	# It runs only after semantic validation and before scene mutation.
	var recovered: Dictionary=TerrainResume.recover(state,game.stream.definitions,game.art_terrain)
	if not recovered.ok: return _bad(recovered.error)
	if recovered.moves>0:
		state=recovered.state
		checked=validate(state)
		if not checked.ok: return checked
	if state.rules == Codec.LEGACY_RULES and (game.hero_kit.enabled or state.extensions.has(&"hero_kit")):
		if not state.extensions.has(&"progression") or not state.extensions.has(&"lifecycle"):
			return _bad("SNAPSHOT_SOUL_LEGACY_UNSUPPORTED")
		state = _migrate_souls(state)
		checked = validate(state)
		if not checked.ok: return checked
	var target_modules: Variant = game.get("persistence_modules")
	if not target_modules is Dictionary:
		target_modules = {}
	for name in state.extensions:
		if name in [&"exploration", &"journey", &"hero_kit", &"adventure_bag", &"progression", &"armory", &"lifecycle", &"recovery", &"mount", &"dodge", &"guard", &"special", &"combat_resources", &"sword_combo", &"goblin_poise", &"hammer_stuns", &"spear_bleeds", &"momentum", &"ranged_alerts", &"bow_cycle", &"pursuit_memory", &"impact_balance", &"ability_commitment", &"arcana"]:
			continue
		if not target_modules.has(name):
			return _bad("SNAPSHOT_TARGET_MODULE_MISSING")
	for name in target_modules:
		if name not in [&"guild", &"economic_recovery", &"village_livelihood"] or not target_modules[name].has_method("apply_save"):
			return _bad("SNAPSHOT_TARGET_MODULE_INVALID")
	# The caller constructs a paused replacement scene. All validation above
	# finishes before any mutation; the currently played scene is untouched.
	for resident in game.residents.values():
		resident.unbind()
	for actor in game._caravan_views.values():
		actor.get_parent().remove_child(actor)
		actor.queue_free()
	game._caravan_views.clear()
	for id in Combat.REGION_IDS:
		game.combat.set_region_active(id, false)
	if game.art_terrain != null:
		game.combat.set_region_active(game.art_terrain.region_id, false)
	game.combat._clear_attacks()
	game.combat.enemy_shots.clear()
	_restore(game.trade, state.trade)
	_restore(game.economy, state.economy)
	game.economy._configured = true
	game.economy.trade = game.trade
	game.economy.residents = game.residents
	game.combat.inventory = game.trade.player
	game.clock.hours = state.clock.hours
	game._economy_elapsed = state.clock.economy_elapsed
	_restore(game.player, state.player)
	game.recovery.state = Recovery.upgrade_save(state.extensions.get(&"recovery", Recovery.new().state))
	game.dodge.state = Dodge.upgrade_save(state.extensions.get(&"dodge",Dodge.idle()))
	game._dodge_pending=false
	game.player.show_dodge(game.dodge.active(),game.dodge.state.direction if game.dodge.sidestepping() else Vector2.ZERO)
	game.combat.guard.reset()
	game.combat.special.state=state.extensions.get(&"special",Special.idle()).duplicate()
	game.combat.momentum.restore(state.extensions.get(&"momentum",{}),game.momentum_default)
	game.combat.ability.reserve(state.extensions.get(&"ability_commitment",{}).get("family",&""))
	game.combat.bow_cycle.restore(state.extensions.get(&"bow_cycle",{}))
	game.combat.resources.state=Resources.upgrade_save(state.extensions.get(&"combat_resources",Resources.initial()))
	game.combat.sword_combo.restore(state.extensions.get(&"sword_combo",SwordCombo.idle()))
	game.combat.discard_spear_buffer()
	game.combat.discard_dagger_buffer()
	game.combat.restore_arcana(state.extensions.get(&"arcana",{}))
	game.combat.balance.states=state.extensions.get(&"impact_balance",{}).duplicate(true)
	game.combat.goblin_poise.states=state.extensions.get(&"goblin_poise",{}).duplicate(true)
	game.combat.hammer_stuns=state.extensions.get(&"hammer_stuns",{}).duplicate()
	game.combat.spear_bleeds=state.extensions.get(&"spear_bleeds",{}).duplicate()
	game.combat.ranged_alerts=state.extensions.get(&"ranged_alerts",{}).duplicate()
	game.combat.pursuit_memory.clear()
	game._sprint_exhausted=false
	game._special_pending=false
	game._guard_pending=false
	game.player.show_sword_guard(game.combat.guard.active(),game.combat.guard.state.direction)
	game.mount.state = Mount.upgrade_save(state.extensions.get(&"mount", Mount.new().state))
	game.mount._reset_path()
	if is_instance_valid(game.player.damage_numbers): game.player.damage_numbers.entries.clear()
	for id in PEOPLE:
		var resident = game.residents[id]
		var data: Dictionary = state.residents[id]
		resident.position = data.position
		resident._waypoint = data.waypoint
		resident.delivery_route = data.delivery_route.duplicate()
		resident._delivery_waypoint = data.delivery_waypoint
		resident.activity = data.activity
	for id in state.caravans:
		_restore(game.economy.caravans[id], state.caravans[id])
	game.combat.weapon_id = state.combat.weapon_id
	game.combat._attack_cooldown = state.combat.attack_cooldown
	game.combat._pending_weapon = state.combat.pending_weapon
	game.combat._pending_direction = state.combat.pending_direction
	game.combat._pending_time = state.combat.pending_time
	_restore(game.combat._effect, state.combat.effect)
	for index in state.combat.threats.size():
		var data: Dictionary = state.combat.threats[index]
		game.combat.threats[index].clear()
		for field in THREAT_FIELDS:
			game.combat.threats[index][field] = data[field]
		game.combat.threats[index].actor = null
	if state.extensions.has(&"progression"):
		game.progression.state = Progression.upgrade_save(state.extensions[&"progression"])
	else:
		game.progression.initialize(game.combat.threats)
	if state.extensions.has(&"armory"):
		game.armory.state = state.extensions[&"armory"].duplicate(true)
	else:
		game.armory.attach_legacy(state.combat.weapon_id)
	game.combat.sync_special_view()
	game.combat.sync_combat_presentation(game.dodge.progress())
	if state.extensions.has(&"lifecycle"):
		var recurrent: Dictionary = state.extensions[&"lifecycle"]
		game.lifecycle.state = _fields(recurrent, ["version", "lives", "created", "discarded"])
		game.clock.rate = recurrent.speed
		game.combat.enemy_shots.assign(recurrent.enemy_shots.duplicate(true))
		for index in recurrent.extra.size():
			var threat: Dictionary = game.combat.extra_threats[index]
			threat.clear()
			threat.merge(_fields(recurrent.extra[index], THREAT_FIELDS))
			threat.actor = null
	else:
		game.lifecycle.initialize(state.clock.hours)
		game.clock.rate = 1
	var exploration: Dictionary = state.extensions.get(&"exploration",{})
	game.exploration.cells=exploration.get("cells",{}).duplicate()
	game.exploration.horse_energy=exploration.get("horse_energy",100.0)
	if not exploration.is_empty() or game.hero_kit.enabled: game.atlas._map.show_cells(game.exploration.cells)
	game.journey.state = state.extensions.get(&"journey",Journey.initial()).duplicate(true)
	game._sync_essence_marker()
	game.hero_kit.enabled = game.hero_kit.enabled or state.extensions.has(&"hero_kit")
	game.hero_kit.state = state.extensions.get(&"hero_kit",HeroKit.initial()).duplicate(true)
	game._sync_hero_caps()
	if state.extensions.has(&"hero_kit") and not state.extensions.has(&"combat_resources"): game.combat.resources.reset()
	game.adventure_bag.state = state.extensions.get(&"adventure_bag", AdventureBag.initial()).duplicate(true)
	game.news.entries = state.news.entries.duplicate(true)
	game.news._seen = state.news.seen.duplicate(true)
	game._world_genesis = state.world.genesis.duplicate(true)
	game.discovered.assign(state.world.discovered)
	game.selected_resource = state.world.selected_resource
	game.market_village = state.world.market_village
	game._rest_fees = state.world.get("rest_fees", 0)
	game.current_region = state.world.current_region
	game._player_was_working = not game.economy.player_job.is_empty()
	game._interact_pending = false
	game._attack_pending = false
	game._attack_direction = Vector2.ZERO
	game._aim.clear()
	game._pad.suspend()
	game._close_pad_quick()
	# Scene callbacks may reset old actor state while unloading. The old actors
	# have already been removed, and restored models are bound only afterwards.
	var region: Resource = game.stream.region_at(game.player.position)
	var pose_regions: Array[StringName]=[]
	var saved_threats: Array=state.combat.threats.duplicate()
	if state.extensions.has(&"lifecycle"): saved_threats.append_array(state.extensions[&"lifecycle"].extra)
	for data in saved_threats:
		if data.pose.is_empty(): continue
		var physical:=Combat.position_region(data.region,data.position,_projected_bounds(data.region))
		if physical not in pose_regions: pose_regions.append(physical)
	if not game.stream.restore_saved_regions(region.id,pose_regions):
		return _bad("SNAPSHOT_REGION_RESTORE_FAILED")
	for resident in game.residents.values():
		if game.stream.loaded.has(resident.definition.region):
			resident.bind(game._actors)
	for id in Combat.REGION_IDS:
		if game.stream.loaded.has(id):
			game.combat.set_region_active(id, true)
	if game.art_terrain != null and game.stream.loaded.has(game.art_terrain.region_id):
		game.combat.set_region_active(game.art_terrain.region_id, true)
	for data in state.combat.shots:
		var shot := Projectile.new()
		_restore(shot, data)
		shot.piercing=data.has("pierced_id")
		if data.has("launch_height"):
			shot.art_terrain = game.art_terrain
		game.combat.add_child(shot)
		shot.reset_physics_interpolation()
		game.combat._shots.append(shot)
	for name in target_modules:
		# Missing B-era guild data explicitly means a zero-asset initial module.
		# Apply belongs to the replacement world. The validator may be bound
		# to a different, still running session and must never mutate that one.
		var applied: Variant = target_modules[name].apply_save(state.extensions.get(name, {}))
		if not applied is Dictionary or not applied.get("ok", false):
			return _bad("SNAPSHOT_EXTENSION_APPLY_FAILED")
	# Optional combat owners may synchronize a restored claim. Restore the
	# captured presentation timers afterwards so loading advances no frame.
	var presentations: Array = state.combat.threats.duplicate()
	if state.extensions.has(&"lifecycle"): presentations.append_array(state.extensions[&"lifecycle"].extra)
	for index in presentations.size():
		var actor: Variant = game.combat.all_threats()[index].actor
		var data: Dictionary = presentations[index]
		# A newly claimed enemy can have a pending AI intent which has not yet
		# synchronized to the core at this frame boundary. Preserve that exact
		# separation until the next normal tick, while keeping the claim itself.
		for field in THREAT_FIELDS:
			game.combat.all_threats()[index][field] = data[field]
		if is_instance_valid(actor) and not data.pose.is_empty():
			for field in POSE_FIELDS:
				actor.set(field, data.pose[field])
			actor.show_warning(data.pose.warning.time, data.pose.warning.duration, data.pose.warning.aim)
			# show_warning skips a zero-to-zero update. A saved corpse can still
			# retain the original tell duration/aim; loading must preserve them too.
			actor._warn_time = data.pose.warning.time
			actor._warn_duration = data.pose.warning.duration
			actor._warn_aim = data.pose.warning.aim
			actor.show_pursuit(data)
			actor.show_guard((data.kind == &"armored" and not Combat.HeavyPursuit.active(data) and data.windup <= 0.0 and data.cooldown <= 0.35) or (not game.combat.road_claims.has(data.id) and preload("res://goblin_tactics.gd").guard_window(data)))
			if Combat.GoblinTactics.is_melee_kind(data.kind):
				actor.show_evade(-1.0 if game.combat.road_claims.has(data.id) else preload("res://goblin_tactics.gd").evade_progress(data))
				actor.show_stagger(game.combat.goblin_poise.remaining(data.id) if game.combat.goblin_poise.phase(data.id)==&"stagger" and not game.combat.road_claims.has(data.id) else 0.0)
			elif actor.physical_archer:
				actor.show_evade(preload("res://archer_tactics.gd").evade_progress(data))
			elif data.kind==&"guardian":
				actor.show_guardian(data.step_clock,preload("res://guardian_tactics.gd").charge_progress(data),data.cooldown)
			if game.combat.hammer_stuns.has(data.id):
				actor.show_guard(false)
				actor.show_evade(-1.0)
				actor.show_hammer_stun(float(game.combat.hammer_stuns[data.id]))
			actor.show_spear_bleed(float(game.combat.spear_bleeds.get(data.id,0.0)))
			# Restoring an older save during this interval must preserve its
			# saved position/facing; the next tick will take the new stance.
			actor.show_loot(data.pose.warning.loot_visible)
			actor.queue_redraw()
	game._sync_caravan_views(0.0)
	game.mount.sync()
	game.player.reset_physics_interpolation()
	game.player.queue_redraw()
	game.combat.sync_weapon_view()
	game.combat._effect.queue_redraw()
	game.combat._enemy_view.queue_redraw()
	game.hud.show_speed(game.clock.rate)
	game._minute = ""
	game._hint = ""
	game._update_inventory()
	game._progression_changed()
	game._update_context(false)
	# Bind only after region restoration and claim synchronization. Older
	# saves have no memory; terrain relocation invalidates old observations.
	if recovered.moves==0:
		game.combat.pursuit_memory=state.extensions.get(&"pursuit_memory",{}).duplicate(true)
	if recovered.moves>0:
		game.hud.notify("تغيرت بعض التضاريس؛ أُعيد وضع الكائنات المتأثرة على اليابسة بأمان.")
	return {"ok": true, "error": ""}

func _trade_valid(data: Variant, hour: float) -> bool:
	if not _shape(data, ["player", "used_gel", "villages", "sources"]) or not _bag(data.player, true, true) \
		or not _integer(data.used_gel) or not _bag(data.sources, false, true, Trade.RESOURCES) \
		or not _shape(data.villages, VILLAGES):
		return false
	for village in VILLAGES:
		var local: Variant = data.villages[village]
		if not _shape(local, ["merchant_copper", "buyer_copper", "stock", "bought", "buy", "sell", "offers", "buyer_since"]) \
			or not _integer(local.merchant_copper) or not _integer(local.buyer_copper) \
			or not _bag(local.stock, false, true, Trade.RESOURCES) or not _bag(local.bought, false, true, Trade.RESOURCES) \
			or not _bag(local.buy, false, true, Trade.RESOURCES) or not _bag(local.sell, false, true, Trade.RESOURCES) \
			or not local.offers is Dictionary or not _num(local.buyer_since, -1.0, hour + 0.001):
			return false
		for item in Trade.RESOURCES:
			if local.buy[item] < 1 or local.sell[item] < 1 or local.buy[item] > 1000 or local.sell[item] > 1000:
				return false
		for item in local.offers:
			if item not in Trade.RESOURCES or not _num(local.offers[item], 0.0, hour + 0.001):
				return false
	return true

func _economy_valid(data: Dictionary, resident_data: Variant, hour: float, funded := false, shared := {}) -> bool:
	if not shared is Dictionary or not shared.get("tasks",{}) is Dictionary: return false
	if not _num(data.now, 7.7, hour + 0.001) or hour - data.now > 0.1 \
		or data._initial != _initial or data._caravans_enabled != true or data._recovery_enabled != true \
		or not _shape(data.people, PEOPLE) or not _shape(resident_data, PEOPLE) \
		or not _shape(data.sites, Economy.RECIPES.keys()) or not _bag(data.produced, false, true) \
		or not _bag(data.consumed, false, true) or not _bag(data.completed, false, true, Economy.RECIPES.keys()) \
		or not _bag(data.player_tool_uses, false, true, Economy.RECIPES.keys()):
		return false
	for key in ["paid_wages", "meals", "_sequence", "orders_completed", "maintenance_completed"]:
		if not _integer(data[key], 1000000000):
			return false
	if not _integer(data._next_order_id, 1000000000) or data._next_order_id < 1 \
		or not _num(data.player_hunger, 0, 100) or not _num(data._last_player_need, 0, data.now) \
		or not _num(data._next_think, data.now - 0.1, data.now + 0.1) \
		or not _num(data._next_prices, data.now - 0.1, data.now + 1.01) \
		or not data._player_position is Vector2 or not _player_area(data._player_position) \
		or not _job_valid(data.player_job, data.now, true):
		return false
	for profession in Economy.RECIPES:
		var site: Variant = data.sites[profession]
		if not _shape(site, ["copper", "inventory", "tool_uses"]) or not _integer(site.copper) \
			or not _bag(site.inventory, false, true) or not _integer(site.tool_uses, 16):
			return false
	for id in PEOPLE:
		var person: Variant = data.people[id]
		var resident: Variant = resident_data[id]
		var common_value: Variant = shared.get("tasks",{}).get(id,{})
		if not common_value is Dictionary: return false
		var common_task: Dictionary = common_value
		if not _shape(person, ["copper", "inventory", "hunger", "last_need", "profession", "job", "haul", "next_attempt", "next_food_trip", "order_id"]) \
			or not _integer(person.copper) or not _bag(person.inventory, false, true) \
			or not _num(person.hunger, 0, 100) or not _num(person.last_need, 0, data.now) \
			or person.profession != _professions[id] or not _job_valid(person.job, data.now, false, funded) \
			or not _num(person.next_attempt, 0, data.now + 24.0) or not _num(person.next_food_trip, 0, data.now + 24.0) \
			or not _integer(person.order_id, 1000000000) or not person.haul is Dictionary \
			or (not person.job.is_empty() and not person.haul.is_empty()):
			return false
		if not _shape(resident, ["position", "waypoint", "delivery_route", "delivery_waypoint", "activity"]) \
			or not resident.position is Vector2 or not _inside(resident.position) \
			or not _index(resident.waypoint, _routes[id].size()) or resident.activity not in ACTIVITY \
			or not resident.delivery_route is PackedVector2Array:
			return false
		if resident.delivery_route.is_empty():
			if resident.delivery_waypoint != 0 or not person.haul.is_empty() or not common_task.is_empty():
				return false
		else:
			if not common_task.is_empty():
				if not person.job.is_empty() or not person.haul.is_empty() or not common_task.has("path") \
					or resident.delivery_route != common_task.path or not _index(resident.delivery_waypoint,resident.delivery_route.size()): return false
				if common_task.get("phase") == &"work" and resident.position.distance_to(resident.delivery_route[-1]) > 1.0: return false
			elif person.haul.is_empty() or not _index(resident.delivery_waypoint, resident.delivery_route.size()):
				return false
			if common_task.is_empty() and (not _shape(person.haul, ["profession", "stage", "inventory", "copper"], ["order_id"]) \
				or person.haul.stage not in [&"out", &"back"] or resident.delivery_route != _delivery_path(id, person.haul.stage)):
				return false
			for point in resident.delivery_route:
				if not _inside(point):
					return false
		if not person.job.is_empty() and person.job.profession != person.profession:
			return false
		if not person.haul.is_empty():
			if not _shape(person.haul, ["profession", "stage", "inventory", "copper"], ["order_id"]) \
				or person.haul.profession != person.profession or person.haul.stage not in [&"out", &"back"] \
				or not _bag(person.haul.inventory, false, true) or not _integer(person.haul.copper) \
				or not _integer(person.haul.get("order_id", 0), 1000000000):
				return false
	if not _orders_valid(data, funded):
		return false
	if not data.ledger is Array or data.ledger.size() > Economy.LEDGER_LIMIT:
		return false
	var previous := 0
	for entry in data.ledger:
		if not _shape(entry, ["sequence", "hour", "village", "kind", "details"]) \
			or not _integer(entry.sequence, data._sequence) or entry.sequence <= previous \
			or not _num(entry.hour, 0, data.now) or entry.village not in [&"", &"oak", &"willow"] \
			or typeof(entry.kind) not in [TYPE_STRING, TYPE_STRING_NAME] or not entry.details is Dictionary:
			return false
		previous = entry.sequence
	return true

func _job_valid(job: Variant, hour: float, player: bool, funded := false) -> bool:
	if not job is Dictionary:
		return false
	if job.is_empty():
		return true
	var keys := ["profession", "due", "inputs", "wage", "tool_reserved"]
	if player:
		keys.append("own")
	if not _shape(job, keys, [] if player else ["manual", "order_id"]) or not Economy.RECIPES.has(job.profession) \
		or not _num(job.due, hour - 0.1, hour + 2.01) or not _bag(job.inputs, false, false) \
		or not _integer(job.wage, 7 if funded and not player else 3) or not job.tool_reserved is bool:
		return false
	var manual: Variant = job.get("manual", false)
	if not manual is bool or (manual and (player or job.profession != &"smith")):
		return false
	var inputs: Dictionary = Economy.MAINTENANCE_INPUTS if manual else Economy.RECIPES[job.profession].inputs
	var duration: float = Economy.MAINTENANCE_HOURS if manual else Economy.RECIPES[job.profession].duration
	if job.inputs != inputs or job.due > hour + duration + 0.01:
		return false
	var wage: int = Economy.MAINTENANCE_WAGE if manual else Economy.RECIPES[job.profession].wage
	if player:
		if not job.own is bool:
			return false
		wage = 0 if job.own else wage
	return (job.wage == wage or (funded and not player and not manual and job.get("order_id",0) > 0 and job.wage >= wage and job.wage <= 7)) and job.tool_reserved == (not manual) and _integer(job.get("order_id", 0), 1000000000)

func _orders_valid(data: Dictionary, funded := false) -> bool:
	if not data.orders is Dictionary or data.orders.size() > Economy.ORDER_HISTORY_LIMIT or not data.manual_maintenance is Dictionary:
		return false
	var active := {}
	for identifier in data.orders:
		var order: Variant = data.orders[identifier]
		if not _integer(identifier, data._next_order_id - 1) or identifier < 1 or not _shape(order, ORDER_FIELDS) \
			or order.id != identifier or order.worker not in PEOPLE or order.profession not in (Economy.RECIPES.keys() if funded else [&"bake", &"smith"]) \
			or Economy.RECIPES[order.profession].worker != order.worker or order.buyer not in ([Economy.RECIPES[order.profession].village, &"basil", &"nadia"] if funded else [Economy.RECIPES[order.profession].village]) \
			or not _num(order.placed, 0, data.now) or not _num(order.delivered, -1, data.now) \
			or not _bag(order.inventory, false, false) or not _bag(order.inputs, false, false) \
			or order.outputs != Economy.RECIPES[order.profession].outputs or not order.manual is bool or not order.supplied_tool is bool:
			return false
		for key in ["cash", "wage", "processing_fee", "material_value", "batch_cost"]:
			if not _integer(order[key]):
				return false
		if (order.wage != Economy.RECIPES[order.profession].wage and not (funded and order.wage >= Economy.RECIPES[order.profession].wage and order.wage <= 7)) or order.processing_fee != Economy.PROCESSING_FEE:
			return false
		if order.state == &"delivered":
			if order.custody != &"buyer" or not order.inventory.is_empty() or order.cash != 0 or order.delivered < order.placed:
				return false
		else:
			if active.has(order.worker) or data.people[order.worker].order_id != identifier or order.delivered != -1.0:
				return false
			active[order.worker] = true
			var expected_custody := &"worker" if order.state in [&"carrying_inputs", &"delivering"] else &"site"
			if order.state not in [&"carrying_inputs", &"ready", &"working", &"maintenance", &"produced", &"delivering"] \
				or order.custody != expected_custody:
				return false
			var person: Dictionary = data.people[order.worker]
			if order.state in [&"working", &"maintenance"] and (person.job.is_empty() or person.job.get("order_id", 0) != identifier):
				return false
			if order.state in [&"carrying_inputs", &"delivering"] and (person.haul.is_empty() or person.haul.get("order_id", 0) != identifier):
				return false
	for id in PEOPLE:
		var person: Dictionary = data.people[id]
		if person.order_id > 0 and (not data.orders.has(person.order_id) or data.orders[person.order_id].worker != id \
			or data.orders[person.order_id].state == &"delivered"):
			return false
		if not person.job.is_empty() and person.job.get("order_id", 0) > 0 and person.job.order_id != person.order_id:
			return false
		var manual: bool = not person.job.is_empty() and person.job.get("manual", false)
		if data.manual_maintenance.has(id) != manual:
			return false
		if manual:
			var descriptor: Variant = data.manual_maintenance[id]
			if not _shape(descriptor, ["worker", "due", "order_id"]) or descriptor.worker != id \
				or descriptor.due != person.job.due or descriptor.order_id != person.job.order_id:
				return false
	for id in data.manual_maintenance:
		if id not in PEOPLE:
			return false
	return true

func _caravans_valid(data: Variant, hour: float, recovery: Dictionary = {}) -> bool:
	if not _shape(data, [&"basil", &"nadia"]):
		return false
	for id in data:
		var caravan: Variant = data[id]
		if not _shape(caravan, CARAVAN_FIELDS) or caravan.id != id \
			or caravan.title != ("باسل" if id == &"basil" else "نادية") \
			or not caravan.position is Vector2 or not _inside(caravan.position) \
			or not _bag(caravan.inventory, false, true) or not _bag(caravan.costs, false, true) \
			or not _integer(caravan.copper) or not _integer(caravan.food, 1000) \
			or not _num(caravan.hunger, 0, 100) or not _num(caravan.last_need, 0, hour) \
			or caravan.village not in VILLAGES or caravan.destination not in VILLAGES \
			or not caravan.traveling is bool or not caravan.arrival_pending is bool \
			or not caravan.route is PackedVector2Array or not caravan.quotes is Dictionary \
			or not caravan.last_plan is Dictionary or not _num(caravan.next_decision, 0, hour + 1.0) \
			or not _num(caravan.distance_traveled, 0, 1000000000.0) or not _num(caravan.profit, -1000000000.0, 1000000000.0):
			return false
		var size := 0
		for amount in caravan.inventory.values():
			size += amount
		if size > 8:
			return false
		for key in ["journeys", "sales", "purchases"]:
			if not _integer(caravan[key], 1000000000):
				return false
		if caravan.route.is_empty():
			if caravan.traveling or caravan.waypoint != 0:
				return false
		else:
			var road := PackedVector2Array([Economy.MARKETS[&"oak"], Vector2(354, 306), Vector2(2436, 306),
				Vector2(2436, -270), Vector2(1890, -270), Economy.MARKETS[&"willow"]])
			var reverse := road.duplicate()
			reverse.reverse()
			var returning := false
			if recovery.get("caravans", {}).has(id):
				var entry: Dictionary = recovery.caravans[id]
				returning = entry.get("mode") in [&"returning",&"repairing",&"stranded"] and caravan.village == caravan.destination \
					and (entry.get("mode") != &"returning" or caravan.route == entry.get("return_route")) and not caravan.route.is_empty() \
					and caravan.route == EconomicRecovery.return_path(caravan.village, caravan.route[0])
			if not returning and caravan.route != road and caravan.route != reverse:
				return false
			if caravan.route[-1] != Economy.MARKETS[caravan.destination] \
				or (caravan.traveling and not returning and caravan.route[0] != Economy.MARKETS[caravan.village]):
				return false
			if not _index(caravan.waypoint, caravan.route.size()) or caravan.waypoint < 1:
				return false
			if caravan.traveling:
				var closest := Geometry2D.get_closest_point_to_segment(caravan.position, caravan.route[caravan.waypoint - 1], caravan.route[caravan.waypoint])
				if closest.distance_to(caravan.position) > 0.1 or (caravan.village == caravan.destination and not returning):
					return false
		if not caravan.traveling and (caravan.village != caravan.destination \
			or caravan.position.distance_to(Economy.MARKETS[caravan.village]) > 0.1):
			return false
		if caravan.arrival_pending and caravan.traveling:
			return false
		for village in caravan.quotes:
			var quote: Variant = caravan.quotes[village]
			if village not in VILLAGES or not _shape(quote, ["hour", "buy", "sell", "stock", "demand"]) \
				or not _num(quote.hour, 0, hour) or not _bag(quote.buy, false, true, Trade.RESOURCES) \
				or not _bag(quote.sell, false, true, Trade.RESOURCES) or not _bag(quote.stock, false, true, Trade.RESOURCES) \
				or not _bag(quote.demand, false, true, Trade.RESOURCES):
				return false
	return true

func _combat_valid(data: Variant) -> bool:
	if not _shape(data, ["weapon_id", "attack_cooldown", "pending_weapon", "pending_direction", "pending_time", "effect", "shots", "threats"]) \
		or data.weapon_id not in Weapons.IDS + [&""] or data.pending_weapon not in Weapons.IDS + [&""] \
		or not _num(data.attack_cooldown, 0, 2.0) or not _num(data.pending_time, -0.1, 1.0) \
		or not _direction(data.pending_direction) or not _shape(data.effect, EFFECT_FIELDS) \
		or not data.shots is Array or data.shots.size() > 64 or not data.threats is Array or data.threats.size() != _threat_templates.size():
		return false
	var effect: Dictionary = data.effect
	if effect._weapon not in Weapons.IDS + [&""] or effect._attack not in Weapons.IDS + [&""] \
		or not _direction(effect._facing) or not _direction(effect._direction):
		return false
	for key in ["time_left", "_tell", "_duration", "_reach"]:
		if not _num(effect[key], 0, 300.0):
			return false
	for shot in data.shots:
		if not shot is Dictionary: return false
		var fields: Array=SHOT_FIELDS.duplicate()
		if shot.has("pierced_id"): fields.append("pierced_id")
		if shot.has("third"): fields.append("third")
		if shot.has("launch_height"):
			if _world == null or not _num(shot.launch_height, -2.0, 8.0): return false
			if not shot.get("position") is Vector2 or not _inside(shot.position - Projectile.ART_OFFSET): return false
			fields.append("launch_height")
		if not _shape(shot,fields) or not shot.position is Vector2 or not (_inside(shot.position) or (_world == null and CaveInterior.contains(shot.position))) \
			or not _direction(shot.direction) or shot.speed not in [Projectile.NORMAL_SPEED,Projectile.FOCUSED_SPEED] or shot.finished!=false:
			return false
		var focused: bool=shot.speed==Projectile.FOCUSED_SPEED
		if shot.has("pierced_id") and (not focused or typeof(shot.pierced_id)!=TYPE_STRING_NAME): return false
		var third: bool=shot.has("third")
		if third and (focused or shot.has("pierced_id") or typeof(shot.third)!=TYPE_BOOL or not shot.third): return false
		if not _num(shot.range_left,0,306.0 if focused else 282.0) or not _integer(shot.damage,7 if focused else (6 if third else 5)) or shot.damage<(4 if focused else (3 if third else 2)):
			return false
	return _threats_valid(data.threats, _threat_templates)

func _projected_bounds(region_id: StringName) -> Rect2:
	var region: Resource = null if _world == null else _world.region(region_id)
	return Rect2() if region == null else region.bounds

func _valid_threat_home(threat: Dictionary, template: Dictionary) -> bool:
	if threat.id == Combat.WestLayout.WOLF:
		return Combat.TERRITORIES[Combat.WestLayout.REGION].has_point(threat.home)
	return threat.home == template.home

func _threats_valid(threats: Variant, templates: Array) -> bool:
	if not threats is Array or threats.size() != templates.size(): return false
	for index in threats.size():
		var threat: Variant = threats[index]
		var template: Dictionary = templates[index]
		var legacy := threat is Dictionary and CaveInterior.legacy_goblin(threat)
		if legacy:
			template = template.duplicate()
			template.region = &"hollow"; template.home = CaveInterior.LEGACY_GOBLIN_HOME
		if not _shape(threat, THREAT_FIELDS + ["pose"]) or threat.id != template.id or threat.region != template.region \
			or threat.kind != template.kind or not threat.home is Vector2 or not threat.position is Vector2 \
			or not _valid_threat_home(threat, template) \
			or not Combat.valid_threat_position(threat, _projected_bounds(threat.region)) \
			or not _integer(threat.hp, Combat.SPECIES[threat.kind].hp) or not _direction(threat.aim) \
			or not threat.engaged is bool or not threat.loot is bool or not threat.pose is Dictionary:
			return false
		if threat.region == CaveInterior.REGION_ID and not CaveInterior.contains_floor(threat.position): return false
		for key in ["cooldown", "windup", "lunge", "step_clock"]:
			if not _num(threat[key], 0, 1000000000.0):
				return false
		if not Combat.HeavyPursuit.valid(threat): return false
		if threat.kind == &"guardian":
			if not preload("res://guardian_tactics.gd").valid(threat,Combat.SPECIES[&"guardian"]): return false
		if Combat.GoblinTactics.is_melee_kind(threat.kind):
			var tactics=preload("res://goblin_tactics.gd")
			if threat.step_clock not in tactics.MODES: return false
			# Species-specific clock: legacy zero remains valid. Only modes
			# eligible to react can remember a hit; reactive guards have a
			# separate bounded duration, without modifying attack cooldown.
			if tactics.reactive_mode(threat.step_clock):
				if threat.lunge>tactics.REACTIVE_GUARD_TIME: return false
			elif tactics.can_remember_hit(threat.step_clock):
				if threat.lunge>tactics.HIT_MEMORY: return false
			elif threat.lunge!=0.0: return false
			if threat.hp==0 and threat.lunge!=0.0: return false
			if threat.step_clock!=0.0:
				var attack:=Combat.goblin_profile(threat.step_clock,threat.kind)
				if threat.windup>attack.tell or threat.cooldown>attack.cooldown: return false
				if threat.step_clock in [tactics.RUSH,tactics.CHAIN_PENDING]:
					if threat.windup!=0.0: return false
				elif threat.step_clock==tactics.FOLLOWUP:
					if threat.windup>0.0 and threat.cooldown!=0.0: return false
				elif threat.step_clock>=5.0 and (threat.windup>0.0 or threat.cooldown>float(attack.cooldown)-tactics.RECOVERY_REST+tactics.EPS): return false
		if threat.kind==&"archer" and threat.region==CaveInterior.REGION_ID:
			if not preload("res://archer_tactics.gd").valid(threat,Combat.SPECIES[&"archer"]): return false
		if not threat.pose.is_empty():
			if not _pose(threat.pose, Combat.SPECIES[threat.kind].hp, true) or threat.pose.position != threat.position \
				or threat.pose.hp != threat.hp or not _shape(threat.pose.warning, ["time", "duration", "aim", "loot_visible"]) \
				or not _num(threat.pose.warning.time, 0, 2) or not _num(threat.pose.warning.duration, 0.001, 2) \
				or not _direction(threat.pose.warning.aim) or not threat.pose.warning.loot_visible is bool:
				return false
	return true

# Prior canonical saves are validated as-is, then receive missing dormant
# lives in the trusted roster order. No loot, XP or generation on loading.
func _expand_cave_roster(source: Dictionary) -> Dictionary:
	var result := source.duplicate(true)
	if not result.extensions.has(&"lifecycle"): return result
	var recurrent: Dictionary = result.extensions[&"lifecycle"]
	for index in range(recurrent.extra.size(),_extra_templates.size()):
		var record: Dictionary = _extra_templates[index].duplicate(true)
		record.pose = {}
		recurrent.extra.append(record)
		recurrent.lives[record.id] = {"generation":-1,"died_at":-1.0,"due":result.clock.hours}
		result.extensions[&"progression"].encounters[record.id] = Progression._encounter(0,-1)
	return result

func _upgrade_cave_rewards(source: Dictionary) -> Dictionary:
	var result := source.duplicate(true)
	if result.extensions.has(&"armory"):
		result.extensions[&"armory"] = Armory.upgrade_save(result.extensions[&"armory"])
	return result

func _relocate_cave_goblin(source: Dictionary) -> Dictionary:
	var result := source.duplicate(true)
	for threat in result.combat.threats:
		if not CaveInterior.legacy_goblin(threat): continue
		threat.region = CaveInterior.REGION_ID
		threat.home = CaveInterior.GOBLIN_HOME
		threat.position = CaveInterior.GOBLIN_HOME
		threat.windup = 0.0; threat.lunge = 0.0; threat.engaged = false
		if not threat.pose.is_empty():
			threat.pose.position = threat.position; threat.pose.home = threat.home
			threat.pose.velocity = Vector2.ZERO; threat.pose.moving = false
			threat.pose.stride = 0.0; threat.pose.swing = 0.0
			threat.pose.warning.time = 0.0
	return result

func _news_valid(data: Variant, sequence: int, hour: float) -> bool:
	if not _shape(data, ["entries", "seen"]) or not _shape(data.entries, VILLAGES) or not data.seen is Dictionary:
		return false
	for village in data.seen:
		if village not in VILLAGES or not _integer(data.seen[village], sequence):
			return false
	for village in VILLAGES:
		if not data.entries[village] is Array or data.entries[village].size() > LocalNews.LIMIT:
			return false
		for entry in data.entries[village]:
			if not _shape(entry, ["hour", "message", "kind", "sequence"]) or not _num(entry.hour, 0, hour) \
				or not entry.message is String or entry.message.length() > 2048 or entry.kind not in LocalNews.PUBLIC_KINDS \
				or not _num(entry.sequence, -1, sequence):
				return false
	return true

func _explained(state: Dictionary) -> Dictionary:
	var result: Dictionary = state.trade.player.duplicate()
	result[&"gel"] += state.trade.used_gel
	_add(result, state.trade.sources)
	for local in state.trade.villages.values():
		result[&"copper"] += local.merchant_copper + local.buyer_copper
		_add(result, local.stock)
		_add(result, local.bought)
		for item in local.offers:
			result[item] += 1
	var economy: Dictionary = state.economy
	for person in economy.people.values():
		result[&"copper"] += person.copper
		_add(result, person.inventory)
		if not person.job.is_empty():
			result[&"copper"] += person.job.wage
			_add(result, person.job.inputs)
		if not person.haul.is_empty():
			result[&"copper"] += person.haul.copper
			_add(result, person.haul.inventory)
	for site in economy.sites.values():
		result[&"copper"] += site.copper
		_add(result, site.inventory)
	if not economy.player_job.is_empty():
		result[&"copper"] += economy.player_job.wage
		_add(result, economy.player_job.inputs)
	for caravan in state.caravans.values():
		result[&"copper"] += caravan.copper
		result[&"bread"] += caravan.food
		_add(result, caravan.inventory)
	for order in economy.orders.values():
		result[&"copper"] += order.cash
		_add(result, order.inventory)
	for item in Economy.GOODS:
		result[item] += economy.consumed[item] - economy.produced[item]
	for threat in state.combat.threats:
		if threat.loot:
			result[Combat.SPECIES[threat.kind].loot] += 1
	return result

func _pose(value: Variant, max_hp: int, warning := false) -> bool:
	if not _shape(value, POSE_FIELDS + (["warning"] if warning else [])) or value.max_hp != max_hp \
		or not _integer(value.hp, max_hp) or not value.position is Vector2 or not value.velocity is Vector2 \
		or not value.home is Vector2 or not _direction(value.facing) or not _direction(value.attack_facing) \
		or not value.moving is bool or not value.running is bool:
		return false
	return _num(value.stride, 0, 24) and _num(value.swing, 0, 1) and _num(value.flash, 0, 1) and value.velocity.length() <= 500.0

func _player_area(position: Vector2) -> bool:
	return _inside(position) or (_world == null and CaveInterior.contains_floor(position))

func _inside(position: Vector2) -> bool:
	for bounds in _bounds:
		if bounds.grow(0.1).has_point(position):
			return true
	return false

func _delivery_path(id: StringName, stage: StringName) -> PackedVector2Array:
	var profession: StringName = _professions[id]
	if not Economy.RECIPES.has(profession):
		return PackedVector2Array()
	var village: StringName = Economy.RECIPES[profession].village
	var original: PackedVector2Array = _routes[id]
	var road_y := 306.0 if village == &"oak" else -270.0
	var market: Vector2 = Economy.MARKETS[village]
	var path := PackedVector2Array([original[-1]])
	for index in range(original.size() - 2, -1, -1):
		path.append(original[index])
		if absf(original[index].y - road_y) < 1.0:
			break
	path.append(Vector2(market.x, road_y))
	path.append(market)
	if stage == &"back":
		path.reverse()
	return path

func _bag(value: Variant, copper := false, complete := false, names: Array = []) -> bool:
	if not value is Dictionary:
		return false
	var expected: Array = Economy.GOODS.duplicate() if names.is_empty() else names.duplicate()
	if copper:
		expected.append(&"copper")
	if complete and not _shape(value, expected):
		return false
	for key in value:
		if key not in expected or not _integer(value[key]):
			return false
	return true

func _shape(value: Variant, mandatory: Array, optional: Array = []) -> bool:
	if not value is Dictionary:
		return false
	for key in mandatory:
		if not value.has(key):
			return false
	for key in value:
		if key not in mandatory and key not in optional:
			return false
	return true

func _integer(value: Variant, maximum := 1000000) -> bool:
	return typeof(value) == TYPE_INT and value >= 0 and value <= maximum

func _num(value: Variant, minimum: float, maximum: float) -> bool:
	return typeof(value) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(value)) and value >= minimum - 0.000001 and value <= maximum + 0.000001

func _direction(value: Variant) -> bool:
	return value is Vector2 and value.is_finite() and value.length_squared() <= 1.01

func _index(value: Variant, size: int) -> bool:
	return typeof(value) == TYPE_INT and value >= 0 and value < size

func _fields(source: Variant, names: Array) -> Dictionary:
	var result := {}
	for field in names:
		result[field] = source[field] if source is Dictionary else source.get(field)
	return result.duplicate(true)

func _capture_threat(threat: Dictionary) -> Dictionary:
	var saved := _fields(threat, THREAT_FIELDS)
	saved.pose = {}
	if is_instance_valid(threat.actor):
		saved.position = threat.actor.position
		saved.hp = threat.actor.hp
		saved.pose = _fields(threat.actor, POSE_FIELDS)
		saved.pose.warning = {"time": threat.actor._warn_time, "duration": threat.actor._warn_duration,
			"aim": threat.actor._warn_aim, "loot_visible": threat.actor.loot_visible}
	return saved

func _restore(target: Object, fields: Dictionary) -> void:
	for field in fields:
		var value: Variant = fields[field]
		if value is Dictionary:
			target.set(field, value.duplicate(true))
		elif value is Array:
			# Preserve explicitly typed Arrays declared by the model scripts.
			var existing: Variant = target.get(field)
			if existing is Array:
				existing.assign(value.duplicate(true))
			else:
				target.set(field, value.duplicate(true))
		else:
			target.set(field, value)

func _add(target: Dictionary, source: Dictionary) -> void:
	for item in source:
		target[item] = target.get(item, 0) + source[item]

func _bad(reason: String) -> Dictionary:
	return {"ok": false, "error": reason}
