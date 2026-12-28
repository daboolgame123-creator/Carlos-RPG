extends Node

signal inventory_changed
signal player_attacked
## Observation only. This event carries the disk sector used by the resolver.
signal sword_contact_resolved(move: int, version: int, origin: Vector2, aim: Vector2, reach: float, cone: float)
signal rejected(code: StringName)
var last_error: StringName = &""

const Actor = preload("res://actor.gd")
const MonsterActor = preload("res://monster_actor.gd")
const TowerEncounter = preload("res://tower_enemy_encounter.gd")
const Projectile = preload("res://projectile.gd")
const WeaponEffect = preload("res://weapon_effect.gd")
const HitFeedback = preload("res://hit_feedback.gd")
const CombatAudio = preload("res://combat_audio.gd")
const AttackContract = preload("res://attack_contract.gd")
# Detached roster/guild instances retain the pre-ready audio interface.
# Parent immediately so freeing Combat also frees an unentered audio node.
var hit_audio := CombatAudio.new()
const Weapons = preload("res://weapons.gd")
const Armory = preload("res://armory.gd")
const Cave = preload("res://cave_interior.gd")
const GoblinTactics = preload("res://goblin_tactics.gd")
const Damage = preload("res://damage_contract.gd")
const Enhancements=preload("res://weapon_enhancements.gd")
const Spells=preload("res://spell_cast.gd")
const ArcanaCue=preload("res://arcana_cue.gd")
const Statuses=preload("res://status_contract.gd")
var enhancements:=Enhancements.new()
var casting:=Spells.new()
var arcana_enabled:=false
var burning: Dictionary={}
var _arcana_cue: ArcanaCue
const Balance = preload("res://impact_balance.gd")
var balance:=Balance.new()
const GoblinPoise = preload("res://goblin_poise.gd")
const GoblinUtility=preload("res://goblin_utility.gd")
var goblin_poise:=GoblinPoise.new()
# Diagnostics only, never part of the decision inputs or saved state.
var goblin_decisions: Dictionary={}

func _goblin_select(threat: Dictionary,scores: Dictionary) -> StringName:
	var choice:=GoblinUtility.select(scores,"%s:%d:%d" % [threat.id,int(threat.step_clock),threat.hp])
	if choice!=&"":
		goblin_decisions[threat.id]={"action":choice,"scores":scores.duplicate(),"count":int(goblin_decisions.get(threat.id,{}).get("count",0))+1}
	return choice
var test_enemy_survive:=false
var test_enemy_attacks:=false
var test_enemy_motion:=false
var test_no_cooldown:=false
var _poise_last_contact: Dictionary={}

func poise_debug_text() -> String:
	var closest: Dictionary={}
	var distance:=180.0
	for threat in _combat_threats():
		if not GoblinTactics.is_melee_kind(threat.kind) or threat.hp<=0 or not is_instance_valid(threat.actor) or road_claims.has(threat.id): continue
		if not same_space(player.position,threat.actor.position): continue
		var gap: float=player.position.distance_to(threat.actor.position)
		if gap<distance:
			distance=gap
			closest=threat
	if closest.is_empty(): return "التوازن · اقترب من كوبلن مقاتل."
	var id: StringName=closest.id
	var phase:=goblin_poise.phase(id)
	var names: Dictionary={GoblinPoise.BUILD:"تراكم ضربة",GoblinPoise.STAGGER:"اختلال التوازن",GoblinPoise.RESIST:"مقاومة المقاطعة"}
	var label: String=names.get(phase,"متوازن")
	return "%s · %.2f ث | مرات الاختلال: %d\n%s\n%s" % [label,goblin_poise.remaining(id),int(goblin_poise.break_counts.get(id,0)),_poise_last_contact.get(id,"هاجم بالسيف العادي."),GoblinUtility.summary(goblin_decisions.get(id,{}))]



func apply_test_options(options: Dictionary) -> void:
	player.test_no_death=options.get(&"player_survive",false)
	resources.test_stamina=options.get(&"stamina",false)
	resources.test_mana=options.get(&"mana",false)
	resources.refill_test_pools()
	test_enemy_survive=options.get(&"enemy_survive",false)
	test_enemy_attacks=options.get(&"enemy_attacks",false)
	test_enemy_motion=options.get(&"enemy_motion",false)
	test_no_cooldown=options.get(&"cooldown",false)
	# Training is intentionally incompatible with the comparison mode.
	if momentum.enabled and momentum_training():
		ability.cancel()
		momentum.set_enabled(false)
	_test_refresh_cooldown()
	if test_enemy_attacks or test_enemy_motion:
		pursuit_memory.clear()
	if test_enemy_attacks:
		ranged_alerts.clear()
		goblin_decisions.clear()
		enemy_shots.clear()
		_enemy_view.queue_redraw()

func _test_refresh_cooldown() -> void:
	# The existing saved committed clocks must remain coherent. Only
	# skip the shared cooldown after the complete active action.
	if test_no_cooldown and not special.active() and not sword_focus_active():
		special.reset()
const ArcherTactics = preload("res://archer_tactics.gd")
const GuardianTactics = preload("res://guardian_tactics.gd")
const HeavyPursuit=preload("res://heavy_pursuit.gd")
const ReturnNavigation=preload("res://return_navigation.gd")
const LOOT_REACH := 34.0
const AIM_OFFSET := Vector2(0, -12)
const WestLayout = preload("res://world/central_west_layout.gd")
const ArtTerrain = preload("res://world/art_identity/terrain.gd")
const TERRITORIES := {
	WestLayout.REGION: Rect2(WestLayout.ORIGIN, Vector2(WestLayout.SIZE)),
	&"forest": Rect2(1536, 0, 1536, 576),
	&"hollow": Rect2(1536, 576, 1536, 576),
	&"wind": Rect2(0, -576, 1536, 576),
	&"rock_cave": Cave.BOUNDS,
}
# Villages have no native hostile roster but are real exterior terrain.
# These two bounds complement the existing immutable home territories.
const VILLAGE_TERRITORIES := {&"oak":Rect2(0,0,1536,576),&"willow":Rect2(1536,-576,1536,576)}
const REGION_IDS: Array[StringName]=[&"oak",&"forest",&"willow",&"hollow",&"wind",WestLayout.REGION,Cave.REGION_ID]
const SPECIES := {
	&"wolf": {"name": "ذئب", "loot": &"hide", "hp": 6, "radius": 8.0, "speed": 90.0,
		"detect": 114.0, "leash": 150.0, "reach": 26.0, "cone": 0.47, "tell": 0.28,
		"cooldown": 0.84, "damage": 1},
	&"slime": {"name": "سلايم", "loot": &"gel", "hp": 4, "radius": 8.0, "speed": 44.0,
		"detect": 86.0, "leash": 124.0, "reach": 31.0, "cone": -1.0, "tell": 0.56,
		"cooldown": 1.05, "damage": 1},
	&"goblin": {"name": "كوبلن", "loot": &"iron_ore", "hp": 7, "radius": 8.0, "speed": 65.0,
		"detect": 136.0, "leash": 172.0, "reach": 46.0, "cone": 0.79, "tell": 0.44,
		"cooldown": 0.96, "damage": 1},
	&"bear": {"name": "دب", "loot": &"hide", "hp": 10, "radius": 11.0, "speed": 52.0,
		"detect": 105.0, "leash": 145.0, "reach": 38.0, "cone": 0.12, "tell": 0.69,
		"cooldown": 1.16, "damage": 2},
	&"archer": {"name": "كوبلن رامٍ", "loot": &"iron_ore", "hp": 6, "radius": 8.0, "speed": 64.0,
		"detect": 200.0, "leash": 240.0, "reach": 185.0, "cone": 0.96, "tell": 0.55,
		"cooldown": 1.10, "damage": 1},
	&"armored": {"name": "كوبلن مدرع", "loot": &"iron_ore", "hp": 12, "radius": 9.0, "speed": 42.0,
		"detect": 125.0, "leash": 160.0, "reach": 32.0, "cone": 0.55, "tell": 0.65,
		"cooldown": 1.15, "damage": 2},
	&"guardian": {"name": "حارس الصخر", "loot": &"iron_ore", "hp": 18, "radius": 12.0, "speed": 52.0,
		"detect": 146.0, "leash": 176.0, "reach": 54.0, "cone": 0.40, "tell": 0.70,
		"cooldown": 1.20, "damage": 2},
	# Independent identity; not placed in the world until the roster gate.
	&"goblin_veteran": {"name": "كوبلن مخضرم", "loot": &"iron_ore", "hp": 12, "radius": 8.0, "speed": 65.0,
		"detect": 136.0, "leash": 172.0, "reach": 46.0, "cone": 0.79, "tell": 0.44,
		"cooldown": 0.96, "damage": 1},
}
const AdventureBag = preload("res://adventure_bag.gd")
const LOOT_OFFSETS := [Vector2(0, 15), Vector2(15, 11), Vector2(-15, 11), Vector2(16, -7),
	Vector2(-16, -7), Vector2(0, -15)]
var adventure_drop: Callable
var _highlighted_loot: Node2D

var threats: Array[Dictionary] = [
	_threat(&"wolf_road", &"forest", &"wolf", Vector2(2616, 305)),
	_threat(&"bear_ruins", &"forest", &"bear", Vector2(2036, 424)),
	_threat(&"slime_spring", &"forest", &"slime", Vector2(2666, 225)),
	_threat(&"goblin_pass", &"forest", &"goblin", Vector2(2436, 120)),
	_threat(Cave.GOBLIN_ID, Cave.REGION_ID, &"goblin", Cave.GOBLIN_HOME),
	_threat(&"slime_glade", &"hollow", &"slime", Vector2(2866, 987)),
	_threat(&"bear_lookout", &"hollow", &"bear", Vector2(1696, 822)),
	_threat(&"wolf_hollow", &"hollow", &"wolf", Vector2(2150, 876)),
]
# Kept as a family for05 save compatibility; the physical ID is armory.equipped.
var weapon_id: StringName = &"sword"
var player: Actor
var actors: Node2D
var hud: CanvasLayer
var on_defeat: Callable
var on_soul_damage: Callable
var on_life_started: Callable
var inventory: Dictionary

var _effect: WeaponEffect
var _shots: Array[Projectile] = []
var _attack_cooldown := 0.0
var _pending_weapon: StringName = &""
var _pending_direction := Vector2.DOWN
var _pending_time := 0.0
var road_claims: Dictionary = {}
# Confirmed arrow contact, not passive detection. This bounded pursuit
# mode never changes the canonical home, roster, road profile or HP.
const RANGED_RESPONSE_RADIUS:=340.0
var ranged_alerts: Dictionary={}
# Ordinary surface melee pursuit only: last observed position and a finite
# combat-time memory. The separate confirmed-arrow response is unchanged.
const PURSUIT_MEMORY_SECONDS: Dictionary={&"wolf":1.25,&"goblin":1.0,&"goblin_veteran":1.0,&"bear":0.75,&"armored":0.9,&"slime":0.6}
var pursuit_memory: Dictionary={}
# Contextual gap-closing gaits, not new passive detection or base stats.
# Slime stays slow and guardian keeps its accepted committed behavior.
const RANGED_APPROACH_SPEEDS: Dictionary={&"wolf":144.0,&"goblin":120.0,&"goblin_veteran":120.0,&"bear":98.0,&"armored":72.0,&"archer":104.0}

var progression: RefCounted
var armory := Armory.new()
var lifecycle: RefCounted
var world_hour: Callable
var extra_threats: Array[Dictionary] = [
	_dormant(&"archer_ridge", &"forest", &"archer", Vector2(2820, 380)),
	_dormant(&"armored_ruin", &"hollow", &"armored", Vector2(2470, 1020)),
	_dormant(Cave.ARCHER_ID, Cave.REGION_ID, &"archer", Cave.ARCHER_HOME),
	_dormant(Cave.GUARDIAN_ID, Cave.REGION_ID, &"guardian", Cave.GUARDIAN_HOME),
	_dormant(Cave.MINE_GOBLIN_ID, Cave.REGION_ID, &"goblin", Cave.MINE_GOBLIN_HOME),
	_dormant(Cave.DEEP_ARCHER_ID, Cave.REGION_ID, &"archer", Cave.DEEP_ARCHER_HOME),
	# WORLD-02B1: ordered append-only roster. Optional trail encounters
	# use the established renewable loot/XP lifecycle, not new rewards.
	_dormant(&"wind_tower_goblin", &"wind", &"goblin", Vector2(420, -246)),
	_dormant(&"wind_pass_wolf", &"wind", &"wolf", Vector2(600, -411)),
	_dormant(&"wind_ridge_bear", &"wind", &"bear", Vector2(990, -411)),
	# WORLD-02C2B4: one early optional encounter, off both authored roads.
	_dormant(&"wind_north_veteran", &"wind", &"goblin_veteran", Vector2(1300, -455)),
	# WORLD-02C2C2: independently accounted optional forest pair.
	_dormant(&"forest_south_wolf", &"forest", &"wolf", Vector2(1700, 470)),
	_dormant(&"forest_south_goblin", &"forest", &"goblin", Vector2(1770, 480)),
]
var _west_wolf_home := Vector2.ZERO
var _active_regions := {}

var _tower_encounter := TowerEncounter.new()
var tower_enemies: Array[Dictionary]:
	get: return _tower_encounter.enemies


func configure_tower_arena(bounds: Rect2, blockers: Array[Rect2]) -> void:
	_tower_encounter.configure(bounds, blockers)


func spawn_tower_enemy(role: StringName, point: Vector2) -> Dictionary:
	return _tower_encounter.spawn(self, role, point)


func clear_tower_enemies() -> void:
	_tower_encounter.clear(self)


func _combat_threats() -> Array[Dictionary]:
	return tower_enemies if _tower_encounter.active() else all_threats()


var enemy_shots: Array[Dictionary] = []
var _enemy_view: Node2D

func all_threats() -> Array[Dictionary]:
	return threats if lifecycle == null else threats + extra_threats

func current_hour() -> float:
	return world_hour.call() if world_hour.is_valid() else 7.7

static func same_space(a: Vector2, b: Vector2) -> bool:
	return Cave.contains(a) == Cave.contains(b)

var art_terrain: ArtTerrain

func _can_contact_player(actor: MonsterActor) -> bool:
	if _uses_art_terrain(player.global_position) or _uses_art_terrain(actor.global_position):
		return art_terrain.clear_reach(player.global_position, actor.global_position)
	return same_space(player.global_position, actor.global_position)

func add_art_encounter() -> void:
	for index in ArtTerrain.WOLF_STARTS.size():
		var home := ArtTerrain.world_from_source(ArtTerrain.WOLF_STARTS[index])
		threats.append(_threat(StringName("art_identity_wolf_%d" % (index + 1)), ArtTerrain.ID, &"wolf", home))

func _uses_art_terrain(point: Vector2) -> bool:
	return art_terrain != null and art_terrain.contains(point)

func _terrain_step_clear(from: Vector2, to: Vector2) -> bool:
	return not _uses_art_terrain(from) or art_terrain.clear_walk(from, to)

func weapon_profile(id: StringName) -> Dictionary:
	if progression != null:
		return progression.weapon_profile(id)
	var item: StringName = armory.preferred_item(id)
	return armory.base_profile(item) if item != &"" else Weapons.DATA[id]


func item_attack_preview(item: StringName) -> Dictionary:
	if not Armory.GENESIS.has(item): return {}
	var profile: Dictionary = Armory.base_profile(item) if progression == null else progression.item_profile(item)
	var family: StringName = profile.family
	var load := armory.load_with_weapon(item)
	if family == &"axe": profile = Weapons.hammer_first_profile(profile)
	if family == &"dagger": profile = Dagger.normal_profile(profile)
	profile.effective_load = load
	profile.normal_stamina = Resources.normal_attack_cost(family, load)
	profile.focus_stamina = Resources.focused_attack_cost(family, load)
	return profile

func _init(use_projected_encounters := false, region: Resource = null) -> void:
	if use_projected_encounters:
		threats.clear()
		extra_threats.clear()
		if region == null or region.id == ArtTerrain.ID:
			add_art_encounter()
		else:
			for encounter: Dictionary in region.encounters:
				threats.append(_threat(encounter.id, region.id, encounter.kind, encounter.position))
	else:
		_west_wolf_home = WestLayout.authored_point(^"./Encounters/MeadowWolf")
		assert(TERRITORIES[WestLayout.REGION].has_point(_west_wolf_home), "MeadowWolf marker must be inside Central West")
		extra_threats.append(_dormant(WestLayout.WOLF, WestLayout.REGION, &"wolf", _west_wolf_home))
	add_child(hit_audio)

func _ready() -> void:
	_arcana_cue=ArcanaCue.new()
	_arcana_cue.caster=player
	_arcana_cue.z_index=4
	add_child(_arcana_cue)
	_effect = WeaponEffect.new()
	player.add_child(_effect)
	player.combat_pose_changed.connect(_effect.queue_redraw)
	_effect.advance(0.0, weapon_id, player.facing)
	_enemy_view = Node2D.new()
	add_child(_enemy_view)
	_enemy_view.draw.connect(_draw_enemy_shots)


# Home identity never changes. The physical position, not the home
# identifier, decides which exterior scene owns a currently visible actor.
static func position_region(home_region: StringName, point: Vector2, projected_bounds := Rect2()) -> StringName:
	if projected_bounds.has_area():
		return home_region if projected_bounds.has_point(point) else &""
	if home_region == ArtTerrain.ID:
		return ArtTerrain.ID if ArtTerrain.BOUNDS.has_point(point) else &""
	if home_region==Cave.REGION_ID:
		return Cave.REGION_ID if Cave.BOUNDS.has_point(point) else &""
	for id in TERRITORIES:
		if id!=Cave.REGION_ID and TERRITORIES[id].has_point(point): return id
	for id in VILLAGE_TERRITORIES:
		if VILLAGE_TERRITORIES[id].has_point(point): return id
	return &""

# Plain-value contract, also used by the threaded save validator.
# Old legal home positions remain legal. A visiting exterior threat
# must remain within the maximum existing ranged response distance.
static func valid_threat_position(threat: Dictionary, projected_bounds := Rect2()) -> bool:
	var point: Vector2=threat.position
	if not point.is_finite(): return false
	if projected_bounds.has_area(): return projected_bounds.has_point(point)
	if threat.region == ArtTerrain.ID: return ArtTerrain.BOUNDS.has_point(point)
	if TERRITORIES[threat.region].has_point(point): return true
	return threat.region!=Cave.REGION_ID and position_region(threat.region,point)!=&"" and point.distance_to(threat.home)<=RANGED_RESPONSE_RADIUS+1.0

func _world_stream() -> Variant:
	var scene:=get_parent()
	return scene.get("stream") if scene!=null else null

func _projected_bounds(threat: Dictionary) -> Rect2:
	return art_terrain.bounds if art_terrain != null and threat.region == art_terrain.region_id else Rect2()

func _terrain_allowed(threat: Dictionary, point: Vector2) -> bool:
	if threat.has("tower_role"): return _tower_encounter.navigation.fits(point, 0.0)
	if threat.region==Cave.REGION_ID: return TERRITORIES[threat.region].has_point(point)
	var stream: Variant=_world_stream()
	var projected := _projected_bounds(threat)
	if projected.has_area():
		return projected.has_point(point) and art_terrain.clear_walk(point, point) \
			and (stream == null or stream.contains_loaded_point(point))
	# Standalone combat arenas retain their explicit territory fixtures.
	if stream==null: return TERRITORIES[threat.region].has_point(point)
	return position_region(threat.region,point)!=&"" and stream.contains_loaded_point(point)

func set_region_active(id: StringName, active: bool) -> void:
	_active_regions[id] = active
	for threat in all_threats():
		var actor: MonsterActor = threat.actor
		var point: Vector2=actor.global_position if is_instance_valid(actor) else threat.position
		var physical: StringName=position_region(threat.region,point,_projected_bounds(threat)) if _world_stream()!=null else threat.region
		if physical!=id:
			continue
		if active and not is_instance_valid(actor) and (lifecycle == null or lifecycle.spawned(threat.id)):
			_spawn(threat)
		elif not active and is_instance_valid(actor):
			ranged_alerts.erase(threat.id)
			pursuit_memory.erase(threat.id)
			clear_hammer_stun(threat.id)
			clear_spear_bleed(threat.id)
			burning.erase(threat.id)
			balance.states.erase(threat.id)
			goblin_poise.clear(threat.id)
			goblin_decisions.erase(threat.id)
			clear_heavy_pursuit(threat)
			if GoblinTactics.is_melee_kind(threat.kind) and threat.step_clock in [GoblinTactics.RUSH,GoblinTactics.CHAIN_PENDING]:
				threat.step_clock=GoblinTactics.LEGACY
				threat.cooldown=0.0
			threat.hp = actor.hp
			threat.position = actor.global_position
			threat.windup = 0.0
			threat.lunge = 0.0
			threat.engaged = false
			threat.actor = null
			actors.remove_child(actor)
			actor.queue_free()


func equip(id: StringName) -> bool:
	last_error = armory.equip_reason(id)
	if last_error == &"" and not can_switch_weapon(): last_error = &"busy"
	if last_error != &"":
		rejected.emit(last_error)
		return false
	if not armory.equip(id):
		return false
	discard_hammer_buffer()
	discard_spear_buffer()
	discard_dagger_buffer()
	weapon_id = armory.equipped_family()
	_effect.advance(0.0, weapon_id, player.facing)
	sync_combat_presentation()
	return true

const Guard = preload("res://player_guard.gd")
const Defense=preload("res://defense_contract.gd")
var guard := Guard.new()
const Special = preload("res://player_special.gd")
var special := Special.new()
const Momentum=preload("res://combat_momentum.gd")
var momentum:=Momentum.new()
const Ability=preload("res://ability_commitment.gd")
var ability:=Ability.new()
# Exact old gates may opt into their former policy only inside the editor.
var legacy_momentum_contract:=OS.has_feature("editor") and OS.get_environment("CARLOS_LEGACY_TIMER_TEST")=="1"

func _fund_ability(family: StringName) -> void:
	if not momentum.enabled: return
	if legacy_momentum_contract: momentum.consume()
	else: ability.reserve(family)

func _execute_ability(family: StringName) -> void:
	ability.execute(family,momentum.consume)

func cancel_special_preparation() -> void:
	if ability.family==special.state.family: ability.cancel()
	special.cancel()

func pending_ability_family() -> StringName:
	if focus_preparing(): return &"sword"
	if special.active(): return special.state.family
	return &""
const BowCycle=preload("res://bow_cycle.gd")
var bow_cycle:=BowCycle.new()
const Resources = preload("res://combat_resources.gd")
var resources := Resources.new()
const SwordCombo = preload("res://sword_combo.gd")
const SwordSweep = preload("res://sword_sweep.gd")
const Hammer=preload("res://hammer_action.gd")
const Spear=preload("res://spear_action.gd")
const Dagger=preload("res://dagger_action.gd")
var hammer_stuns: Dictionary={}
var spear_bleeds: Dictionary={}
# A deliberate second press is uncommitted intent, never serialized.
var hammer_buffer_aim:=Vector2.ZERO
# Accept a late click in the live first stroke cooldown tail too. On a
# disk resume only the visible, still-active ordinary stroke can reopen.
var hammer_first_tail:=false

func discard_hammer_buffer() -> void:
	hammer_buffer_aim=Vector2.ZERO
	hammer_first_tail=false

func hammer_finish_active() -> bool:
	return weapon_id==&"axe" and is_instance_valid(_effect) and _effect.time_left>0.0 and Hammer.finish_effect(_effect._attack,_effect._duration)

func _hammer_buffer_open() -> bool:
	return weapon_id==&"axe" and _attack_cooldown>0.0 and _pending_weapon in [&"", &"axe"] and _effect._attack==&"axe" and _effect._tell>0.0 and (_effect.time_left>0.0 or hammer_first_tail) and not Hammer.finish_effect(_effect._attack,_effect._duration) and not player.dodging

func _start_hammer_finish() -> void:
	var aim:=hammer_buffer_aim
	discard_hammer_buffer()
	if aim.is_zero_approx() or player.hp<=0 or player.mounted or player.dodging or guard.active() or special.active() or weapon_id!=&"axe" or armory.equipped_family()!=&"axe" or _pending_weapon!=&"": return
	if not resources.spend_stamina(Weapons.action_cost(Hammer.FINISH_COST,armory.equipped_load())):
		resource_rejected()
		return
	var profile:=Hammer.finish_profile(weapon_profile(&"axe"))
	player.facing=aim
	_attack_cooldown=profile.cooldown
	_pending_weapon=&"axe"
	_pending_direction=aim
	_pending_time=profile.windup
	_effect.begin(&"axe",aim,profile.animation,profile.windup,profile.range)
	player_attacked.emit()
	sync_combat_presentation()

# Spear input buffer is transient, independent of the hammer.
var spear_buffer_aim:=Vector2.ZERO
var spear_first_tail:=false

func discard_spear_buffer() -> void:
	spear_buffer_aim=Vector2.ZERO
	spear_first_tail=false

func spear_finish_active() -> bool:
	return weapon_id==&"spear" and is_instance_valid(_effect) and _effect.time_left>0.0 and Spear.finish_effect(_effect._attack,_effect._duration)

func _spear_buffer_open() -> bool:
	return weapon_id==&"spear" and _attack_cooldown>0.0 and _pending_weapon in [&"", &"spear"] and _effect._attack==&"spear" and _effect._tell>0.0 and (_effect.time_left>0.0 or spear_first_tail) and not Spear.finish_effect(_effect._attack,_effect._duration) and not player.dodging

func _start_spear_finish() -> void:
	var aim:=spear_buffer_aim
	discard_spear_buffer()
	if aim.is_zero_approx() or player.hp<=0 or player.mounted or player.dodging or guard.active() or special.active() or weapon_id!=&"spear" or armory.equipped_family()!=&"spear" or _pending_weapon!=&"": return
	if not resources.spend_stamina(Spear.FINISH_COST):
		resource_rejected()
		return
	var profile:=Spear.finish_profile(weapon_profile(&"spear"))
	player.face_aim(aim)
	_attack_cooldown=profile.cooldown
	_pending_weapon=&"spear"
	_pending_direction=aim
	_pending_time=profile.windup
	_effect.begin(&"spear",aim,profile.animation,profile.windup,profile.range)
	player_attacked.emit()
	sync_combat_presentation()

# The next press is intent, never persisted or paid before commitment.
var dagger_buffer_aim:=Vector2.ZERO
var dagger_chain_tail:=0.0

func discard_dagger_buffer() -> void:
	dagger_buffer_aim=Vector2.ZERO
	dagger_chain_tail=0.0

func dagger_stroke() -> int:
	return Dagger.stroke(_effect._attack,_effect._duration) if weapon_id==&"dagger" and is_instance_valid(_effect) and _effect.time_left>0.0 else 0

func dagger_movement_factor() -> float:
	var index:=dagger_stroke()
	return Dagger.THIRD_MOVE if index==3 else (Dagger.MOVE_FACTOR if index>0 else 1.0)

func _dagger_buffer_open() -> bool:
	var index:=dagger_stroke()
	return index in [1,2] and _pending_weapon==&"" and not player.dodging and _effect.time_left<=_effect._duration*Dagger.BUFFER_FRACTION

func _start_dagger_stroke(index: int,aim: Vector2) -> bool:
	if player.hp<=0 or player.mounted or player.dodging or guard.active() or special.active() or weapon_id!=&"dagger" or armory.equipped_family()!=&"dagger" or _pending_weapon!=&"": return false
	var cost:=Dagger.THIRD_COST if index==3 else Resources.normal_attack_cost(&"dagger", armory.equipped_load())
	if not resources.spend_stamina(cost):
		resource_rejected()
		return false
	var profile:=Dagger.normal_profile(weapon_profile(&"dagger"),index)
	player.face_aim(aim)
	_attack_cooldown=profile.cooldown
	dagger_chain_tail=float(profile.cooldown)+Dagger.LINK_TAIL if index<3 else 0.0
	_effect.begin(&"dagger",aim,profile.animation,profile.windup,profile.range)
	player_attacked.emit()
	if profile.windup>0.0:
		_pending_weapon=&"dagger"
		_pending_direction=aim
		_pending_time=profile.windup
	else:
		player.strike(profile.range)
		player.swing=0.0
		_resolve_melee(&"dagger",aim,profile,false,false,0,true)
	sync_combat_presentation()
	return true

func _advance_dagger_buffer() -> void:
	if dagger_buffer_aim.is_zero_approx() or _effect.time_left>Dagger.EPS or _pending_weapon!=&"": return
	var index:=Dagger.stroke(_effect._attack,_effect._duration)
	var aim:=dagger_buffer_aim
	discard_dagger_buffer()
	if index in [1,2]: _start_dagger_stroke(index+1,aim)

var sword_combo := SwordCombo.new()

func resource_rejected() -> void:
	last_error=&"stamina_low"
	rejected.emit(last_error)

var equipped_shield: Callable
var protection: Callable
var spell_power: Callable

func _has_shield() -> bool:
	return equipped_shield.is_valid() and equipped_shield.call()

func supports_guard() -> bool:
	if _has_shield(): return true
	return weapon_id in [&"sword",&"axe",&"spear"] and armory.equipped_family()==weapon_id

func guard_start_cost() -> float:
	if _has_shield(): return Resources.GUARD_COST
	if weapon_id==&"spear": return Guard.INTERCEPT_COST
	return Weapons.action_cost(Guard.BRACE_COST,armory.equipped_load()) if weapon_id==&"axe" else Resources.GUARD_COST

func begin_guard(aim: Vector2) -> bool:
	if player_staggered() or player.mounted or player.hp<=0 or not supports_guard() or not can_switch_weapon() or _attack_cooldown>0.0 or guard.broken: return false
	if not resources.can_spend_stamina(guard_start_cost()): return false
	if _has_shield(): return guard.begin_shield(aim)
	if weapon_id==&"sword": return guard.begin(aim)
	if player.dodging: return false
	var started:=guard.begin_intercept(aim) if weapon_id==&"spear" else guard.begin_brace(aim)
	if not started: return false
	resources.spend_stamina(guard_start_cost())
	# Even a miss pays this recovery; changing weapon or loading does
	# not refund the ordinary combat clock or stamina.
	discard_hammer_buffer()
	discard_spear_buffer()
	_attack_cooldown=Guard.INTERCEPT_RECOVERY if weapon_id==&"spear" else Guard.BRACE_RECOVERY
	player.facing=guard.state.direction
	sync_guard_view()
	return true

func sync_guard_view() -> void:
	var progress:=clampf(1.0-guard.brace_left/Guard.INTERCEPT_WINDOW,0.0,1.0) if guard.intercepting() else 0.0
	player.show_sword_guard(guard.active(),guard.state.direction,progress)

# Heading of an actual committed action, never a later pointer sample.
# The held guard keeps its initial direction until released.
func committed_heading() -> Vector2:
	if casting.busy(): return casting.clock.aim
	if guard.active(): return guard.state.direction
	if special.active(): return special.state.direction
	if sword_combo.active(): return sword_combo.state.aim
	if _pending_weapon!=&"": return _pending_direction
	if is_instance_valid(_effect) and _effect.time_left>0.0 and _effect._attack==weapon_id: return _effect._direction
	return Vector2.ZERO

func can_switch_weapon() -> bool:
	if casting.busy(): return false
	if is_instance_valid(player) and player.sidestepping(): return false
	return hammer_buffer_aim.is_zero_approx() and spear_buffer_aim.is_zero_approx() and dagger_buffer_aim.is_zero_approx() and not sword_combo.active() and not guard.active() and not special.active() and _pending_weapon == &"" and (not is_instance_valid(_effect) or _effect.time_left <= 0.0)


# Optional controller-only correction. Preview and actual request use
# the same pure, read-only selection; a new request rechecks the geometry.
# No target retention or homing, no extra range or guaranteed impact.
const BOW_ASSIST_DEGREES:=14.0
const SPEAR_ASSIST_DEGREES:=8.0

func assist_solution(heading: Vector2) -> Dictionary:
	var manual: Dictionary={"heading":heading,"target_id":&""}
	if weapon_id not in [&"bow",&"spear"] or not heading.is_finite() or heading.is_zero_approx() or player.hp<=0: return manual
	var unit:=heading.normalized()
	var bow:=weapon_id==&"bow"
	var profile:=weapon_profile(weapon_id)
	var reach:=float(profile.range)
	var max_turn:=deg_to_rad(BOW_ASSIST_DEGREES if bow else SPEAR_ASSIST_DEGREES)
	var cone:=0.0 if bow else acos(clampf(float(profile.cone),-1.0,1.0))
	var origin: Vector2=player.global_position+(AIM_OFFSET if bow else Vector2.ZERO)
	var best_angle:=INF
	var best_distance:=INF
	var best_id: StringName=&""
	for threat in _combat_threats():
		var actor: MonsterActor=threat.actor
		if not is_instance_valid(actor) or actor.hp<=0 or threat.hp<=0 or road_claims.has(threat.id): continue
		if not same_space(player.global_position,actor.global_position): continue
		var center: Vector2=actor.global_position
		if bow: center+=Vector2(0,-17) if threat.kind==&"guardian" else AIM_OFFSET
		var offset:=center-origin
		var distance:=offset.length()
		if distance<=0.001 or distance>reach: continue
		var angle:=unit.angle_to(offset/distance)
		if absf(angle)>max_turn+cone: continue
		if absf(angle)>absf(best_angle) or (is_equal_approx(absf(angle),absf(best_angle)) and distance>=best_distance): continue
		if _blocked(origin,center): continue
		best_angle=angle
		best_distance=distance
		best_id=threat.id
	if not is_finite(best_angle): return manual
	if not bow and absf(best_angle)<=cone: return manual
	return {"heading":unit.rotated(clampf(best_angle,-max_turn,max_turn)),"target_id":best_id}

func assisted_heading(heading: Vector2) -> Vector2:
	return assist_solution(heading).heading

func attack(direction: Vector2 = Vector2.ZERO) -> void:
	if casting.busy() or player_staggered(): return
	if guard.active() or special.active(): return
	if player.mounted:
		last_error = &"mounted_combat"
		rejected.emit(last_error)
		return
	if player.hp == 0 or weapon_id == &"" or armory.equipped_family() != weapon_id:
		return
	var aim := player.facing if direction.is_zero_approx() or not direction.is_finite() else direction.normalized()
	var weapon: Dictionary = weapon_profile(weapon_id)
	if weapon_id==&"sword":
		# Accept one deliberate late press; old in-flight attacks retain their old clock.
		if not sword_combo.active() and (_attack_cooldown>0.0 or not can_switch_weapon()): return
		var outcome:=sword_combo.request_normal(aim,weapon.cooldown,resources,armory.equipped_load())
		if outcome==&"stamina_low": resource_rejected()
		elif outcome==&"started":
			_start_sword_stroke(aim)
			_attack_cooldown=sword_combo.remaining()
			sync_combat_presentation()
		return
	if weapon_id==&"dagger":
		var previous:=Dagger.stroke(_effect._attack,_effect._duration)
		if _attack_cooldown>0.0:
			if dagger_buffer_aim.is_zero_approx() and (_dagger_buffer_open() or (previous in [1,2] and dagger_chain_tail>0.0 and _effect.time_left<=Dagger.EPS)):
				dagger_buffer_aim=aim
			return
		if not can_switch_weapon(): return
		var index:=previous+1 if previous in [1,2] and dagger_chain_tail>0.0 else 1
		discard_dagger_buffer()
		_start_dagger_stroke(index,aim)
		return
	if _attack_cooldown>0.0:
		if _hammer_buffer_open() and hammer_buffer_aim.is_zero_approx(): hammer_buffer_aim=aim
		if _spear_buffer_open() and spear_buffer_aim.is_zero_approx(): spear_buffer_aim=aim
		return
	if weapon_id==&"axe":
		weapon=Weapons.hammer_first_profile(weapon)
	if weapon_id==&"bow":
		if not bow_cycle.ready(): return
		weapon=bow_cycle.normal_profile(weapon)
	discard_hammer_buffer()
	discard_spear_buffer()
	if not resources.spend_stamina(Resources.normal_attack_cost(weapon_id,armory.equipped_load())):
		resource_rejected()
		return
	player.facing = aim
	_attack_cooldown = weapon.cooldown
	hammer_first_tail=weapon_id==&"axe"
	spear_first_tail=weapon_id==&"spear"
	_effect.begin(weapon_id, aim, weapon.animation, weapon.windup, weapon.range)
	if weapon.windup > 0.0:
		_pending_weapon = weapon_id
		_pending_direction = aim
		_pending_time = weapon.windup
	# Select the pose after the attack's own clock has entered preparation.
	sync_combat_presentation()
	player_attacked.emit()
	if weapon.windup == 0.0:
		player.strike(weapon.range)
		_resolve_attack(weapon_id, aim)
	elif weapon_id == &"bow":
		hit_audio.trigger(CombatAudio.BOW_THIRD_DRAW if bow_cycle.third_next() else CombatAudio.ARCHER_CHARGE)


func _start_sword_stroke(aim: Vector2) -> void:
	player.clear_sword_contact()
	player.facing=aim
	player.swing=0.0
	player_attacked.emit()

func _advance_sword_combo(delta: float) -> void:
	for event in sword_combo.advance(delta,resources,armory.equipped_load()):
		match event.type:
			&"started": _start_sword_stroke(event.aim)
			&"rejected": resource_rejected()
			&"impact":
				if player.hp<=0 or player.mounted or weapon_id!=&"sword" or armory.equipped_family()!=&"sword": continue
				var profile:=weapon_profile(&"sword")
				profile.damage=Weapons.hit_damage(profile,SwordCombo.damage_factor(event.move))
				# Old committed focus saves finish their original narrow attack.
				# New Q uses the front half-circle, one authoritative contact.
				var sweep: bool=event.move==SwordCombo.FOCUS and event.version==SwordSweep.VERSION
				if event.move==SwordCombo.FOCUS:
					_execute_ability(&"sword")
					profile.cone=0.0 if sweep else maxf(0.65,profile.cone)
				player.facing=event.aim
				player.strike(profile.range)
				# The authoritative combo pose replaces the old independent swing animation.
				player.swing=0.0
				var contact_origin := player.global_position
				if sweep:
					_resolve_sword_sweep(event.aim,profile)
				else:
					_resolve_melee(&"sword",event.aim,profile,false,event.move>=3,event.move if event.move<SwordCombo.FOCUS else 0,event.move<SwordCombo.FOCUS)
				sword_contact_resolved.emit(event.move,event.version,contact_origin,event.aim,profile.range,profile.cone)
	_attack_cooldown=sword_combo.remaining()

func can_roll_during_attack() -> bool:
	return not casting.busy() and not guard.active() and not special.active() and not axe_focus_recovering() and not hammer_finish_active() and _pending_weapon==&"" and (not sword_combo.active() or sword_combo.can_roll_cancel())

func commit_roll_cancel() -> void:
	discard_hammer_buffer()
	discard_spear_buffer()
	discard_dagger_buffer()
	# Called only after a valid, funded roll starts. Do not refund stamina,
	# rewind damage or shorten the original remaining attack cooldown.
	if not sword_combo.can_roll_cancel(): return
	_attack_cooldown=sword_combo.remaining()
	sword_combo.reset()
	player.swing=0.0
	sync_combat_presentation()

# Existing effect fields identify the focused post-contact recovery; no
# new saved state or independent damage timer.
func axe_focus_recovering() -> bool:
	return weapon_id==&"axe" and _effect._attack==&"axe" and _effect._tell==0.0 and _effect.time_left>0.0

func axe_movement_factor() -> float:
	if weapon_id!=&"axe": return 1.0
	if hammer_finish_active(): return Hammer.FINISH_LOAD_MOVE if _pending_weapon==&"axe" else Hammer.FINISH_RECOVER_MOVE
	if _pending_weapon==&"axe": return 0.55
	if axe_focus_recovering():
		if is_equal_approx(_effect._duration,Hammer.RECOVERY) and _effect.time_left>Hammer.RECOVERY-Hammer.PLANTED: return 0.0
		return 0.45
	if _effect._attack==&"axe" and _effect.time_left>0.0: return 0.75
	return 1.0

func spear_focus_recovering() -> bool:
	return weapon_id==&"spear" and _effect._attack==&"spear" and _effect._tell==0.0 and _effect.time_left>0.0

func spear_movement_factor() -> float:
	if spear_finish_active(): return Spear.FINISH_MOVE
	if weapon_id==&"spear" and (_pending_weapon==&"spear" or spear_focus_recovering()): return 0.80
	return 1.0

# Dagger's normal attack is immediate and has a 0.15s effect. Focus
# uses a distinct 0.20s recovery in that same saved effect timeline.
func dagger_focus_recovering() -> bool:
	return weapon_id==&"dagger" and _effect._attack==&"dagger" and _effect.time_left>0.0 and (is_equal_approx(_effect._duration,Special.DAGGER_RECOVERY) or is_equal_approx(_effect._duration,Dagger.RECOVERY))

func sword_movement_factor() -> float:
	return SwordCombo.movement_factor(sword_combo.state.move,sword_combo.progress())

func sword_focus_active() -> bool:
	return sword_combo.state.move==SwordCombo.FOCUS

func focus_preparing() -> bool:
	return sword_focus_active() and sword_combo.state.elapsed<SwordCombo.contact_time(SwordCombo.FOCUS,sword_combo.state.period)

func special_title() -> String:
	if weapon_id==&"sword" and not special.active(): return "ضربة مركزة · قوس النصل"
	return Special.DATA.get(weapon_id,{}).get("title","")

func cancel_sword_focus() -> void:
	if not sword_focus_active(): return
	if ability.family==&"sword": ability.cancel()
	sword_combo.reset()
	_attack_cooldown=0.0
	player.swing=0.0
	sync_combat_presentation()

func special_profile(family: StringName) -> Dictionary:
	var definition: Dictionary=Special.DATA[family]
	var profile: Dictionary=weapon_profile(family).duplicate()
	profile.range+=definition.reach_bonus
	profile.damage+=definition.bonus
	profile.cone=definition.cone
	profile.single=definition.single
	if family==&"bow": profile.speed=Projectile.FOCUSED_SPEED
	if family==&"spear":
		profile.tip_start=Special.SPEAR_TIP_START
		profile.tip_bonus=Special.SPEAR_TIP_BONUS
	if family==&"dagger": profile.back_bonus=Special.DAGGER_BACK_BONUS
	return profile

func momentum_training() -> bool:
	return test_enemy_survive or test_enemy_attacks or test_enemy_motion or test_no_cooldown or resources.test_stamina or resources.test_mana or player.test_no_death

func set_momentum_mode(enabled: bool) -> bool:
	if momentum.enabled==enabled: return true
	# Do not relabel a committed action or a projectile already in flight.
	if player.hp<=0 or player.mounted or player.dodging or not can_switch_weapon() or _attack_cooldown>0.0 or not _shots.is_empty(): return false
	if enabled and momentum_training(): return false
	momentum.set_enabled(enabled)
	return true

func _momentum_contact_allowed(threat: Dictionary) -> bool:
	return momentum.enabled and player.hp>0 and not momentum_training() and not road_claims.has(threat.id)

func begin_special(aim: Vector2) -> bool:
	if player_staggered(): return false
	if player.mounted or player.hp<=0 or not Special.DATA.has(weapon_id) or armory.equipped_family()!=weapon_id or not can_switch_weapon() or _attack_cooldown>0.0: return false
	_test_refresh_cooldown()
	if momentum.enabled:
		if not momentum.ready() or momentum_training():
			last_error=&"momentum_low"
			rejected.emit(last_error)
			return false
	elif special.state.cooldown>0.0: return false
	if weapon_id==&"sword":
		var outcome:=sword_combo.request_focus(aim,weapon_profile(weapon_id).cooldown,resources,armory.equipped_load())
		if outcome==&"stamina_low": resource_rejected()
		if outcome!=&"started": return false
		special.start_cooldown(momentum.enabled)
		_fund_ability(&"sword")
		_start_sword_stroke(sword_combo.state.aim)
		_attack_cooldown=sword_combo.remaining()
		sync_combat_presentation()
		return true
	var cost:=Resources.focused_attack_cost(weapon_id,armory.equipped_load())
	if not resources.can_spend_stamina(cost):
		resource_rejected()
		return false
	var version:=Hammer.VERSION if weapon_id==&"axe" else (Spear.SLOW_VERSION if weapon_id==&"spear" else (Dagger.VERSION if weapon_id==&"dagger" else (Special.BOW_PIERCE_VERSION if weapon_id==&"bow" else 1)))
	if not special.begin(weapon_id,aim,version,momentum.enabled): return false
	discard_dagger_buffer()
	resources.spend_stamina(cost)
	_fund_ability(weapon_id)
	player.facing=special.state.direction
	player_attacked.emit()
	if weapon_id==&"bow": hit_audio.trigger(CombatAudio.ARCHER_CHARGE)
	sync_special_view()
	sync_combat_presentation()
	return true

func sync_combat_presentation(roll_t:=0.0) -> void:
	var special_t:=0.0
	if special.active(): special_t=1.0-float(special.state.remaining)/special.windup()
	var attack_time: float=_effect.time_left if _effect._attack==&"sword" else 0.0
	player.set_combat_presentation(weapon_id,attack_time,_effect._duration,_effect._direction,special_t,roll_t)
	player.set_sword_combo_presentation(sword_combo.state.move,sword_combo.progress(),sword_combo.state.aim,sword_combo.state.version)
	# Derived from the authoritative pending/special/effect clocks. No new
	# timer or persisted presentation state, including on save restore.
	if weapon_id==&"bow" and special.active() and special.state.family==&"bow":
		player.set_bow_presentation(&"bow_pierce_draw" if special.bow_pierce_active() else &"archer_red_draw",special.state.direction,special_t)
	elif weapon_id==&"bow" and _pending_weapon==&"bow":
		var action: StringName=&"bow_third_draw" if BowCycle.third_effect(_effect._attack,_effect._duration,_effect._tell) else &"archer_draw"
		player.set_bow_presentation(action,_pending_direction,1.0-_pending_time/maxf(0.001,_effect._tell))
	elif weapon_id==&"bow" and _effect._attack==&"bow" and _effect.time_left>0.0:
		var release_duration:=maxf(0.001,_effect._duration-_effect._tell)
		var action: StringName=&"bow_third_release" if BowCycle.third_effect(_effect._attack,_effect._duration,_effect._tell) else &"archer_release"
		if _effect._tell==0.0: action=&"bow_pierce_release" if is_equal_approx(_effect._duration,0.30) else &"archer_red_release"
		player.set_bow_presentation(action,_effect._direction,1.0-_effect.time_left/release_duration)
	elif weapon_id==&"bow" and not bow_cycle.ready():
		player.set_bow_presentation(&"bow_reload",player.facing,1.0-bow_cycle.reload_left/BowCycle.RELOAD)
	else:
		player.set_bow_presentation(&"",Vector2.ZERO,0.0)
	if weapon_id==&"axe" and special.active() and special.state.family==&"axe":
		if special.hammer_active():
			var remaining: float=special.state.remaining
			if remaining>Hammer.LEAP:
				player.set_axe_presentation(&"hammer_load",special.state.direction,1.0-(remaining-Hammer.LEAP)/Hammer.LOAD)
			else:
				player.set_axe_presentation(&"hammer_leap",special.state.direction,1.0-remaining/Hammer.LEAP)
		else:
			player.set_axe_presentation(&"axe_focus_load",special.state.direction,special_t)
	elif weapon_id==&"axe" and _pending_weapon==&"axe":
		player.set_axe_presentation(&"hammer_finish_load" if hammer_finish_active() else &"axe_load",_pending_direction,1.0-_pending_time/maxf(0.001,_effect._tell))
	elif weapon_id==&"axe" and _effect._attack==&"axe" and _effect.time_left>0.0:
		var settle:=maxf(0.001,_effect._duration-_effect._tell)
		var action: StringName=&"hammer_land" if axe_focus_recovering() and is_equal_approx(_effect._duration,Hammer.RECOVERY) else (&"axe_focus_recover" if axe_focus_recovering() else &"axe_recover")
		if hammer_finish_active(): action=&"hammer_finish_recover"
		player.set_axe_presentation(action,_effect._direction,1.0-_effect.time_left/settle)
	else:
		player.set_axe_presentation(&"",Vector2.ZERO,0.0)
	if weapon_id==&"spear" and special.active() and special.state.family==&"spear":
		player.set_spear_presentation(&"spear_flurry" if special.spear_active() else &"spear_focus_load",special.state.direction,special_t)
	elif weapon_id==&"spear" and _pending_weapon==&"spear":
		player.set_spear_presentation(&"spear_finish_load" if spear_finish_active() else &"spear_load",_pending_direction,1.0-_pending_time/maxf(0.001,_effect._tell))
	elif weapon_id==&"spear" and _effect._attack==&"spear" and _effect.time_left>0.0:
		var settle:=maxf(0.001,_effect._duration-_effect._tell)
		player.set_spear_presentation(&"spear_finish_recover" if spear_finish_active() else (&"spear_focus_recover" if spear_focus_recovering() else &"spear_recover"),_effect._direction,1.0-_effect.time_left/settle)
	else:
		player.set_spear_presentation(&"",Vector2.ZERO,0.0)
	if weapon_id==&"dagger" and special.active() and special.state.family==&"dagger":
		player.set_dagger_presentation(&"dagger_rush" if special.dagger_active() else &"dagger_focus_load",special.state.direction,special_t)
	elif weapon_id==&"dagger" and _effect._attack==&"dagger" and _effect.time_left>0.0:
		var action: StringName=&"dagger_strike"
		var index:=dagger_stroke()
		if index==2: action=&"dagger_left_strike"
		elif index==3: action=&"dagger_crosscut"
		if dagger_focus_recovering(): action=&"dagger_pair_recover" if is_equal_approx(_effect._duration,Dagger.RECOVERY) else &"dagger_focus_recover"
		player.set_dagger_presentation(action,_effect._direction,1.0-_effect.time_left/maxf(0.001,_effect._duration))
	else:
		player.set_dagger_presentation(&"",Vector2.ZERO,0.0)

func sync_special_view() -> void:
	if special.active():
		var family: StringName=special.state.family
		var profile := special_profile(family)
		player.show_special(family,special.state.direction,Hammer.RADIUS if special.hammer_active() else float(profile.range),-1.0 if special.hammer_active() else float(profile.cone))
	else:
		player.show_special(&"",Vector2.ZERO,0.0,0.0)

func _resolve_special(family: StringName, aim: Vector2,version:=1) -> void:
	if player.hp<=0 or player.mounted or family!=weapon_id or armory.equipped_family()!=family: return
	var profile := special_profile(family)
	player.facing=aim
	if family==&"axe" and version==Hammer.VERSION:
		_resolve_hammer_slam(aim,profile)
		return
	if family==&"bow":
		# Launch exactly one physical projectile at committed contact, not
		# a melee ray, a hit during windup or an instant target selection.
		var piercing:=version==Special.BOW_PIERCE_VERSION
		_launch_arrow(aim,profile,piercing)
		var recovery:=0.30 if piercing else Special.BOW_RECOVERY
		_attack_cooldown=recovery
		_effect.begin(&"bow",aim,recovery,0.0,profile.range)
		return
	player.strike(profile.range)
	_resolve_melee(family,aim,profile,Special.DATA[family].pierce_guard,true)
	if family==&"axe":
		_attack_cooldown=Special.AXE_RECOVERY
		_effect.begin(&"axe",aim,Special.AXE_RECOVERY,0.0,profile.range)
		player.swing=0.0
	elif family==&"spear":
		_attack_cooldown=Special.SPEAR_RECOVERY
		_effect.begin(&"spear",aim,Special.SPEAR_RECOVERY,0.0,profile.range)
		player.swing=0.0
	elif family==&"dagger":
		_attack_cooldown=Special.DAGGER_RECOVERY
		_effect.begin(&"dagger",aim,Special.DAGGER_RECOVERY,0.0,profile.range)
		player.swing=0.0

# The leap is physical, on the existing special clock; no invulnerability,
# teleport, target snap, or additional saved movement timer.
func _advance_hammer_leap(delta: float) -> void:
	if not special.hammer_active() or player.hp<=0 or player.mounted or weapon_id!=&"axe": return
	var remaining: float=special.state.remaining
	var left:=Hammer.SPEED*Hammer.leap_time(remaining,maxf(0.0,remaining-delta))
	var heading: Vector2=special.state.direction
	var scene:=get_parent()
	var stream: Variant=scene.get("stream") if scene!=null else null
	while left>Hammer.EPS:
		var amount:=minf(2.0,left)
		var motion:=heading*amount
		var point:=player.global_position+motion
		if not same_space(point,player.global_position): break
		if Cave.contains(player.global_position) and not Cave.contains_floor(point): break
		if stream!=null and not stream.contains_loaded_point(point): break
		if not _try_combat_displacement(player,motion): break
		_execute_ability(&"axe")
		left-=amount
	player.facing=heading
	player.queue_redraw()

# Physical approach on the existing special clock. Small swept steps
# obey the player's terrain/monster collision mask and space boundaries.
func _advance_dagger_approach(delta: float) -> void:
	if not special.dagger_active() or player.hp<=0 or player.mounted or weapon_id!=&"dagger": return
	var remaining: float=special.state.remaining
	var left:=Dagger.SPEED*Dagger.approach_time(remaining,maxf(0.0,remaining-delta))
	var heading: Vector2=special.state.direction
	var scene:=get_parent()
	var stream: Variant=scene.get("stream") if scene!=null else null
	while left>Dagger.EPS:
		var amount:=minf(2.0,left)
		var motion:=heading*amount
		var point:=player.global_position+motion
		if not same_space(point,player.global_position): break
		if Cave.contains(player.global_position) and not Cave.contains_floor(point): break
		if stream!=null and not stream.contains_loaded_point(point): break
		if not _try_combat_displacement(player,motion): break
		_execute_ability(&"dagger")
		left-=amount
	player.face_aim(heading)

func _resolve_dagger_rush(aim: Vector2,hits: Array) -> void:
	if player.hp<=0 or player.mounted or weapon_id!=&"dagger" or armory.equipped_family()!=&"dagger": return
	for index in hits:
		var profile:=special_profile(&"dagger")
		profile.damage=Dagger.damage_part(profile.damage,index)
		if index==1: profile.erase("back_bonus")
		player.face_aim(aim)
		_resolve_melee(&"dagger",aim,profile,false,false)
		if index==2:
			_attack_cooldown=Dagger.RECOVERY
			_effect.begin(&"dagger",aim,Dagger.RECOVERY,0.0,profile.range)
			player.swing=0.0

# Resolve the current nearest physical target on the locked heading at each contact.
func _resolve_spear_flurry(aim: Vector2,hits: Array) -> void:
	if player.hp<=0 or player.mounted or weapon_id!=&"spear" or armory.equipped_family()!=&"spear": return
	for index in hits:
		var profile:=special_profile(&"spear")
		profile.damage=Weapons.hit_damage(weapon_profile(&"spear"),Spear.damage_factor(index))
		if index!=3: profile.erase("tip_bonus")
		profile.bleed=true
		player.facing=aim
		_resolve_melee(&"spear",aim,profile,false,false)
		if index==3:
			_attack_cooldown=Special.SPEAR_RECOVERY
			_effect.begin(&"spear",aim,Special.SPEAR_RECOVERY,0.0,profile.range)
			player.swing=0.0

func clear_spear_bleed(id: StringName) -> void:
	if not spear_bleeds.has(id): return
	spear_bleeds.erase(id)
	for threat in _combat_threats():
		if threat.id==id and is_instance_valid(threat.actor):
			threat.actor.show_spear_bleed(0.0)
			break

func _apply_spear_bleed(threat: Dictionary,actor: MonsterActor) -> void:
	if not Spear.can_bleed(threat.kind) or road_claims.has(threat.id) or spear_bleeds.has(threat.id) or threat.hp<=0: return
	spear_bleeds[threat.id]=Spear.BLEED_DURATION
	actor.show_spear_bleed(Spear.BLEED_DURATION)

func _advance_spear_bleed(threat: Dictionary,delta: float) -> void:
	if not spear_bleeds.has(threat.id): return
	var actor: MonsterActor=threat.actor
	if not is_instance_valid(actor) or actor.hp<=0 or road_claims.has(threat.id) or not same_space(actor.global_position,player.global_position):
		clear_spear_bleed(threat.id)
		return
	var previous: float=spear_bleeds[threat.id]
	var left:=maxf(0.0,previous-delta)
	spear_bleeds[threat.id]=left
	for i in Spear.bleed_ticks(previous,left):
		if actor.hp<=0: break
		# Keep XP, training floor and lifecycle, without impact or AI reaction.
		damage_threat(threat,actor,1,&"spear",Vector2.INF,false,false,0,false,true)
	if left<=Spear.EPS or actor.hp<=0:
		clear_spear_bleed(threat.id)
	else:
		actor.show_spear_bleed(left)

func clear_hammer_stun(id: StringName) -> void:
	if not hammer_stuns.has(id): return
	hammer_stuns.erase(id)
	for threat in _combat_threats():
		if threat.id==id and is_instance_valid(threat.actor):
			threat.actor.show_hammer_stun(0.0)
			break

func _apply_hammer_stun(threat: Dictionary,actor: MonsterActor) -> void:
	var duration:=Hammer.stun_duration(threat.kind)
	if duration<=0.0 or threat.hp<=0 or road_claims.has(threat.id) or hammer_stuns.has(threat.id) or balance.phase(threat.id) in [Balance.STAGGER,Balance.RESIST] or goblin_poise.phase(threat.id) in [GoblinPoise.STAGGER,GoblinPoise.RESIST]: return
	hammer_stuns[threat.id]=duration
	clear_heavy_pursuit(threat)
	threat.windup=0.0
	threat.cooldown=0.0
	threat.lunge=0.0
	threat.step_clock=0.0
	threat.engaged=true
	actor.velocity=Vector2.ZERO
	actor.moving=false
	actor.running=false
	actor.swing=0.0
	actor.stride=0.0
	actor.show_warning(0.0,1.0,threat.aim)
	actor.show_guard(false)
	actor.show_evade(-1.0)
	actor.show_hammer_stun(duration)

func _resolve_hammer_slam(aim: Vector2,profile: Dictionary) -> void:
	var origin:=player.global_position
	# Radial contact is centered on the actual collision-limited landing.
	# Do not hit through walls or move the boss or guild-owned encounter.
	for threat in _combat_threats():
		var actor: MonsterActor=threat.actor
		if not is_instance_valid(actor) or actor.hp<=0 or not same_space(origin,actor.global_position): continue
		if origin.distance_squared_to(actor.global_position)>Hammer.RADIUS*Hammer.RADIUS or _blocked(origin,actor.global_position): continue
		if damage_threat(threat,actor,profile.damage,&"axe",origin,true,true) and actor.hp>0:
			_apply_hammer_stun(threat,actor)
	player.strike(Hammer.RADIUS)
	player.swing=0.0
	_attack_cooldown=Hammer.RECOVERY
	_effect.begin(&"axe",aim,Hammer.RECOVERY,0.0,Hammer.RADIUS)
	hit_audio.trigger(CombatAudio.HAMMER_SLAM)

func setup_arcana(count: int, ids: Array[StringName], in_combat: bool) -> bool:
	if not enhancements.configure(count,ids,in_combat): return false
	arcana_enabled=true
	return true

func activate_enhancement(index: int) -> bool:
	if not arcana_enabled or player.hp<=0 or player.mounted or player_staggered(): return false
	var id:=enhancements.activate(index)
	if id==&"": return false
	var point:=player.global_position+Vector2(0,-9)
	_arcana_cue.flash(point,point,Enhancements.DATA[id].color)
	hit_audio.trigger(id)
	_notify("تفعيل تعزيز "+Enhancements.DATA[id].label)
	return true

func begin_spell(id: StringName, aim: Vector2) -> bool:
	if not arcana_enabled or player.hp<=0 or player.mounted or player.dodging or player_staggered() or not can_switch_weapon() or _attack_cooldown>0.0: return false
	if id==&"mend" and player.hp>=player.max_hp:
		rejected.emit(&"full_health")
		return false
	if not Spells.DATA.has(id): return false
	if not resources.can_spend_mana(Spells.DATA[id].mana):
		rejected.emit(&"mana_low")
		return false
	if not casting.start(id,aim,resources): return false
	player.facing=aim.normalized()
	var point:=player.global_position+AIM_OFFSET
	_arcana_cue.flash(point,point,Spells.DATA[id].color)
	hit_audio.trigger(CombatAudio.SPELL_TELL)
	player_attacked.emit()
	return true

func _interrupt_cast() -> void:
	if casting.interrupt(): _notify("انقطع إلقاء التعويذة.")

func _spell_effect(event: Dictionary) -> void:
	if player.hp<=0 or player.mounted: return
	var rule: Dictionary=Spells.DATA[event.id]
	var origin:=player.global_position
	var end:=origin
	if rule.strategy==&"self_heal":
		player.hp=mini(player.max_hp,player.hp+rule.heal+(int(spell_power.call()) if spell_power.is_valid() else 0))
		player.queue_redraw()
	else:
		end=origin+event.aim*rule.range
		var ray:=PhysicsRayQueryParameters2D.create(origin,end,1)
		ray.hit_from_inside=true
		var wall:=player.get_world_2d().direct_space_state.intersect_ray(ray)
		if not wall.is_empty(): end=wall.position
		var best: Dictionary={}
		var before_wall:=origin.distance_to(end)
		var nearest:=before_wall
		for target in _combat_threats():
			var actor: MonsterActor=target.actor
			if not is_instance_valid(actor) or actor.hp<=0 or road_claims.has(target.id) or not same_space(origin,actor.global_position): continue
			var offset:=actor.global_position-origin
			var forward: float=offset.dot(event.aim)
			if forward<=0.0 or forward>=nearest or absf(offset.cross(event.aim))>actor.body_radius or _blocked(origin,actor.global_position): continue
			best=target
			nearest=forward
		if not best.is_empty():
			end=best.actor.global_position
			var damage: Dictionary=rule.damage.duplicate()
			if spell_power.is_valid(): damage[&"magic"] = int(damage.get(&"magic",0)) + int(spell_power.call())
			if damage_threat(best,best.actor,damage,&"",origin,false,false,0,false,false,true):
				_apply_burn(best)
	_arcana_cue.flash(origin+AIM_OFFSET,end+AIM_OFFSET,rule.color)
	hit_audio.trigger(event.id)

func _apply_burn(target: Dictionary) -> void:
	if target.hp>0 and not road_claims.has(target.id) and not burning.has(target.id):
		burning[target.id]=Statuses.RULES[&"burn"].duration

func _advance_burn(target: Dictionary,delta: float) -> void:
	if not burning.has(target.id): return
	var actor: MonsterActor=target.actor
	if not is_instance_valid(actor) or actor.hp<=0 or road_claims.has(target.id) or not same_space(player.global_position,actor.global_position):
		burning.erase(target.id)
		return
	var old: float=burning[target.id]
	var left:=maxf(0.0,old-delta)
	burning[target.id]=left
	for i in Statuses.ticks(&"burn",old,left):
		if actor.hp<=0: break
		damage_threat(target,actor,{&"fire":1},&"",Vector2.INF,false,false,0,false,true,true)
	if left<=Statuses.EPS or actor.hp<=0: burning.erase(target.id)

func _arcana_step(delta: float) -> void:
	if not arcana_enabled: return
	enhancements.advance(delta)
	var event:=casting.advance(delta)
	if not event.is_empty(): _spell_effect(event)
	var tint:=Color.TRANSPARENT
	for id in enhancements.equipped:
		if enhancements.active(id): tint=tint.lerp(Enhancements.DATA[id].color,0.70)
	if casting.preparing(): tint=Spells.DATA[casting.clock.id].color
	_arcana_cue.advance(delta,tint)

func capture_arcana() -> Dictionary:
	return {} if not arcana_enabled else {"loadout":enhancements.capture(),"cast":casting.clock.duplicate(),"burning":burning.duplicate()}

func restore_arcana(data: Dictionary) -> void:
	arcana_enabled=not data.is_empty()
	enhancements.restore(data.get("loadout",{}))
	casting.clock=data.get("cast",{}).duplicate()
	burning=data.get("burning",{}).duplicate()

static func valid_arcana(data: Variant, threats: Array) -> bool:
	if not data is Dictionary or data.size()!=3 or not Enhancements.valid(data.get("loadout")) or not data.get("cast") is Dictionary or not data.get("burning") is Dictionary: return false
	if not data.cast.is_empty() and not Spells.valid(data.cast): return false
	if data.burning.size()>threats.size(): return false
	for id in data.burning:
		if not id is StringName or not Enhancements._number(data.burning[id],Statuses.RULES[&"burn"].duration) or data.burning[id]<=0.0: return false
		var found:=false
		for t in threats:
			if t.id==id and t.hp>0 and not t.pose.is_empty():
				found=true
				break
		if not found: return false
	return true

func tick(delta: float) -> bool:
	# Age visual reactions once per combat tick, even for stationary/claimed
	# targets. Never advance them with the multiplied world simulation.
	hit_audio.advance(delta)
	balance.advance(&"player",delta)
	bow_cycle.advance(delta)
	player.advance_hit_feedback(delta)
	for target in _combat_threats():
		if not balance.states.is_empty() and balance.states.has(target.id):
			if target.hp<=0 or not is_instance_valid(target.actor) or road_claims.has(target.id):
				balance.states.erase(target.id)
			else: balance.advance(target.id,delta)
			if is_instance_valid(target.actor):
				target.actor.show_stagger(float(balance.states.get(target.id,{}).get("left",0.0)) if balance.phase(target.id)==Balance.STAGGER else 0.0)
		if pursuit_memory.has(target.id):
			var memory: Dictionary=pursuit_memory[target.id]
			memory.left=maxf(0.0,float(memory.left)-delta)
			if memory.left<=0.000001 or target.hp<=0 or not target.engaged or not is_instance_valid(target.actor) or road_claims.has(target.id) or ranged_alerts.has(target.id) or player.hp<=0:
				pursuit_memory.erase(target.id)
		if is_instance_valid(target.actor): target.actor.advance_hit_feedback(delta)
		_advance_spear_bleed(target,delta)
		if not burning.is_empty(): _advance_burn(target,delta)
		if hammer_stuns.has(target.id):
			var left:=float(hammer_stuns[target.id])-delta
			if left<=Hammer.EPS or target.hp<=0 or not is_instance_valid(target.actor) or road_claims.has(target.id):
				clear_hammer_stun(target.id)
			else:
				hammer_stuns[target.id]=left
				target.actor.show_hammer_stun(left)
		if GoblinTactics.is_melee_kind(target.kind):
			if target.hp<=0 or not is_instance_valid(target.actor) or road_claims.has(target.id):
				goblin_poise.clear(target.id)
			else:
				goblin_poise.advance(target.id,delta)
			if is_instance_valid(target.actor):
				target.actor.show_stagger(goblin_poise.remaining(target.id) if goblin_poise.phase(target.id)==GoblinPoise.STAGGER else 0.0)
	if lifecycle != null and not _tower_encounter.active():
		lifecycle.advance(current_hour(), player.global_position)
	if sword_combo.active(): _advance_sword_combo(delta)
	else: _attack_cooldown = maxf(0.0, _attack_cooldown - delta)
	_effect.advance(delta, weapon_id, player.facing)
	sync_weapon_view()
	if _pending_weapon != &"":
		var before:=_pending_time
		_pending_time -= delta
		# Older accepted snapshots may already be at the boundary with a
		# pending strike; settle it once, then clear the same saved field.
		if before<=0.0 or AttackContract.crosses_contact(-before,-_pending_time,0.0):
			_resolve_attack(_pending_weapon, _pending_direction)
			_pending_weapon = &""
	# The first contact must finish before the chain. Skip only the silent
	# cooldown tail, never the first swing or its actual follow-through.
	if not hammer_buffer_aim.is_zero_approx() and _pending_weapon==&"" and _effect.time_left<=Hammer.EPS:
		_start_hammer_finish()
	elif _attack_cooldown<=0.0:
		hammer_first_tail=false
	if not spear_buffer_aim.is_zero_approx() and _pending_weapon==&"" and _effect.time_left<=Spear.EPS:
		_start_spear_finish()
	elif _attack_cooldown<=0.0:
		spear_first_tail=false
	dagger_chain_tail=maxf(0.0,dagger_chain_tail-delta)
	_advance_dagger_buffer()
	_advance_hammer_leap(delta)
	_advance_dagger_approach(delta)
	var committed := special.advance(delta)
	if not committed.is_empty():
		var family: StringName=committed.family
		if player.hp>0 and not player.mounted and weapon_id==family and armory.equipped_family()==family:
			_execute_ability(family)
		if Spear.is_flurry_version(committed.version): _resolve_spear_flurry(committed.direction,committed.hits)
		elif committed.version==Dagger.VERSION: _resolve_dagger_rush(committed.direction,committed.hits)
		else: _resolve_special(committed.family,committed.direction,committed.version)
	if ability.family!=&"" and ability.family!=pending_ability_family(): ability.cancel()
	sync_special_view()
	sync_combat_presentation(player.roll_progress)
	_arcana_step(delta)
	_step_projectiles(delta)
	if test_enemy_attacks and not enemy_shots.is_empty():
		enemy_shots.clear()
		_enemy_view.queue_redraw()
	var hurt := _step_enemy_shots(delta)

	if _tower_encounter.active():
		_tower_encounter.prepare_tick(self, delta)
	for threat in _combat_threats():
		var actor: MonsterActor = threat.actor
		if not is_instance_valid(actor) or actor.hp == 0:
			continue
		if road_claims.has(threat.id):
			if GoblinTactics.is_melee_kind(threat.kind):
				actor.show_guard(false)
				actor.show_evade(-1.0)
			continue
		var tower_enemy := threat.has("tower_role")
		var staggered := balance.phase(threat.id) == Balance.STAGGER or (tower_enemy and goblin_poise.phase(threat.id) == GoblinPoise.STAGGER)
		if hammer_stuns.has(threat.id) or staggered:
			if tower_enemy: _tower_encounter.stunned(threat)
			actor.drive(Vector2.ZERO,0.0,delta)
			threat.position=actor.global_position
			continue
		actor.test_freeze_movement=test_enemy_motion
		if tower_enemy:
			hurt = _tower_encounter.tick_enemy(self, threat, delta) or hurt
		elif test_enemy_attacks:
			_test_passive_enemy(threat,actor,delta)
		else:
			hurt = _tick_threat(threat, actor, delta) or hurt
		actor.test_freeze_movement=false
		if player.hp == 0:
			pursuit_memory.clear()
			_clear_attacks()
			if on_defeat.is_valid():
				on_defeat.call()
			break
	var spear_was_active:=guard.intercepting()
	guard.advance(delta)
	if spear_was_active: sync_guard_view()
	resources.advance(delta)
	_test_refresh_cooldown()
	return hurt


func has_loot_nearby() -> bool:
	return not _find_loot().is_empty()

func ground_loot_hint(show_target := true) -> String:
	var target := _find_loot() if show_target else {}
	var view: Node2D = null if target.is_empty() else target.actor.ground_loot
	if is_instance_valid(_highlighted_loot) and _highlighted_loot != view: _highlighted_loot.highlight(false)
	_highlighted_loot = view
	if not is_instance_valid(view): return ""
	view.highlight(true)
	return "E · جمع " + _loot_names(_loot_items(target))


signal corpse_looted(id: StringName, kind: StringName, region: StringName, generation: int)

func collect_loot() -> bool:
	var threat := _find_loot()
	if threat.is_empty():
		return false
	var resource: StringName = SPECIES[threat.kind].loot
	if not inventory.has(resource):
		return false
	threat.loot = false
	inventory[resource] += 1
	var actor: MonsterActor = threat.actor
	var contents := _loot_names(_loot_items(threat))
	actor.show_loot(false)
	if lifecycle != null:
		corpse_looted.emit(threat.id, threat.kind, threat.region, int(lifecycle.state.lives.get(threat.id, {}).get("generation", -1)))
	if is_instance_valid(hud): hud.notify_pickup("التقطت " + contents)
	inventory_changed.emit()
	return true


func loot_reserve() -> Dictionary:
	var result := {&"gel": 0, &"hide": 0, &"iron_ore": 0}
	for threat in all_threats():
		if threat.loot:
			result[SPECIES[threat.kind].loot] += 1
	return result


func warm_up() -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(144, 82)
	viewport.world_2d = World2D.new()
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(viewport)
	for index in Weapons.IDS.size():
		var effect := WeaponEffect.new()
		var id := Weapons.IDS[index]
		effect.position = Vector2(23.0 + 45.0 * index, 26)
		viewport.add_child(effect)
		effect.advance(0.0, id, Vector2.RIGHT)
		effect.begin(id, Vector2.RIGHT, 0.34, 0.19, 40.0)
		effect.advance(0.23, id, Vector2.RIGHT)
	for index in SPECIES.size():
		var monster := MonsterActor.new()
		monster.kind = SPECIES.keys()[index]
		monster.position = Vector2(19.0 + 34.0 * index, 76)
		viewport.add_child(monster)
		monster.hurt(1)
		monster.show_warning(0.1, 0.2, Vector2.RIGHT)
	# Warm the Compatibility 2D light + batched-triangle shader path
	# in a tiny independent viewport at existing startup warm-up time.
	# No real cave instance, monsters, world clock, or lower game quality.
	var lit:=SubViewport.new()
	lit.size=Vector2i(96,64)
	lit.world_2d=World2D.new()
	lit.render_target_update_mode=SubViewport.UPDATE_ONCE
	add_child(lit)
	var ambient:=CanvasModulate.new()
	ambient.color=Cave.AMBIENT
	lit.add_child(ambient)
	var surface:=Node2D.new()
	lit.add_child(surface)
	surface.draw.connect(func() -> void:
		surface.draw_rect(Rect2(0,0,96,64),Color("#151d1d"))
		RenderingServer.canvas_item_add_triangle_array(surface.get_canvas_item(),PackedInt32Array([0,1,2,0,2,3]),PackedVector2Array([Vector2(8,8),Vector2(88,8),Vector2(88,56),Vector2(8,56)]),PackedColorArray([Color("#535d51"),Color("#535d51"),Color("#535d51"),Color("#535d51")]))
		surface.draw_multiline(PackedVector2Array([Vector2(12,22),Vector2(80,22),Vector2(12,38),Vector2(80,38)]),Color("#4e5850"),2.0))
	lit.add_child(Cave.make_light(Vector2(35,32),Color("#f0c9a5"),0.55,1.2))
	lit.add_child(Cave.make_light(Vector2(65,32),Color("#e9b46e"),0.95,2.2))
	await RenderingServer.frame_post_draw
	viewport.queue_free()
	lit.queue_free()


# For the guardian, the existing saved species-specific step_clock is a
# discrete attack mode: 0 before the first tell, 1 sweep, 2 radial slam,
# 3 long narrow stone thrust. The old modes and timing remain compatible.
# The mode stays locked through windup, strike and recovery, including save/resume.
const GUARDIAN_ESCALATION_HP := GuardianTactics.ESCALATION_HP
static func guardian_profile(mode: float) -> Dictionary:
	return GuardianTactics.profile(mode,SPECIES[&"guardian"])

# Share the actual wall/floor/leash rule with the charge preview.
func _guardian_charge_blocked(threat: Dictionary,actor: MonsterActor,origin: Vector2,motion: Vector2) -> bool:
	var destination:=origin+motion
	var transform:=actor.global_transform
	transform.origin=origin
	return not Cave.contains_floor(destination) or destination.distance_to(threat.home)>movement_leash(threat) or actor.test_move(transform,motion)

func _guardian_cue_travel(threat: Dictionary,actor: MonsterActor,delta: float) -> float:
	# Same bounded steps as the live rush at the normal combat tick.
	# Cap work during unusual frame deltas; never predict through a wall.
	var dt:=clampf(delta,1.0/60.0,GuardianTactics.CHARGE_TIME)
	var elapsed:=0.0
	var distance:=0.0
	while elapsed<GuardianTactics.CHARGE_TIME-GuardianTactics.EPS:
		var step_time:=minf(dt,GuardianTactics.CHARGE_TIME-elapsed)
		var motion: Vector2=threat.aim*GuardianTactics.CHARGE_SPEED*step_time
		var origin: Vector2=actor.global_position+threat.aim*distance
		if _guardian_charge_blocked(threat,actor,origin,motion): break
		distance+=motion.length()
		elapsed+=step_time
	return distance

func _refresh_guardian_cue(threat: Dictionary,actor: MonsterActor,profile: Dictionary,delta: float,force:=false) -> void:
	actor.guardian_cue_refresh=maxf(0.0,actor.guardian_cue_refresh-delta)
	if not force and actor.guardian_cue_refresh>0.0: return
	var travel:=_guardian_cue_travel(threat,actor,delta) if threat.step_clock==GuardianTactics.CHARGE else 0.0
	var samples:=GuardianTactics.cue_points(threat.step_clock,threat.aim,profile.reach,profile.cone,travel)
	var points:=PackedVector2Array()
	for point in samples:
		var anchor:=GuardianTactics.cue_anchor(threat.step_clock,point,threat.aim,travel)
		var target:=actor.global_position+point
		# Same static obstruction test as actual damage; no cracks on
		# the other side of cave walls or in non-walkable floor cells.
		if Cave.contains_floor(target) and not _blocked(actor.global_position+anchor,target):
			points.append(point)
	actor.show_guardian_cue(points,travel)
	actor.guardian_cue_refresh=0.12

func _tick_guardian(threat: Dictionary, actor: MonsterActor, delta: float) -> bool:
	var base: Dictionary = SPECIES[&"guardian"]
	var target := player.global_position
	var offset := target-actor.global_position
	var facing := offset.normalized() if not offset.is_zero_approx() else actor.facing
	var eligible: bool = _response_target(threat,actor,target)
	threat.cooldown = maxf(0.0,threat.cooldown-delta)
	if threat.cooldown<=GuardianTactics.EPS: threat.cooldown=0.0
	if not eligible:
		_return_home(threat,actor,base.speed,delta)
		return false
	actor.show_guardian(threat.step_clock,GuardianTactics.charge_progress(threat),threat.cooldown)
	if threat.windup > 0.0:
		var locked := guardian_profile(threat.step_clock)
		threat.windup = maxf(0.0,threat.windup-delta)
		if threat.windup<=GuardianTactics.EPS: threat.windup=0.0
		actor.facing=threat.aim
		actor.show_warning(threat.windup,locked.tell,threat.aim)
		actor.drive(Vector2.ZERO,0.0,delta)
		threat.position = actor.global_position
		if threat.windup>0.0:
			_refresh_guardian_cue(threat,actor,locked,delta)
			return false
		if threat.step_clock==GuardianTactics.CHARGE:
			# A fully announced, physically moving attack. Its direction
			# was locked at the start of the tell, never follows input.
			threat.lunge=GuardianTactics.CHARGE_TIME
			actor.show_guardian(threat.step_clock,0.0,0.0)
			hit_audio.trigger(CombatAudio.GUARDIAN_RUSH)
			return false
		if threat.step_clock==GuardianTactics.SLAM: hit_audio.trigger(CombatAudio.GUARDIAN_SLAM)
		var hurt:=_impact(threat,actor,locked)
		actor.show_guardian(threat.step_clock,-1.0,threat.cooldown)
		return hurt
	if threat.step_clock==GuardianTactics.CHARGE and threat.lunge>0.0:
		return _step_guardian_charge(threat,actor,delta)
	# A committed opening cannot be canceled by losing line of sight.
	# Only the explicit world/territory disengage above can release it.
	if threat.cooldown > 0.0:
		actor.drive(Vector2.ZERO,0.0,delta)
		threat.position = actor.global_position
		return false
	var detection: float = response_radius(threat) if threat.engaged else base.detect
	if offset.length() > detection or _blocked(actor.global_position,target):
		_return_home(threat,actor,base.speed,delta)
		return false
	if not threat.engaged:
		_notify("حارس الصخر — راقب المطرقة وحركة جسده، ثم هاجم أثناء تعافيه.")
	threat.engaged = true
	var next_mode:=GuardianTactics.choose(threat.step_clock,threat.hp,offset.length())
	var attack:=guardian_profile(next_mode)
	if offset.length() <= attack.reach:
		threat.step_clock = next_mode
		threat.windup = attack.tell
		threat.aim = facing
		actor.warning_range = attack.reach
		actor.warning_cone = attack.cone
		actor.facing = facing
		actor.drive(Vector2.ZERO,0.0,delta)
		actor.show_guardian(next_mode,-1.0,0.0)
		actor.show_warning(threat.windup,attack.tell,facing)
		_refresh_guardian_cue(threat,actor,attack,delta,true)
		if next_mode==GuardianTactics.CHARGE: hit_audio.trigger(CombatAudio.GUARDIAN_WINDUP)
	else:
		_approach(threat,actor,attack,facing,offset.length(),delta)
	threat.position = actor.global_position
	return false

func _finish_guardian_charge(threat: Dictionary,actor: MonsterActor) -> void:
	threat.lunge=0.0
	threat.cooldown=GuardianTactics.CHARGE_RECOVERY
	actor.velocity=Vector2.ZERO
	actor.moving=false
	actor.facing=threat.aim
	actor.strike()
	actor.show_guardian(GuardianTactics.CHARGE,-1.0,threat.cooldown)
	threat.position=actor.global_position

func _step_guardian_charge(threat: Dictionary,actor: MonsterActor,delta: float) -> bool:
	var origin:=actor.global_position
	var motion: Vector2=threat.aim*GuardianTactics.CHARGE_SPEED*minf(delta,threat.lunge)
	# Swept collision and floor/leash bounds. Stop at the first wall
	# instead of sliding around it or chasing the player after commitment.
	if _guardian_charge_blocked(threat,actor,origin,motion):
		_finish_guardian_charge(threat,actor)
		hit_audio.trigger(CombatAudio.GUARDIAN_SLAM)
		return false
	actor.drive(threat.aim,motion.length()/maxf(delta,GuardianTactics.EPS),delta)
	actor.facing=threat.aim
	threat.position=actor.global_position
	threat.lunge=maxf(0.0,threat.lunge-delta)
	if threat.lunge<=GuardianTactics.EPS: threat.lunge=0.0
	var closest:=Geometry2D.get_closest_point_to_segment(player.global_position,origin,actor.global_position)
	# First actual contact ends the attack. No repeated damage on overlap;
	# the same directional block and real movement rules apply.
	var hit: bool=player.hp>0 and closest.distance_to(player.global_position)<=GuardianTactics.CHARGE_RADIUS and not _blocked(closest,player.global_position)
	if hit:
		var toward:=closest-player.global_position
		if toward.length_squared()<0.01: toward=-Vector2(threat.aim)
		receive_player_hit({&"crush":1,&"magic":1},toward,false,true,5)
		_finish_guardian_charge(threat,actor)
		return true
	if threat.lunge<=0.0:
		_finish_guardian_charge(threat,actor)
	else:
		actor.show_guardian(GuardianTactics.CHARGE,GuardianTactics.charge_progress(threat),0.0)
	return false

static func goblin_profile(mode: float,kind: StringName=&"goblin") -> Dictionary:
	return GoblinTactics.profile(SPECIES[kind],mode)

func _nearby_goblin_committed(threat: Dictionary) -> bool:
	for other in all_threats():
		if other.id==threat.id or not GoblinTactics.is_melee_kind(other.kind) or other.hp<=0 or road_claims.has(other.id): continue
		var actor: MonsterActor=other.actor
		if not is_instance_valid(actor) or not same_space(player.global_position,actor.global_position): continue
		if actor.global_position.distance_to(player.global_position)>GoblinTactics.GROUP_DISTANCE: continue
		# Never revoke an existing attack, only gate a new one.
		if other.windup>0.0 or actor.swing>0.0 or other.step_clock==GoblinTactics.CHAIN_PENDING: return true
	return false

func _move_goblin(threat: Dictionary, actor: MonsterActor, facing: Vector2, distance: float, intent: StringName, delta: float) -> void:
	var base: Dictionary=SPECIES[threat.kind]
	var speed:=GoblinTactics.speed(intent,distance,base.speed)
	var ordinary:=speed
	if intent==&"chase": speed=_ranged_approach_speed(threat,distance,speed)
	var heading:=Vector2.ZERO
	for candidate in GoblinTactics.directions(intent,facing,threat.step_clock):
		var motion:=candidate*speed*delta
		var destination:=actor.global_position+motion
		if not _terrain_allowed(threat,destination) or destination.distance_to(threat.home)>movement_leash(threat): continue
		if threat.region==Cave.REGION_ID and ranged_alerts.has(threat.id) and not Cave.contains_floor(destination): continue
		if actor.test_move(actor.global_transform,motion): continue
		heading=candidate
		break
	if heading.is_zero_approx() and intent==&"chase":
		if ranged_alerts.has(threat.id):
			heading=_ranged_heading(threat,actor,facing,speed,delta)
		elif _ordinary_pursuit_supported(threat):
			heading=_ordinary_pursuit_heading(threat,actor,facing,speed,delta)
	actor.drive(heading,speed,delta)
	if speed>ordinary: actor.running=actor.moving
	actor.facing=facing
	actor.queue_redraw()
	threat.position=actor.global_position

func _goblin_path_clear(threat: Dictionary,actor: MonsterActor,motion: Vector2) -> bool:
	var end:=actor.global_position+motion
	if not _terrain_allowed(threat,end) or end.distance_to(threat.home)>movement_leash(threat): return false
	if threat.region==Cave.REGION_ID and not Cave.contains_floor(end): return false
	if actor.test_move(actor.global_transform,motion): return false
	# Monster feet collide with terrain, not the player's body. Avoid
	# deliberately selecting a maneuver through the player.
	var nearest:=Geometry2D.get_closest_point_to_segment(player.global_position,actor.global_position,end)
	return nearest.distance_to(player.global_position)>=15.0 or end.distance_to(player.global_position)>actor.global_position.distance_to(player.global_position)

func _goblin_maneuver_heading(threat: Dictionary,actor: MonsterActor,facing: Vector2,withdraw: bool) -> Vector2:
	var side:=facing.orthogonal()*(-1.0 if GoblinTactics.attack_mode(threat.step_clock)==GoblinTactics.HEAVY else 1.0)
	var candidates: Array[Vector2]=[]
	var speed:=GoblinTactics.WITHDRAW_SPEED if withdraw else GoblinTactics.FLANK_SPEED
	if withdraw: candidates.assign([-facing,(-facing+side*0.5).normalized(),(-facing-side*0.5).normalized()])
	else: candidates.assign([(side+facing*0.30).normalized(),(-side+facing*0.30).normalized(),side,-side])
	for heading in candidates:
		if _goblin_path_clear(threat,actor,heading*speed*(GoblinTactics.MANEUVER_END-GoblinTactics.RECOVERY_REST)): return heading
	return Vector2.ZERO

func _start_goblin_attack(threat: Dictionary,actor: MonsterActor,mode: float,facing: Vector2,delta: float) -> void:
	threat.step_clock=mode
	threat.cooldown=0.0
	if not GoblinTactics.can_remember_hit(mode): threat.lunge=0.0
	var attack:=goblin_profile(mode,threat.kind)
	threat.windup=attack.tell
	threat.aim=facing
	actor.warning_range=attack.reach
	actor.warning_cone=attack.cone
	actor.show_guard(false)
	actor.show_evade(-1.0)
	actor.facing=facing
	actor.drive(Vector2.ZERO,0.0,delta)
	actor.show_warning(threat.windup,attack.tell,facing)
	threat.position=actor.global_position

# Same committed movement in clear sight and temporary occlusion.
# Its heading, movement window, speed and contact safety are unchanged.
func _advance_goblin_rush(threat: Dictionary,actor: MonsterActor,previous_cooldown: float,delta: float) -> void:
	var heading: Vector2=threat.aim
	var travel:=GoblinTactics.RUSH_SPEED*GoblinTactics.rush_time(previous_cooldown,threat.cooldown)
	if travel<=0.0 or not _goblin_path_clear(threat,actor,heading*travel): travel=0.0
	actor.drive(heading if travel>0.0 else Vector2.ZERO,travel/maxf(delta,GoblinTactics.EPS),delta)
	actor.running=actor.moving and travel>0.0
	actor.facing=heading
	actor.queue_redraw()
	threat.position=actor.global_position

## Continue only a previously chosen recovery posture/motion; no target selection.
func _advance_goblin_recovery_motion(threat: Dictionary,actor: MonsterActor,facing: Vector2,previous_cooldown: float,delta: float) -> bool:
	var bracing:=GoblinTactics.guard_window(threat)
	actor.show_guard(bracing)
	var evade:=GoblinTactics.evade_progress(threat)
	actor.show_evade(evade)
	if evade>=0.0:
		# A real, bounded collision-aware step, away from the committed aim.
		# A wall or leash blocks travel rather than granting invulnerability.
		var heading:=GoblinTactics.evade_direction(threat.aim)
		var travel:=GoblinTactics.EVADE_SPEED*GoblinTactics.evade_motion_time(threat.step_clock,previous_cooldown,threat.cooldown)
		var movement:=heading*travel
		var destination:=actor.global_position+movement
		if not _terrain_allowed(threat,destination) or destination.distance_to(threat.home)>movement_leash(threat) or actor.test_move(actor.global_transform,movement):
			travel=0.0
		actor.drive(heading if travel>0.0 else Vector2.ZERO,travel/maxf(delta,0.000001),delta)
		actor.facing=threat.aim
		actor.queue_redraw()
		threat.position=actor.global_position
		return true
	if bracing:
		actor.drive(Vector2.ZERO,0.0,delta)
		actor.facing=threat.aim
		actor.queue_redraw()
		threat.position=actor.global_position
		return true
	if GoblinTactics.maneuver_active(threat.step_clock,threat.cooldown):
		# Locked heading and bounded travel, even if the player changes
		# direction. A blocked next step ends motion, never teleports.
		var travel:=GoblinTactics.maneuver_speed(threat.step_clock)*GoblinTactics.maneuver_time(threat.step_clock,previous_cooldown,threat.cooldown)
		var heading: Vector2=threat.aim
		if travel<=0.0 or not _goblin_path_clear(threat,actor,heading*travel): travel=0.0
		actor.drive(heading if travel>0.0 else Vector2.ZERO,travel/maxf(delta,0.000001),delta)
		actor.facing=facing
		actor.queue_redraw()
		threat.position=actor.global_position
		return true
	return false

func _tick_goblin(threat: Dictionary, actor: MonsterActor, delta: float) -> bool:
	if goblin_poise.phase(threat.id)==GoblinPoise.STAGGER:
		actor.drive(Vector2.ZERO,0.0,delta)
		threat.position=actor.global_position
		return false
	var base: Dictionary=SPECIES[threat.kind]
	var target:=player.global_position
	var offset:=target-actor.global_position
	var distance:=offset.length()
	var facing:=offset.normalized() if not offset.is_zero_approx() else actor.facing
	var previous_cooldown: float=threat.cooldown
	threat.cooldown=maxf(0.0,threat.cooldown-delta)
	threat.lunge=maxf(0.0,threat.lunge-delta)
	var eligible: bool=_response_target(threat,actor,target)
	if not eligible:
		_return_home(threat,actor,base.speed,delta)
		return false
	var attack:=goblin_profile(threat.step_clock,threat.kind)
	if threat.windup>0.0:
		actor.show_guard(false)
		actor.show_evade(-1.0)
		# Both modes commit their aim, timing and reach when announced.
		threat.windup=maxf(0.0,threat.windup-delta)
		actor.show_warning(threat.windup,attack.tell,threat.aim)
		actor.drive(Vector2.ZERO,0.0,delta)
		threat.position=actor.global_position
		if threat.windup>0.0: return false
		# Legacy in-flight saves finish their exact old quick attack.
		if threat.step_clock==GoblinTactics.LEGACY: threat.step_clock=GoblinTactics.QUICK
		var connected: bool=_impact(threat,actor,attack)
		# One follow-up at most: confirmed first quick contact, close
		# exposed player, no recent-hit or poise pressure.
		var chain_ok: bool=connected and threat.step_clock==GoblinTactics.QUICK and player.hp>0 and distance<=25.0 and player.velocity.length()<24.0 and not player.dodging and player.sword_guard_direction.is_zero_approx() and threat.hp>=4 and threat.lunge<=GoblinTactics.EPS and goblin_poise.phase(threat.id)==&""
		if chain_ok and _goblin_select(threat,GoblinUtility.chain_scores(true))==GoblinUtility.CHAIN:
			threat.step_clock=GoblinTactics.CHAIN_PENDING
			threat.cooldown=GoblinTactics.CHAIN_GAP
			threat.lunge=0.0
		return connected
	var detection: float=response_radius(threat) if threat.engaged else base.detect
	if distance>detection:
		_return_home(threat,actor,base.speed,delta)
		return false
	if _blocked(actor.global_position,target):
		if not _search_last_seen(threat,actor,base,delta,previous_cooldown): _return_home(threat,actor,base.speed,delta)
		return false
	threat.engaged=true
	_remember_pursuit(threat,target)
	# Only score at established decision points. The current tell, first
	# recovery and committed guard/evade/maneuver cannot be reconsidered.
	var closing_speed:=player.velocity.dot(-facing)
	var front:=player.facing.dot(-facing)>=0.5
	var health:=float(threat.hp)/float(base.hp)
	var group_busy: bool=_nearby_goblin_committed(threat)
	var opening: bool=player.visible_sword_opening(-facing) and not group_busy and goblin_poise.phase(threat.id)==&""
	# A movement-only burst keeps its locked heading, no contact damage.
	if threat.step_clock==GoblinTactics.RUSH and threat.cooldown>0.0:
		_advance_goblin_rush(threat,actor,previous_cooldown,delta)
		return false
	if threat.step_clock==GoblinTactics.CHAIN_PENDING:
		if threat.cooldown>0.0:
			actor.drive(Vector2.ZERO,0.0,delta)
			threat.position=actor.global_position
			return false
		# Full new tell with a newly locked direction; never free damage.
		if not group_busy and distance<=GoblinTactics.FOLLOW_REACH:
			_start_goblin_attack(threat,actor,GoblinTactics.FOLLOWUP,facing,delta)
		else:
			threat.step_clock=GoblinTactics.FOLLOWUP
			threat.cooldown=GoblinTactics.FOLLOW_COOLDOWN
			actor.drive(Vector2.ZERO,0.0,delta)
			threat.position=actor.global_position
		return false
	var recent_ready:=GoblinTactics.can_react_to_hit(threat,distance)
	var recovery_ready: bool=GoblinTactics.pending(threat.step_clock) and not GoblinTactics.in_recovery(threat.step_clock,threat.cooldown,attack) and threat.cooldown>0.0
	if recent_ready or recovery_ready:
		var early: bool=recovery_ready and GoblinTactics.elapsed(threat.step_clock,threat.cooldown)<=GoblinTactics.RECOVERY_REST+0.04
		var closing:=closing_speed>GoblinTactics.PURSUIT_SPEED
		var escape:=GoblinTactics.evade_direction(facing)*GoblinTactics.EVADE_DISTANCE
		var clear_escape:=early and distance<=GoblinTactics.escape_distance(closing) and _goblin_path_clear(threat,actor,escape)
		var flank:=Vector2.ZERO
		var withdraw:=Vector2.ZERO
		if early and not front and not closing and distance>=24.0 and distance<=44.0:
			flank=_goblin_maneuver_heading(threat,actor,facing,false)
		if early and health<=0.43 and front and distance>=24.0 and distance<=43.0:
			withdraw=_goblin_maneuver_heading(threat,actor,facing,true)
		var scores:=GoblinUtility.recovery_scores(distance,health,closing,front,recent_ready,clear_escape,not flank.is_zero_approx(),not withdraw.is_zero_approx(),early,opening)
		var choice:=_goblin_select(threat,scores)
		if choice==GoblinUtility.COUNTER:
			_start_goblin_attack(threat,actor,GoblinTactics.FOLLOWUP,facing,delta)
			return false
		threat.step_clock=GoblinUtility.recovery_mode(threat.step_clock,choice)
		if choice==GoblinUtility.REACTIVE:
			threat.lunge=GoblinTactics.REACTIVE_GUARD_TIME
			threat.aim=facing
		elif choice in [GoblinUtility.GUARD,GoblinUtility.EVADE]:
			threat.lunge=0.0
			threat.aim=facing
		elif choice in [GoblinUtility.FLANK,GoblinUtility.WITHDRAW]:
			threat.lunge=0.0
			threat.aim=flank if choice==GoblinUtility.FLANK else withdraw
		# PRESS retains any valid recent-hit memory, as in the old system.
	if _advance_goblin_recovery_motion(threat,actor,facing,previous_cooldown,delta): return false
	if threat.cooldown<=0.0 and not group_busy and distance<=base.reach:
		var scores:=GoblinUtility.attack_scores(threat.step_clock,distance,health,closing_speed,front,opening)
		var choice:=_goblin_select(threat,scores)
		_start_goblin_attack(threat,actor,GoblinUtility.attack_mode(threat.step_clock,choice),facing,delta)
		return false
	if threat.cooldown<=0.0 and not group_busy and threat.step_clock!=GoblinTactics.RUSH and distance>=56.0 and distance<=96.0 and GoblinTactics.rush_pressure(threat.kind,closing_speed):
		# At the near edge of the pursuit band the full 48px would end
		# inside the player's clearance radius. Permit a shorter useful
		# approach; each actual motion step still checks the real body.
		var clear_distance:=minf(GoblinTactics.RUSH_DISTANCE,distance-18.0)
		var path_clear: bool=_goblin_path_clear(threat,actor,facing*clear_distance)
		var scores:=GoblinUtility.pursuit_scores(threat.step_clock,distance,closing_speed,path_clear,threat.kind)
		if _goblin_select(threat,scores)==GoblinUtility.RUSH:
			threat.step_clock=GoblinTactics.RUSH
			threat.cooldown=GoblinTactics.RUSH_COOLDOWN
			threat.lunge=0.0
			threat.aim=facing
			actor.drive(Vector2.ZERO,0.0,delta)
			actor.facing=facing
			threat.position=actor.global_position
			return false
	var intent:=GoblinTactics.motion(threat.step_clock,threat.cooldown,distance,group_busy,attack)
	_move_goblin(threat,actor,facing,distance,intent,delta)
	return false

# First ranged slice is deliberately limited to the two cave archers.
# Keep the existing surface/road profile and all projectile custody.
func _cave_archer_motion_clear(threat: Dictionary,actor: MonsterActor,motion: Vector2,target: Vector2) -> bool:
	var destination:=actor.global_position+motion
	return Cave.contains_floor(destination) and destination.distance_to(threat.home)<=movement_leash(threat) and not actor.test_move(actor.global_transform,motion) and not _blocked(destination,target)

func _tick_cave_archer(threat: Dictionary,actor: MonsterActor,delta: float) -> bool:
	var base: Dictionary=SPECIES[&"archer"]
	var target:=player.global_position
	var offset:=target-actor.global_position
	var distance:=offset.length()
	var facing:=offset.normalized() if not offset.is_zero_approx() else actor.facing
	threat.cooldown=maxf(0.0,threat.cooldown-delta)
	if threat.cooldown<=ArcherTactics.EPS: threat.cooldown=0.0
	if not _response_target(threat,actor,target):
		_return_home(threat,actor,ArcherTactics.MOVE_SPEED,delta)
		return false
	var profile:=ArcherTactics.profile(threat.step_clock,base)
	if threat.windup>0.0:
		# Committed draw/kick: no tracking or switching to another attack.
		threat.windup=maxf(0.0,threat.windup-delta)
		if threat.windup<=ArcherTactics.EPS: threat.windup=0.0
		actor.facing=threat.aim
		actor.warning_range=profile.reach
		actor.warning_cone=profile.cone
		actor.show_warning(threat.windup,profile.tell,threat.aim)
		actor.drive(Vector2.ZERO,0.0,delta)
		threat.position=actor.global_position
		if threat.windup>0.0: return false
		if threat.step_clock==ArcherTactics.KICK: return _archer_kick(threat,actor,profile)
		return _impact(threat,actor,profile)
	if threat.lunge>0.0 and ArcherTactics.evade_mode(threat.step_clock):
		var previous: float=threat.lunge
		threat.lunge=maxf(0.0,previous-delta)
		if threat.lunge<=ArcherTactics.EPS: threat.lunge=0.0
		var travel:=ArcherTactics.evade_motion(previous,threat.lunge)
		var heading: Vector2=threat.aim if travel>0.0 and _cave_archer_motion_clear(threat,actor,threat.aim*travel,target) else Vector2.ZERO
		actor.drive(heading,travel/maxf(delta,ArcherTactics.EPS),delta)
		actor.facing=facing
		actor.show_evade(ArcherTactics.evade_progress(threat))
		actor.queue_redraw()
		threat.position=actor.global_position
		return false
	actor.show_evade(-1.0)
	var detection: float=response_radius(threat) if threat.engaged else base.detect
	if distance>detection or _blocked(actor.global_position,target):
		_return_home(threat,actor,ArcherTactics.MOVE_SPEED,delta)
		return false
	threat.engaged=true
	if threat.cooldown<=0.0 and distance<=_ranged_attack_reach(threat,float(base.reach)):
		threat.step_clock=ArcherTactics.choose(threat.step_clock,distance)
		profile=ArcherTactics.profile(threat.step_clock,base)
		threat.windup=profile.tell
		threat.aim=facing
		actor.facing=facing
		actor.warning_range=profile.reach
		actor.warning_cone=profile.cone
		actor.drive(Vector2.ZERO,0.0,delta)
		actor.show_warning(threat.windup,profile.tell,facing)
		if ArcherTactics.red_mode(threat.step_clock): hit_audio.trigger(CombatAudio.ARCHER_CHARGE)
		threat.position=actor.global_position
		return false
	var closing:=player.velocity.dot(-facing)>18.0
	if ArcherTactics.can_evade(threat.step_clock,threat.cooldown,distance,closing,base):
		var travel: float=(ArcherTactics.EVADE_MOVE_START-ArcherTactics.EVADE_MOVE_END)*ArcherTactics.EVADE_SPEED
		for candidate in ArcherTactics.directions(&"retreat",facing):
			if not _cave_archer_motion_clear(threat,actor,candidate*travel,target): continue
			threat.step_clock=ArcherTactics.RED_EVADE if ArcherTactics.red_mode(threat.step_clock) else ArcherTactics.NORMAL_EVADE
			threat.aim=candidate
			threat.lunge=ArcherTactics.EVADE_TIME
			actor.drive(Vector2.ZERO,0.0,delta)
			actor.show_evade(0.0)
			threat.position=actor.global_position
			return false
	# The kick's reach is not the ranged movement band.
	var intent:=ArcherTactics.intent(threat.cooldown,distance,profile)
	var speed:=ArcherTactics.speed(intent,ArcherTactics.MOVE_SPEED)
	if intent==&"approach": speed=_ranged_approach_speed(threat,distance,speed)
	var heading:=Vector2.ZERO
	for candidate in ArcherTactics.directions(intent,facing):
		if not _cave_archer_motion_clear(threat,actor,candidate*speed*delta,target): continue
		heading=candidate
		break
	if heading.is_zero_approx() and intent==&"approach" and ranged_alerts.has(threat.id):
		heading=_ranged_heading(threat,actor,facing,speed,delta)
	actor.drive(heading,speed,delta)
	actor.facing=facing
	actor.queue_redraw()
	threat.position=actor.global_position
	return false

func _archer_kick(threat: Dictionary,actor: MonsterActor,profile: Dictionary) -> bool:
	threat.cooldown=profile.cooldown
	actor.strike()
	var offset:=player.global_position-actor.global_position
	var distance:=offset.length()
	if distance>profile.reach or not same_space(player.global_position,actor.global_position) or _blocked(actor.global_position,player.global_position): return false
	var away:=offset.normalized() if distance>0.01 else Vector2(threat.aim)
	if away.dot(threat.aim)<profile.cone: return false
	# The same held directional sword guard can stop the shove, at one
	# ordinary block cost; a physical sidestep/roll leaves the locked cone.
	if weapon_id==&"sword" and armory.equipped_family()==&"sword" and not player.mounted and guard.deflect(-away):
		if resources.spend_block(1):
			hit_audio.trigger(HitFeedback.ARMOR)
			return true
		guard.break_guard()
		player.show_sword_guard(false,Vector2.ZERO)
	# Small swept collision-tested displacement, no damage, teleport,
	# extra stun or wall crossing. Retain the original world position if
	# the next step would leave valid cave floor.
	var unit:=away*4.0
	for i in range(int(ArcherTactics.PUSH_DISTANCE/4.0)):
		if not Cave.contains_floor(player.global_position+unit): break
		if not _try_combat_displacement(player,unit): break
	hit_audio.trigger(HitFeedback.NORMAL)
	return true

func _test_passive_enemy(threat: Dictionary,actor: MonsterActor,delta: float) -> void:
	pursuit_memory.erase(threat.id)
	ranged_alerts.erase(threat.id)
	# Suppress only player-facing local attacks, not road/guild combat.
	# Movement remains independent; the other switch can freeze it.
	clear_heavy_pursuit(threat)
	threat.windup=0.0
	threat.lunge=0.0
	threat.cooldown=0.0
	threat.step_clock=0.0
	actor.swing=0.0
	actor.show_warning(0.0,1.0,threat.aim)
	actor.show_guard(false)
	actor.show_evade(-1.0)
	if threat.kind==&"guardian": actor.show_guardian(0.0,-1.0,0.0)
	if goblin_poise.phase(threat.id)==GoblinPoise.STAGGER:
		actor.drive(Vector2.ZERO,0.0,delta)
		threat.position=actor.global_position
		return
	var base: Dictionary=SPECIES[threat.kind]
	var target:=player.global_position
	var offset:=target-actor.global_position
	var distance:=offset.length()
	var detection: float=response_radius(threat) if threat.engaged else base.detect
	if not same_space(target,actor.global_position) or target.distance_to(threat.home)>base.leash or not _terrain_allowed(threat,target) or distance>detection or _blocked(actor.global_position,target):
		_return_home(threat,actor,base.speed,delta)
		return
	threat.engaged=true
	var facing:=offset.normalized() if distance>0.01 else actor.facing
	var approach:=distance>float(base.reach)*0.8
	actor.drive(facing if approach else Vector2.ZERO,base.speed if approach else 0.0,delta)
	actor.facing=facing
	actor.queue_redraw()
	threat.position=actor.global_position

# Preserve older wounded defender behavior for pre-existing engagements.
# Only a real surviving arrow hit opts a local enemy into the wider
# response. Detection still uses the ordinary radius before that hit.
static func edge_defender(kind: StringName) -> bool:
	return kind in [&"slime",&"bear",&"armored"]

func response_radius(threat: Dictionary) -> float:
	var profile: Dictionary=SPECIES[threat.kind]
	if ranged_alerts.has(threat.id): return RANGED_RESPONSE_RADIUS
	if edge_defender(threat.kind) and threat.engaged and threat.hp<profile.hp:
		return float(profile.leash)+float(profile.reach)
	return float(profile.leash)

func movement_leash(threat: Dictionary) -> float:
	if threat.has("tower_role"): return _tower_encounter.navigation.bounds.size.length()
	return RANGED_RESPONSE_RADIUS if ranged_alerts.has(threat.id) else float(SPECIES[threat.kind].leash)

func _response_target(threat: Dictionary,actor: MonsterActor,target: Vector2) -> bool:
	if not same_space(target,actor.global_position): return false
	if target.distance_to(threat.home)>response_radius(threat): return false
	# Physical geometry and loaded terrain, not the immutable home ID,
	# determine local exterior awareness. Keep the original ranged radius.
	if ranged_alerts.has(threat.id):
		return target.distance_to(actor.global_position)<=RANGED_RESPONSE_RADIUS and (_world_stream()==null or _terrain_allowed(threat,target))
	return _terrain_allowed(threat,target)

# This first slice deliberately leaves cave/guardian/archer and the
# separate long-range arrow-alert contract alone.
func _ordinary_pursuit_supported(threat: Dictionary) -> bool:
	return threat.region!=Cave.REGION_ID and PURSUIT_MEMORY_SECONDS.has(threat.kind) and not ranged_alerts.has(threat.id) and not road_claims.has(threat.id) and not test_enemy_attacks and not test_enemy_motion

static func _pursuit_point_in_bounds(threat: Dictionary,point: Vector2, projected_bounds := Rect2()) -> bool:
	# No new pursuit into villages or across unloaded/illegal terrain.
	var region := position_region(threat.region, point, projected_bounds)
	return point.is_finite() and (TERRITORIES.has(region) or region == ArtTerrain.ID or (projected_bounds.has_area() and region != &"")) \
		and point.distance_to(threat.home)<=float(SPECIES[threat.kind].leash)

func _remember_pursuit(threat: Dictionary,target: Vector2) -> void:
	if not _ordinary_pursuit_supported(threat) or not _pursuit_point_in_bounds(threat,target,_projected_bounds(threat)):
		pursuit_memory.erase(threat.id)
		return
	# The caller has just verified the actual line of sight. No hidden
	# target position or future input is stored or used for steering.
	pursuit_memory[threat.id]={"point":target,"left":float(PURSUIT_MEMORY_SECONDS[threat.kind])}

func _projected_detour_heading(threat: Dictionary,actor: MonsterActor,goal: Vector2,speed: float,delta: float) -> Vector2:
	var step:=speed*delta
	if step<=0.0 or not goal.is_finite(): return Vector2.ZERO
	var leash := movement_leash(threat)
	var home: Vector2=threat.home
	var offset: Vector2=goal-home
	var destination: Vector2=home+offset.normalized()*leash if offset.length()>leash else goal
	var bounds := _projected_bounds(threat)
	var allowed := func(point: Vector2) -> bool:
		return bounds.has_point(point) and point.distance_squared_to(home) <= leash * leash + 0.01 \
			and _terrain_allowed(threat, point)
	if not bool(allowed.call(destination)): return Vector2.ZERO
	# Reuse the bounded swept detour (one blocker, or two merged static
	# blockers) so a wide footprint is rounded by its corner instead of
	# stalling or oscillating on one-step diagonals.
	var waypoint: Vector2=ReturnNavigation.waypoint(actor,destination,actor.body_radius,allowed)
	if not waypoint.is_finite(): return Vector2.ZERO
	var vector:=waypoint-actor.global_position
	if vector.length_squared()<0.0001: return Vector2.ZERO
	var heading:=vector.normalized()
	var motion := heading * step
	if _ranged_step_clear(threat,actor,motion): return heading
	return Vector2.ZERO

func _ordinary_pursuit_heading(threat: Dictionary,actor: MonsterActor,heading: Vector2,speed: float,delta: float,goal := Vector2.INF) -> Vector2:
	if heading.is_zero_approx() or speed<=0.0: return Vector2.ZERO
	# Projected regions route around the complete blocker when the direct
	# step is obstructed. Legacy regions keep their original short probes.
	if goal.is_finite() and _projected_bounds(threat).has_area():
		var direct:=heading*speed*delta
		if _pursuit_point_in_bounds(threat,actor.global_position+direct,_projected_bounds(threat)) and _ranged_step_clear(threat,actor,direct):
			return heading
		var detour:=_projected_detour_heading(threat,actor,goal,speed,delta)
		if not detour.is_zero_approx(): return detour
	# Keep a clear direct step exactly as before. Only when obstructed,
	# try four short legal alternatives, in a deterministic order.
	var side:=heading.orthogonal()
	for candidate in [heading,(heading+side).normalized(),(heading-side).normalized(),side,-side]:
		var motion: Vector2=candidate*speed*delta
		if not _pursuit_point_in_bounds(threat,actor.global_position+motion,_projected_bounds(threat)): continue
		if _ranged_step_clear(threat,actor,motion): return candidate
	return Vector2.ZERO

func _search_last_seen(threat: Dictionary,actor: MonsterActor,profile: Dictionary,delta: float,previous_cooldown:=0.0) -> bool:
	if not threat.engaged or not _ordinary_pursuit_supported(threat) or not pursuit_memory.has(threat.id): return false
	var memory: Dictionary=pursuit_memory[threat.id]
	var goal: Vector2=memory.point
	if float(memory.left)<=0.0 or not _pursuit_point_in_bounds(threat,goal,_projected_bounds(threat)) or not _terrain_allowed(threat,goal): return false
	# A goblin rush is movement only, not a new attack. Finish the
	# existing locked burst while memory is valid, never retarget it.
	# No refresh of the observation, reset of cooldown or new strike.
	if GoblinTactics.is_melee_kind(threat.kind) and threat.step_clock==GoblinTactics.RUSH and threat.cooldown>0.0:
		_advance_goblin_rush(threat,actor,previous_cooldown,delta)
		return true
	# A finite observation survives ordinary recovery. The caller already
	# aged the real cooldown; never refresh memory, retarget, or score a
	# new attack/reaction from the hidden player's position. Preserve
	# already committed goblin guard/evade/maneuver and the locked aim.
	# Goblin lunge here is hit/brace memory, not a traveling attack.
	if threat.cooldown>0.0 and threat.windup<=0.0 and not HeavyPursuit.active(threat) and (threat.lunge<=0.0 or GoblinTactics.is_melee_kind(threat.kind)):
		if not GoblinTactics.is_melee_kind(threat.kind) or not _advance_goblin_recovery_motion(threat,actor,actor.facing,previous_cooldown,delta):
			actor.drive(Vector2.ZERO,0.0,delta)
			threat.position=actor.global_position
		return true
	# Active strikes/heavy pursuit keep their existing contract. A
	# hidden pending chain cannot initiate a fresh tell.
	if threat.windup>0.0 or threat.lunge>0.0 or HeavyPursuit.active(threat): return false
	if GoblinTactics.is_melee_kind(threat.kind) and threat.step_clock==GoblinTactics.CHAIN_PENDING: return false
	var offset:=goal-actor.global_position
	var speed:=minf(float(profile.speed),offset.length()/maxf(delta,0.000001))
	# Slime keeps its native hopping cadence. Reaching the remembered
	# point without reacquiring sight means waiting for memory to expire.
	if threat.kind==&"slime":
		threat.step_clock=fposmod(threat.step_clock+delta,0.62)
		speed=minf(90.0,offset.length()/maxf(delta,0.000001)) if threat.step_clock<0.21 else 0.0
	var heading:=_ordinary_pursuit_heading(threat,actor,offset.normalized(),speed,delta,goal) if offset.length()>2.0 else Vector2.ZERO
	if GoblinTactics.is_melee_kind(threat.kind):
		actor.show_guard(false)
		actor.show_evade(-1.0)
	actor.drive(heading,speed,delta)
	threat.position=actor.global_position
	return true

static func valid_pursuit_memory(data: Variant,threats: Array,claimed: Dictionary,alerts: Dictionary,projected_bounds := Rect2()) -> bool:
	if not data is Dictionary or data.is_empty() or data.size()>threats.size(): return false
	for id in data:
		if typeof(id)!=TYPE_STRING_NAME or claimed.has(id) or alerts.has(id): return false
		var memory: Variant=data[id]
		if not memory is Dictionary or memory.size()!=2 or not memory.get("point") is Vector2: return false
		if typeof(memory.get("left"))!=TYPE_FLOAT or not is_finite(memory.left) or memory.left<=0.0: return false
		var found:=false
		for threat in threats:
			if threat.id!=id: continue
			found=threat.region!=Cave.REGION_ID and PURSUIT_MEMORY_SECONDS.has(threat.kind) and threat.engaged and threat.hp>0 and not threat.pose.is_empty() and _pursuit_point_in_bounds(threat,memory.point,projected_bounds) and float(memory.left)<=float(PURSUIT_MEMORY_SECONDS.get(threat.kind,0.0))
			break
		if not found: return false
	return true

func _ranged_approach_speed(threat: Dictionary,distance: float,ordinary: float) -> float:
	if not ranged_alerts.has(threat.id) or not RANGED_APPROACH_SPEEDS.has(threat.kind) or ordinary<=0.0: return ordinary
	var threshold:=ArcherTactics.ARROW_RANGE if threat.kind==&"archer" else 100.0
	if distance<=threshold: return ordinary
	return maxf(ordinary,float(RANGED_APPROACH_SPEEDS[threat.kind]))

func _ranged_attack_reach(threat: Dictionary,ordinary: float) -> float:
	# The enemy arrow already travels this far; do not extend the projectile.
	return maxf(ordinary,ArcherTactics.ARROW_RANGE) if threat.kind==&"archer" and ranged_alerts.has(threat.id) else ordinary

func _ranged_step_clear(threat: Dictionary,actor: MonsterActor,motion: Vector2) -> bool:
	var end:=actor.global_position+motion
	return _terrain_allowed(threat,end) and end.distance_to(threat.home)<=movement_leash(threat) and (threat.region!=Cave.REGION_ID or Cave.contains_floor(end)) and _terrain_step_clear(actor.global_position, end) and not actor.test_move(actor.global_transform,motion)

func _ranged_heading(threat: Dictionary,actor: MonsterActor,heading: Vector2,speed: float,delta: float) -> Vector2:
	if heading.is_zero_approx() or speed<=0.0: return Vector2.ZERO
	# At a physical edge/wall, take a legal diagonal or lateral step
	# instead of standing still or pretending the projectile missed.
	var side:=heading.orthogonal()
	for candidate in [heading,(heading+side).normalized(),(heading-side).normalized(),side,-side,-heading]:
		if _ranged_step_clear(threat,actor,candidate*speed*delta): return candidate
	return Vector2.ZERO

static func valid_ranged_alerts(data: Variant,threats: Array,claimed: Dictionary) -> bool:
	if not data is Dictionary or data.is_empty() or data.size()>threats.size(): return false
	for id in data:
		if typeof(id)!=TYPE_STRING_NAME or typeof(data[id])!=TYPE_BOOL or not data[id] or claimed.has(id): return false
		var found:=false
		for threat in threats:
			if threat.id!=id: continue
			found=threat.engaged and threat.hp>0 and threat.hp<SPECIES[threat.kind].hp and threat.position.distance_to(threat.home)<=RANGED_RESPONSE_RADIUS+1.0
			break
		if not found: return false
	return true

static func ordinary_attack_phase(threat: Dictionary) -> StringName:
	return AttackContract.phase(float(threat.windup),float(threat.lunge),float(threat.cooldown))

func _tick_threat(threat: Dictionary, actor: MonsterActor, delta: float) -> bool:
	if threat.kind == &"guardian": return _tick_guardian(threat,actor,delta)
	if GoblinTactics.is_melee_kind(threat.kind): return _tick_goblin(threat,actor,delta)
	if threat.kind == &"archer" and threat.region==Cave.REGION_ID: return _tick_cave_archer(threat,actor,delta)
	var profile: Dictionary = SPECIES[threat.kind]
	var target := player.global_position
	var offset := target - actor.global_position
	var distance := offset.length_squared()
	var limit:=response_radius(threat)
	var eligible: bool = _response_target(threat,actor,target)
	var facing := offset.normalized() if not offset.is_zero_approx() else actor.facing

	threat.cooldown = maxf(0.0, threat.cooldown - delta)
	if threat.kind == &"armored": actor.show_guard(not HeavyPursuit.active(threat) and threat.windup <= 0.0 and threat.cooldown <= 0.35)
	if not eligible:
		_return_home(threat, actor, profile.speed, delta)
		return false
	if HeavyPursuit.active(threat): return _tick_heavy_pursuit(threat,actor,profile,delta)
	var phase:=ordinary_attack_phase(threat)
	if phase==AttackContract.EXECUTION:
		return _wolf_lunge(threat, actor, profile, delta)
	if phase==AttackContract.WINDUP:
		var before: float=threat.windup
		threat.windup = AttackContract.countdown(before,delta)
		actor.show_warning(threat.windup, profile.tell, threat.aim)
		actor.drive(Vector2.ZERO, 0.0, delta)
		if not AttackContract.crosses_contact(-before,-float(threat.windup),0.0):
			return false
		if threat.kind == &"wolf":
			threat.lunge = 0.13
			actor.strike()
			return false
		return _impact(threat, actor, profile)

	var detection: float = limit if threat.engaged else profile.detect
	if distance > detection * detection:
		_return_home(threat, actor, profile.speed, delta)
		return false
	if _blocked(actor.global_position,target):
		if not _search_last_seen(threat,actor,profile,delta): _return_home(threat,actor,profile.speed,delta)
		return false

	threat.engaged = true
	_remember_pursuit(threat,target)
	var ranged_gap:=ranged_alerts.has(threat.id) and HeavyPursuit.can_close_ranged_gap(threat.kind,sqrt(distance))
	if threat.cooldown<=0.0 and (HeavyPursuit.can_start(threat.kind,sqrt(distance),player.velocity.dot(facing)) or ranged_gap):
		# Visible retreat OR a surviving confirmed arrow injury can open
		# the existing readable rush. No change to damage, travel, tell,
		# recovery, committed direction or ordinary unalerted behavior.
		_start_heavy_pursuit(threat,actor,profile,facing,delta)
		return false
	var attack_reach:=_ranged_attack_reach(threat,float(profile.reach))
	var within_reach: bool = distance <= attack_reach * attack_reach
	if threat.kind == &"archer" and distance < 90.0 * 90.0:
		# A corner is not permanent immunity: retreat if possible, otherwise
		# shoot after the same readable, locked-direction windup.
		within_reach = not _can_retreat(threat, actor, facing, delta)
	if within_reach and threat.cooldown <= 0.0:
		actor.facing = facing
		actor.drive(Vector2.ZERO, 0.0, delta)
		threat.windup = profile.tell
		threat.aim = facing
		actor.show_warning(threat.windup, profile.tell, facing)
	else:
		_approach(threat, actor, profile, facing, sqrt(distance), delta)
	threat.position = actor.global_position
	return false


func clear_heavy_pursuit(threat: Dictionary) -> void:
	if not HeavyPursuit.active(threat): return
	threat.step_clock=0.0
	threat.windup=0.0
	threat.lunge=0.0
	threat.cooldown=0.0
	if is_instance_valid(threat.actor):
		var actor: MonsterActor=threat.actor
		var profile: Dictionary=SPECIES[threat.kind]
		actor.warning_range=profile.reach
		actor.warning_cone=profile.cone
		actor.show_warning(0.0,1.0,threat.aim)
		actor.show_pursuit(threat)
		actor.show_guard(false)

func _start_heavy_pursuit(threat: Dictionary,actor: MonsterActor,base: Dictionary,heading: Vector2,delta: float) -> void:
	var attack:=HeavyPursuit.profile(threat.kind,base)
	threat.step_clock=HeavyPursuit.MODE
	threat.windup=attack.tell
	threat.lunge=0.0
	threat.cooldown=0.0
	threat.aim=heading
	actor.facing=heading
	actor.show_guard(false)
	actor.warning_range=attack.reach
	actor.warning_cone=attack.cone
	actor.drive(Vector2.ZERO,0.0,delta)
	actor.show_warning(threat.windup,attack.tell,heading)
	actor.show_pursuit(threat)
	threat.position=actor.global_position

# Only called by the real moving phase of wolf and heavy attacks.
# Stop one legal advance at its present position, using that attack's
# existing recovery. No synthetic damage, stun, reward or hidden radius.
func _try_spear_intercept(threat: Dictionary,actor: MonsterActor,motion: Vector2,delta: float,recovery: float) -> bool:
	if weapon_id!=&"spear" or armory.equipped_family()!=&"spear" or not guard.intercepting() or player.hp<=0 or player.mounted or player.dodging: return false
	if threat.kind not in [&"wolf",&"bear",&"armored"] or not AttackContract.permits_interruption(ordinary_attack_phase(threat),AttackContract.EXECUTION) or threat.windup>0.0 or not threat.engaged or actor.hp<=0 or road_claims.has(threat.id): return false
	if threat.kind!=&"wolf" and not HeavyPursuit.active(threat): return false
	if not same_space(actor.global_position,player.global_position): return false
	var offset:=actor.global_position-player.global_position
	var reach:=float(weapon_profile(&"spear").range)
	if not Guard.intercept_contact(guard.state.direction,offset,motion,reach): return false
	if _blocked(player.global_position,actor.global_position) or not _ranged_step_clear(threat,actor,motion): return false
	threat.lunge=0.0
	threat.cooldown=recovery
	actor.drive(Vector2.ZERO,0.0,delta)
	actor.running=false
	actor.show_warning(0.0,1.0,threat.aim)
	if HeavyPursuit.active(threat): actor.show_pursuit(threat)
	threat.position=actor.global_position
	var locked_aim: Vector2=guard.state.direction
	guard.cancel()
	player.show_sword_guard(false,Vector2.ZERO)
	player.show_brace_contact(-offset,locked_aim)
	hit_audio.trigger(HitFeedback.ARMOR)
	_notify("اعتراض الرمح — توقف الاندفاع.")
	return true

func _tick_heavy_pursuit(threat: Dictionary,actor: MonsterActor,base: Dictionary,delta: float) -> bool:
	var attack:=HeavyPursuit.profile(threat.kind,base)
	var spec: Dictionary=HeavyPursuit.DATA[threat.kind]
	var heading: Vector2=threat.aim
	actor.facing=heading
	actor.show_guard(false)
	if threat.windup>0.0:
		threat.windup=maxf(0.0,threat.windup-delta)
		if threat.windup<=HeavyPursuit.EPS: threat.windup=0.0
		actor.drive(Vector2.ZERO,0.0,delta)
		actor.show_warning(threat.windup,attack.tell,heading)
		if threat.windup==0.0: threat.lunge=spec.travel
		actor.show_pursuit(threat)
		threat.position=actor.global_position
		return false
	if threat.lunge>0.0:
		var time:=minf(delta,float(threat.lunge))
		var amount:=float(spec.speed)*time
		var target:=player.global_position
		var offset:=target-actor.global_position
		var clearance:=actor.body_radius+7.0
		# Stop short of the actual body only if it lies in our path.
		# No lateral correction, no turning to follow the player.
		var ahead:=offset.dot(heading)
		var lateral:=absf(offset.cross(heading))
		var stopped:=false
		if ahead>=0.0 and lateral<clearance:
			var free:=maxf(0.0,ahead-sqrt(maxf(0.0,clearance*clearance-lateral*lateral)))
			if free<=amount:
				amount=free
				stopped=true
		var motion:=heading*amount
		var destination:=actor.global_position+motion
		var blocked: bool=not _terrain_allowed(threat,destination) or destination.distance_to(threat.home)>movement_leash(threat) or (threat.region==Cave.REGION_ID and not Cave.contains_floor(destination)) or actor.test_move(actor.global_transform,motion)
		if blocked: amount=0.0
		if not blocked and _try_spear_intercept(threat,actor,motion,delta,float(attack.cooldown)): return false
		actor.drive(heading if amount>0.0 else Vector2.ZERO,amount/maxf(delta,HeavyPursuit.EPS),delta)
		actor.facing=heading
		actor.running=actor.moving and amount>0.0
		threat.position=actor.global_position
		threat.lunge=maxf(0.0,float(threat.lunge)-delta)
		if stopped or blocked or threat.lunge<=HeavyPursuit.EPS:
			threat.lunge=0.0
			threat.cooldown=attack.cooldown
			actor.running=false
			var hit:=false
			if not blocked: hit=_impact(threat,actor,attack)
			actor.show_pursuit(threat)
			return hit
		actor.show_pursuit(threat)
		return false
	# A full committed recovery is stationary, exposed and interruptible
	# by the existing hammer stun. No immediate chained pursuit.
	actor.drive(Vector2.ZERO,0.0,delta)
	threat.position=actor.global_position
	if threat.cooldown<=HeavyPursuit.EPS: clear_heavy_pursuit(threat)
	else: actor.show_pursuit(threat)
	return false

func _wolf_lunge(threat: Dictionary, actor: MonsterActor, profile: Dictionary, delta: float) -> bool:
	var aim: Vector2 = threat.aim
	var clearance := aim.dot(player.global_position - actor.global_position) - actor.body_radius - 7.0
	var speed := clampf(clearance / delta, 0.0, 138.0)
	if ranged_alerts.has(threat.id) and not _ranged_step_clear(threat,actor,aim*speed*delta): speed=0.0
	elif _world_stream()!=null and threat.region!=Cave.REGION_ID:
		var next:=actor.global_position+aim*speed*delta
		if not _terrain_allowed(threat,next) or (position_region(threat.region,next,_projected_bounds(threat))!=threat.region and next.distance_to(threat.home)>movement_leash(threat)): speed=0.0
	if _try_spear_intercept(threat,actor,aim*speed*delta,delta,float(profile.cooldown)): return false
	actor.drive(aim if speed > 0.0 else Vector2.ZERO, speed, delta)
	threat.position = actor.global_position
	var before: float=threat.lunge
	threat.lunge = AttackContract.countdown(before,delta)
	return _impact(threat, actor, profile) if AttackContract.crosses_contact(-before,-float(threat.lunge),0.0) else false


func _impact(threat: Dictionary, actor: MonsterActor, profile: Dictionary) -> bool:
	if not _can_contact_player(actor): return false
	threat.cooldown = profile.cooldown
	actor.strike()
	if threat.kind == &"archer":
		if enemy_shots.size() < 32:
			var charged: bool=threat.region==Cave.REGION_ID and ArcherTactics.red_mode(threat.step_clock)
			enemy_shots.append({"owner": threat.id, "generation": lifecycle.state.lives[threat.id].generation if lifecycle != null else 0,
				"position": actor.global_position + AIM_OFFSET, "direction": threat.aim, "range_left": ArcherTactics.ARROW_RANGE, "damage": 2 if charged else 1})
			if charged: hit_audio.trigger(CombatAudio.ARCHER_RELEASE)
		return false
	var offset := player.global_position - actor.global_position
	var connected: bool = _can_contact_player(actor) and offset.length_squared() <= profile.reach * profile.reach
	connected = connected and offset.normalized().dot(threat.aim) >= profile.cone
	if connected and not _blocked(actor.global_position, player.global_position):
		receive_player_hit(profile.damage,-offset,profile.cone<0.0,true,0,
			&"pierce" if threat.kind==&"wolf" else &"crush")
		return true
	return false


func _approach(threat: Dictionary, actor: MonsterActor, profile: Dictionary, facing: Vector2,
	distance: float, delta: float
) -> void:
	var heading := facing if distance > profile.reach else Vector2.ZERO
	var speed: float = profile.speed
	match threat.kind:
		&"archer":
			heading = -facing if distance < 90.0 else (facing if distance > 145.0 else Vector2.ZERO)
		&"armored":
			if threat.cooldown <= 0.35: speed = 22.0
		&"slime":
			threat.step_clock = fposmod(threat.step_clock + delta, 0.62)
			speed = 90.0 if threat.step_clock < 0.21 else 0.0
		&"bear":
			if threat.cooldown > 0.71:
				heading = Vector2.ZERO
	if speed == 0.0:
		heading = Vector2.ZERO
	var ordinary:=speed
	# Only actual forward approach is accelerated, never retreat, rest,
	# windup, committed rush or recovery. Guard remains directional.
	if heading.dot(facing)>0.9: speed=_ranged_approach_speed(threat,distance,speed)
	if ranged_alerts.has(threat.id):
		heading=_ranged_heading(threat,actor,heading,speed,delta)
	else:
		var destination := actor.global_position + heading * speed * delta
		if not _terrain_allowed(threat,destination) or destination.distance_squared_to(threat.home) > profile.leash * profile.leash:
			heading = Vector2.ZERO
		elif _ordinary_pursuit_supported(threat) and heading.dot(facing)>0.9 and speed>0.0 and (not _terrain_step_clear(actor.global_position, destination) or actor.test_move(actor.global_transform,heading*speed*delta)):
			heading=_ordinary_pursuit_heading(threat,actor,heading,speed,delta,player.global_position)
	actor.drive(heading, speed, delta)
	if speed>ordinary: actor.running=actor.moving
	if threat.kind == &"archer" or (threat.kind==&"armored" and ranged_alerts.has(threat.id)):
		actor.facing = facing
		actor.queue_redraw()

func _can_retreat(threat: Dictionary, actor: MonsterActor, facing: Vector2, delta: float) -> bool:
	var motion: Vector2 = -facing * SPECIES[&"archer"].speed * delta
	var destination := actor.global_position + motion
	return _terrain_allowed(threat,destination) and destination.distance_to(threat.home) <= movement_leash(threat) \
		and not actor.test_move(actor.global_transform, motion)

func sync_weapon_view() -> void:
	if weapon_id == &"": return
	var profile := weapon_profile(weapon_id)
	# Keep blade size the same, extend only the ordinary strike contact.
	_effect.set_reach(profile.range)
	player.strike_reach = Dagger.normal_profile(profile).range if weapon_id==&"dagger" else profile.range

func player_threatened() -> bool:
	for threat in _combat_threats():
		if threat.hp > 0 and threat.engaged and not road_claims.has(threat.id): return true
	for shot in enemy_shots:
		if shot.position.distance_squared_to(player.position + AIM_OFFSET) < 250.0 * 250.0: return true
	return casting.busy() or sword_combo.active() or special.active() or _pending_weapon != &"" or _attack_cooldown > 0.0 or not _shots.is_empty()


func _return_home(threat: Dictionary, actor: MonsterActor, speed: float, delta: float) -> void:
	var was_arrow_alert:=ranged_alerts.has(threat.id)
	ranged_alerts.erase(threat.id)
	pursuit_memory.erase(threat.id)
	clear_heavy_pursuit(threat)
	if GoblinTactics.is_melee_kind(threat.kind):
		goblin_decisions.erase(threat.id)
		actor.show_guard(false)
		actor.show_evade(-1.0)
	if actor.physical_archer: actor.show_evade(-1.0)
	if threat.kind==&"guardian":
		if threat.lunge>0.0: threat.cooldown=GuardianTactics.CHARGE_RECOVERY
		actor.show_guardian(threat.step_clock,-1.0,0.0)
	if threat.windup > 0.0:
		actor.show_warning(0.0, 1.0, threat.aim)
		threat.windup = 0.0
	threat.engaged = false
	threat.lunge = 0.0
	if threat.kind != &"guardian" and not actor.physical_archer: threat.step_clock = 0.0
	var to_home: Vector2 = threat.home - actor.global_position
	if to_home.length_squared() > 0.2:
		var heading:=to_home.normalized()
		var travel_speed:=minf(speed,to_home.length()/delta)
		# A visitor may outlive the loading window of its home. Move
		# directly toward home while the approach is clear, then rest
		# at the temporary gate instead of searching sideways along it.
		# Ordinary obstacle avoidance resumes when the home is mounted.
		var stream: Variant=_world_stream()
		var waiting_for_home: bool=stream!=null and threat.region!=Cave.REGION_ID and not stream.loaded.has(threat.region)
		if waiting_for_home:
			var motion:=heading*travel_speed*delta
			if not _terrain_allowed(threat,actor.global_position+motion) or actor.test_move(actor.global_transform,motion):
				heading=Vector2.ZERO
				travel_speed=0.0
		# Extended pursuit may finish beyond the old patrol radius.
		# Return using the same bounded collision-aware alternative
		# steps, without using the cleared alert to keep chasing.
		elif actor.global_position.distance_to(threat.home)>float(SPECIES[threat.kind].leash):
			var toward_home:=heading
			heading=Vector2.ZERO
			for candidate in [toward_home,toward_home.rotated(PI*0.25),toward_home.rotated(-PI*0.25),toward_home.orthogonal(),-toward_home.orthogonal()]:
				var motion: Vector2=candidate*travel_speed*delta
				var end:=actor.global_position+motion
				if not _terrain_allowed(threat,end) or (threat.region==Cave.REGION_ID and not Cave.contains_floor(end)) or actor.test_move(actor.global_transform,motion): continue
				heading=candidate
				break
		if not waiting_for_home and not was_arrow_alert and _ordinary_pursuit_supported(threat) and actor.global_position.distance_to(threat.home)<=float(SPECIES[threat.kind].leash):
			# Inspect the complete body route to home, not just the next
			# short step: a locally clear diagonal can lead straight back
			# to the same long obstruction. No change to clear return gait.
			var allowed:=func(point: Vector2) -> bool: return _pursuit_point_in_bounds(threat,point,_projected_bounds(threat)) and _terrain_allowed(threat,point)
			var waypoint: Vector2=ReturnNavigation.waypoint(actor,threat.home,actor.body_radius,allowed)
			if waypoint.is_finite() and waypoint!=threat.home:
				var offset:=waypoint-actor.global_position
				heading=offset.normalized()
				travel_speed=minf(travel_speed,offset.length()/delta)
			elif not waypoint.is_finite() and actor.test_move(actor.global_transform,heading*travel_speed*delta):
				heading=Vector2.ZERO
			# A failed complete path may still permit a short safe advance,
			# never a step into forbidden/unloaded territory or beyond leash.
			if not ReturnNavigation.segment_allowed(actor.global_position,actor.global_position+heading*travel_speed*delta,allowed):
				heading=Vector2.ZERO
		if _world_stream()!=null and threat.region!=Cave.REGION_ID and not _terrain_allowed(threat,actor.global_position+heading*travel_speed*delta): heading=Vector2.ZERO
		actor.drive(heading,travel_speed,delta)
	elif actor.moving or actor.flash > 0.0 or actor.swing > 0.0:
		actor.drive(Vector2.ZERO, 0.0, delta)
	threat.position = actor.global_position


func _resolve_attack(id: StringName, aim: Vector2) -> void:
	var weapon: Dictionary = weapon_profile(id)
	if id==&"dagger" and Dagger.stroke(_effect._attack,_effect._duration)==3:
		weapon=Dagger.normal_profile(weapon,3)
		player.strike(weapon.range)
		player.swing=0.0
		_resolve_melee(id,aim,weapon,false,false,0,true)
		return
	if id==&"spear" and Spear.finish_effect(_effect._attack,_effect._duration):
		weapon=Spear.finish_profile(weapon)
		player.strike(weapon.range)
		player.swing=0.0
		_resolve_melee(id,aim,weapon,false,false,0,true)
		return
	if id==&"axe" and Hammer.finish_effect(_effect._attack,_effect._duration):
		weapon=Hammer.finish_profile(weapon)
		player.strike(weapon.range)
		player.swing=0.0
		_resolve_melee(id,aim,weapon,false,true,0,true)
		return
	if id == &"bow":
		var third:=BowCycle.third_effect(_effect._attack,_effect._duration,_effect._tell)
		if not bow_cycle.release(): return
		if third: weapon=weapon.duplicate(); weapon.damage+=BowCycle.BONUS
		_launch_arrow(aim,weapon,false,third)
		return
	_resolve_melee(id,aim,weapon,false,false,0,true)

func _launch_arrow(aim: Vector2, profile: Dictionary,piercing:=false,third:=false) -> void:
	var arrow := Projectile.new()
	arrow.piercing=piercing
	arrow.third=third
	arrow.direction=aim
	arrow.damage=profile.damage
	arrow.speed=profile.speed
	arrow.range_left=profile.range
	add_child(arrow)
	arrow.global_position=player.global_position+AIM_OFFSET
	_configure_arrow(arrow)
	arrow.reset_physics_interpolation()
	_shots.append(arrow)
	hit_audio.trigger(CombatAudio.BOW_THIRD_RELEASE if third else CombatAudio.ARCHER_RELEASE)

func _configure_arrow(arrow: Projectile) -> void:
	if _uses_art_terrain(player.global_position):
		arrow.art_terrain = art_terrain
		arrow.launch_height = art_terrain.height_at(player.global_position) + Projectile.ART_HURT_HEIGHT

# Take the eligible contact set before pushing anyone. Each target is
# damaged once by the existing progression/armor path; no wall bonus.
func _resolve_sword_sweep(aim: Vector2,profile: Dictionary) -> void:
	var targets: Array[Dictionary]=[]
	var origin:=player.global_position
	for threat in _combat_threats():
		var actor: MonsterActor=threat.actor
		if not is_instance_valid(actor) or actor.hp<=0 or not _can_contact_player(actor): continue
		if SwordSweep.contains(actor.global_position-origin,aim,profile.range) and not _blocked(origin,actor.global_position):
			targets.append(threat)
	for threat in targets:
		var actor: MonsterActor=threat.actor
		if not is_instance_valid(actor) or actor.hp<=0: continue
		if damage_threat(threat,actor,profile.damage,&"sword",origin,false,true) and actor.hp>0 and not road_claims.has(threat.id):
			var direction: Vector2=(actor.global_position-origin).normalized()
			_push_sword_target(threat,actor,direction if not direction.is_zero_approx() else aim)

func _push_sword_target(threat: Dictionary,actor: MonsterActor,direction: Vector2) -> void:
	# One contact displacement, not an unsaved velocity/status timer. The
	# terrain and leash bound every step; bodies cannot cross solid walls.
	# Preserve enemy attack clocks: displacement is not a poise break.
	var distance:=SwordSweep.push_distance(threat.kind)
	if distance<=0.0 or direction.is_zero_approx(): return
	var home: Vector2=threat.home
	var leash:=movement_leash(threat)
	var unit:=direction.normalized()
	var left:=distance
	while left>0.000001:
		var travel:=minf(left,SwordSweep.STEP)
		var motion:=unit*travel
		var point:=actor.global_position+motion
		if not _terrain_allowed(threat,point) or point.distance_to(home)>leash: break
		if threat.region==Cave.REGION_ID and not Cave.contains_floor(point): break
		# Other monsters do not normally collide with each other. For
		# shoves, avoid pushing their feet into another live actor.
		var occupied:=false
		for other in _combat_threats():
			if other.id==threat.id or not is_instance_valid(other.actor) or other.actor.hp<=0: continue
			var gap: float=other.actor.global_position.distance_to(point)
			if gap<actor.body_radius+other.actor.body_radius and gap<other.actor.global_position.distance_to(actor.global_position):
				occupied=true
				break
		if occupied or not _try_combat_displacement(actor,motion): break
		left-=travel
	threat.position=actor.global_position
	actor.queue_redraw()

func _try_combat_displacement(actor: Actor, motion: Vector2) -> bool:
	if not _terrain_step_clear(actor.global_position, actor.global_position + motion):
		return false
	if actor.test_move(actor.global_transform, motion):
		return false
	actor.move_and_collide(motion)
	return true

# Capture actual HP loss only at this synchronous contact. This helper
# is also used for ordinary cleaves, whose caller awards once in total.
func _melee_contact(threat: Dictionary,actor: MonsterActor,amount: int,family: StringName,pierce_guard: bool,heavy: bool,sword_move: int,ordinary: bool) -> bool:
	var eligible:=ordinary and _momentum_contact_allowed(threat)
	var before:=actor.hp
	if ordinary and enhancements.active(&"power"): amount+=1
	if ordinary and enhancements.active(&"ember"):
		var damage_kind: StringName=Damage.WEAPON_TYPES.get(family,&"neutral")
		var impact: Dictionary={damage_kind:amount,&"fire":1}
		if damage_threat(threat,actor,impact,family,player.global_position,pierce_guard,heavy,sword_move):
			_apply_burn(threat)
	else:
		_damage(threat,actor,amount,family,player.global_position,pierce_guard,heavy,sword_move)
	return eligible and actor.hp<before

func _resolve_melee(id: StringName, aim: Vector2, weapon: Dictionary, pierce_guard := false, heavy := false,sword_move:=0,ordinary:=false) -> void:
	var confirmed:=false
	var nearest: Dictionary = {}
	var nearest_distance := INF
	for threat in _combat_threats():
		var actor: MonsterActor = threat.actor
		if not is_instance_valid(actor) or actor.hp == 0:
			continue
		var offset := actor.global_position - player.global_position
		if not _can_contact_player(actor): continue
		if offset.length_squared() > weapon.range * weapon.range or aim.dot(offset.normalized()) < weapon.cone:
			continue
		if not _blocked(player.global_position, actor.global_position):
			if weapon.get("single", false):
				if offset.length_squared() < nearest_distance:
					nearest_distance = offset.length_squared()
					nearest = threat
			else:
				var hit:=_melee_contact(threat,actor,weapon.damage,id,pierce_guard,heavy or id==&"axe",sword_move,ordinary)
				confirmed=hit or confirmed
	if not nearest.is_empty():
		var amount: int=weapon.damage
		# Only a focused spear profile carries tip metadata. Evaluate the
		# selected physical target at contact; no change to nearest selection,
		# ordinary strikes, wall collision, armor or contribution accounting.
		if id==&"spear" and weapon.has("tip_bonus"):
			var offset: Vector2=nearest.actor.global_position-player.global_position
			if aim.dot(offset)>=weapon.range*float(weapon.tip_start):
				amount+=int(weapon.tip_bonus)
		if id==&"dagger" and weapon.has("back_bonus"):
			# Check the target's actual facing at contact, not at input.
			# The player still needs physical range, aim, line of sight and
			# the nearest eligible target; this never grants a teleport.
			var from_target: Vector2=player.global_position-nearest.actor.global_position
			var target_facing: Vector2=nearest.actor.facing
			if not from_target.is_zero_approx() and not target_facing.is_zero_approx() and target_facing.normalized().dot(from_target.normalized())<=Special.DAGGER_BACK_DOT:
				amount+=int(weapon.back_bonus)
		if weapon.get("bleed",false):
			damage_threat(nearest,nearest.actor,amount,id,player.global_position,pierce_guard,heavy,sword_move,true)
		else:
			confirmed=_melee_contact(nearest,nearest.actor,amount,id,pierce_guard,heavy or id==&"axe",sword_move,ordinary) or confirmed
	if confirmed: momentum.award(id)


# Any surviving real arrow hit can alert its actual target. Never use
# the synthetic damage origin for awareness, and never track a player
# through walls or across the cave boundary. The long-range response
# stays local, ends on loss of sight/range and never rewrites home.
func _arrow_damage(threat: Dictionary,actor: MonsterActor,amount: int,direction: Vector2,focused: bool,third:=false) -> void:
	var eligible:=not focused and _momentum_contact_allowed(threat)
	var before:=actor.hp
	var source:=actor.global_position-direction*32.0
	if not focused and enhancements.active(&"power"): amount+=1
	if not focused and enhancements.active(&"ember"):
		if damage_threat(threat,actor,{&"pierce":amount,&"fire":1},&"bow",source,false,third):
			_apply_burn(threat)
	else:
		_damage(threat,actor,amount,&"bow",source,false,focused or third)
	if eligible and actor.hp<before: momentum.award(&"bow")
	if actor.hp<=0 or actor.hp>=before or test_enemy_attacks or test_enemy_motion or road_claims.has(threat.id) or player.hp<=0: return
	var target:=player.global_position
	if not same_space(target,actor.global_position): return
	if target.distance_to(threat.home)>RANGED_RESPONSE_RADIUS or target.distance_to(actor.global_position)>RANGED_RESPONSE_RADIUS: return
	if _blocked(actor.global_position,target): return
	pursuit_memory.erase(threat.id)
	ranged_alerts[threat.id]=true
	threat.engaged=true

# At most two different contacts. A saved first threat ID is enough
# to reconstruct its exclusion RID after restore or region respawn.
func _step_piercing_arrow(shot: Projectile,delta: float) -> void:
	var remaining:=minf(shot.speed*delta,shot.range_left)
	var excluded: Array[RID]=[]
	if shot.pierced_id!=&"":
		for threat in _combat_threats():
			if threat.id==shot.pierced_id and is_instance_valid(threat.actor) and is_instance_valid(threat.actor._hurtbox):
				excluded.append(threat.actor._hurtbox.get_rid())
				break
	for attempt in range(2):
		if shot.finished or remaining<=0.000001: break
		var before:=shot.global_position
		var hit:=shot.advance_piercing(remaining,excluded)
		remaining=maxf(0.0,remaining-before.distance_to(shot.global_position))
		if not hit is MonsterActor: break
		var found:=false
		for threat in _combat_threats():
			if threat.actor!=hit or hit.hp<=0: continue
			if threat.id==shot.pierced_id: break
			found=true
			var first:=shot.pierced_id==&""
			var amount:=shot.damage if first else maxi(1,floori(shot.damage*0.5))
			_arrow_damage(threat,hit,amount,shot.direction,true)
			if not first:
				shot.finished=true
			else:
				shot.pierced_id=threat.id
				shot.queue_redraw()
				if is_instance_valid(hit._hurtbox): excluded.append(hit._hurtbox.get_rid())
			break
		if not found: shot.finished=true

func _step_projectiles(delta: float) -> void:
	for index in range(_shots.size() - 1, -1, -1):
		var shot := _shots[index]
		if not same_space(player.global_position,shot.global_position):
			_shots.remove_at(index); shot.queue_free(); continue
		if shot.piercing:
			_step_piercing_arrow(shot,delta)
		else:
			var hit := shot.advance(delta)
			if hit is MonsterActor:
				for threat in _combat_threats():
					if threat.actor == hit and hit.hp > 0:
						_arrow_damage(threat,hit,shot.damage,shot.direction,shot.speed==Projectile.FOCUSED_SPEED,shot.third)
						break
		if shot.finished:
			_shots.remove_at(index)
			shot.queue_free()


func _damage(threat: Dictionary, actor: MonsterActor, amount: int, weapon: StringName = &"sword", source := Vector2.INF, pierce_guard := false, heavy := false,sword_move:=0) -> void:
	damage_threat(threat, actor, amount, weapon, source,pierce_guard,heavy,sword_move)

func damage_threat(threat: Dictionary, actor: MonsterActor, impact: Variant, weapon: StringName = &"", source := Vector2.INF, pierce_guard := false, heavy := false,sword_move:=0,bleed_on_hit:=false,periodic:=false,player_magic:=false) -> bool:
	var target: Vector2 = actor.global_position if is_instance_valid(actor) else threat.position
	if source.is_finite() and not same_space(source,target): return false
	var before: int = actor.hp if is_instance_valid(actor) else threat.hp
	var amount:=Damage.total(impact,Damage.WEAPON_TYPES.get(weapon,&"neutral") if not periodic else &"neutral",
		Damage.RESISTANCE.get(threat.kind,{}))
	if before <= 0 or amount <= 0:
		return false
	var armor_contact:=false
	var tower_enemy := threat.has("tower_role")
	if not pierce_guard and threat.kind == &"armored" and not HeavyPursuit.active(threat) and threat.windup <= 0.0 and threat.cooldown <= 0.35 and source.is_finite():
		var position: Vector2 = actor.global_position if is_instance_valid(actor) else threat.position
		var facing: Vector2 = actor.facing if is_instance_valid(actor) else threat.aim
		if (source - position).normalized().dot(facing) > 0.5:
			amount = maxi(1, ceili(amount * 0.5))
			armor_contact=true
	# Club brace is weaker than armor: one point off a normal frontal
	# melee hit, never total immunity. Heavy/flank/ranged hits stay effective.
	# Guild/road simulation and unloaded threats keep their existing rules.
	if not pierce_guard and amount > 1 and weapon in [&"sword", &"dagger", &"spear"] and is_instance_valid(actor) and actor.guarding and not road_claims.has(threat.id) and source.is_finite():
		var guarded := TowerEncounter.mitigates(threat, source - target, heavy) if tower_enemy else GoblinTactics.mitigates(threat, source - target, heavy)
		if guarded:
			amount -= 1
			armor_contact = true
	var training_floor:=test_enemy_survive and weapon in Weapons.IDS and is_instance_valid(actor) and not road_claims.has(threat.id)
	var after:=maxi(1 if training_floor else 0,before-amount)
	if periodic and is_instance_valid(actor):
		actor.hp=after
		actor.show_damage(before-after)
		if before>after: actor.damaged.emit(before-after)
		actor.queue_redraw()
	elif is_instance_valid(actor):
		var style: StringName=HitFeedback.ARMOR if armor_contact else (HitFeedback.HEAVY if heavy else HitFeedback.NORMAL)
		var away: Vector2=target-source if source.is_finite() else Vector2.ZERO
		var mass:=0.35 if threat.kind==&"guardian" else (0.55 if threat.kind in [&"bear",&"armored"] else 1.0)
		actor.hurt(amount if training_floor else before-after,away,style,mass,training_floor)
		if weapon==&"sword" and sword_move>=1 and sword_move<SwordCombo.FOCUS:
			player.begin_sword_contact(sword_move,style)
			if GoblinTactics.is_melee_kind(threat.kind): actor.hit_feedback.sword_reaction=true
		if source.is_finite() and same_space(player.global_position,target) and player.global_position.distance_to(target)<=180.0:
			hit_audio.trigger(style,sword_move)
	threat.hp = after
	if after==0:
		burning.erase(threat.id)
		balance.states.erase(threat.id)
		pursuit_memory.erase(threat.id)
		ranged_alerts.erase(threat.id)
		clear_heavy_pursuit(threat)
		clear_hammer_stun(threat.id)
		clear_spear_bleed(threat.id)
	elif bleed_on_hit and not armor_contact and after<before and is_instance_valid(actor):
		if not (actor.guarding and GoblinTactics.mitigates(threat,source-target,heavy)):
			_apply_spear_bleed(threat,actor)
	if after>0 and after<before and not periodic and not armor_contact and is_instance_valid(actor) and not road_claims.has(threat.id) and not hammer_stuns.has(threat.id) and Balance.PROFILE.has(threat.kind) and source.is_finite() and source.distance_to(player.global_position)<=0.1:
		var impulse:=5 if weapon==&"axe" and armory.state.equipped==Armory.MINE_AXE else 0
		var moving_attack: bool=threat.lunge>0.0 and (threat.kind==&"guardian" or HeavyPursuit.active(threat))
		# Committed boss rush is armoured against the prototype impulse;
		# pressure can still build and cancel a later telegraph.
		if balance.hit(threat.id,threat.kind,impulse,not moving_attack,moving_attack):
			_interrupt_balance(threat,actor)
	if GoblinTactics.is_melee_kind(threat.kind) and is_instance_valid(actor) and not road_claims.has(threat.id) and weapon in Weapons.IDS and (not periodic or after==0):
		if after==0: _poise_last_contact.erase(threat.id)
		elif armor_contact: _poise_last_contact[threat.id]="صدّ الضربة: لا تراكم."
		elif weapon!=&"sword" or sword_move not in [1,2,3]: _poise_last_contact[threat.id]="التجربة مخصصة لضربات السيف العادية."
		elif goblin_poise.phase(threat.id) in [GoblinPoise.STAGGER,GoblinPoise.RESIST]: _poise_last_contact[threat.id]="إصابة مؤكدة أثناء مقاومة المقاطعة."
		else: _poise_last_contact[threat.id]="إصابة سيف مؤكدة."
	# Record only confirmed, survived melee damage from the player.
	# A claimed, dead, defending or skip-cycle goblin cannot accumulate
	# another guard. This runs AFTER authoritative damage and feedback.
	if GoblinTactics.is_melee_kind(threat.kind):
		if after==0:
			threat.lunge=0.0
			goblin_poise.clear(threat.id)
			goblin_decisions.erase(threat.id)
			if is_instance_valid(actor): actor.show_stagger(0.0)
		elif not armor_contact and is_instance_valid(actor) and not road_claims.has(threat.id) and weapon in [&"sword",&"dagger",&"spear",&"axe"] and source.is_finite() and source.distance_to(player.global_position)<=0.1:
			var broken:=weapon==&"sword" and not hammer_stuns.has(threat.id) and goblin_poise.hit(threat.id,sword_move)
			if broken:
				# Cancel the existing tell, not just its appearance. Give
				# the next attack a clean full tell after bounded recovery.
				threat.windup=0.0
				threat.cooldown=0.0
				threat.lunge=0.0
				threat.step_clock=GoblinTactics.LEGACY
				threat.engaged=true
				actor.swing=0.0
				actor.velocity=Vector2.ZERO
				actor.moving=false
				actor.running=false
				actor.show_warning(0.0,1.0,threat.aim)
				actor.show_guard(false)
				actor.show_evade(-1.0)
				actor.show_stagger(GoblinPoise.STAGGER_TIME)
				hit_audio.trigger_stagger()
				_poise_last_contact[threat.id]="انكسر التوازن وأُلغي الهجوم."
			elif not tower_enemy and not hammer_stuns.has(threat.id) and goblin_poise.phase(threat.id)!=GoblinPoise.STAGGER and GoblinTactics.can_remember_hit(threat.step_clock):
				threat.lunge=GoblinTactics.HIT_MEMORY
	if after==0 and threat.kind==&"archer" and threat.region==Cave.REGION_ID:
		threat.lunge=0.0
		if is_instance_valid(actor): actor.show_evade(-1.0)
	if threat.kind==&"guardian" and after==0:
		threat.lunge=0.0
		if is_instance_valid(actor): actor.show_guardian(threat.step_clock,-1.0,0.0)
	if tower_enemy:
		if after == 0 and is_instance_valid(actor):
			actor.disable_collisions()
			actor.velocity = Vector2.ZERO
		return true
	if threat.kind == &"guardian" and before > GUARDIAN_ESCALATION_HP and after > 0 and after <= GUARDIAN_ESCALATION_HP:
		_notify("تصدع حارس الصخر! احذر اندفاعه وتحرك جانبًا.")
	if progression != null:
		progression.record_damage(threat, before, after, weapon)
	if after == 0 and lifecycle != null:
		lifecycle.on_death(threat, current_hour())
	if after < before and lifecycle != null and on_soul_damage.is_valid():
		var life: Dictionary = lifecycle.state.lives.get(threat.id, {})
		on_soul_damage.call(threat, life.get("generation", -1), before - after,
			player_magic or weapon in Weapons.IDS, target)
	if after == 0 and is_instance_valid(actor):
		actor.disable_collisions()
		actor.velocity = Vector2.ZERO
		_refresh_ground_loot()
		if threat.id == Cave.GUARDIAN_ID:
			_notify("هزمت حارس الصخر! لن يعود. يمكنك جمع غنيمته.")
		else:
			_notify("سقط %s. اقترب من الغنيمة لالتقاطها." % SPECIES[threat.kind].name)
	return true


func player_staggered() -> bool:
	return balance.phase(&"player")==Balance.STAGGER

func _interrupt_balance(threat: Dictionary, actor: MonsterActor) -> void:
	clear_heavy_pursuit(threat)
	pursuit_memory.erase(threat.id)
	threat.windup=0.0
	threat.lunge=0.0
	threat.cooldown=0.0
	threat.step_clock=GuardianTactics.IDLE if threat.kind==&"guardian" else 0.0
	threat.engaged=true
	actor.velocity=Vector2.ZERO
	actor.swing=0.0
	actor.moving=false
	actor.running=false
	actor.show_warning(0.0,1.0,threat.aim)
	actor.show_guard(false)
	if threat.kind==&"guardian": actor.show_guardian(GuardianTactics.IDLE,-1.0,0.0)
	actor.show_stagger(Balance.ENEMY_TIME)
	hit_audio.trigger_stagger()

func _interrupt_player() -> void:
	_interrupt_cast()
	# Existing projectiles and independent effects have already executed.
	# Cancel only this player's remaining unexecuted action and buffers.
	discard_hammer_buffer()
	discard_spear_buffer()
	discard_dagger_buffer()
	sword_combo.reset()
	_pending_weapon=&""
	_pending_time=0.0
	ability.cancel()
	special.cancel()
	sync_special_view()
	_effect.advance(_effect.time_left,weapon_id,player.facing)
	player.swing=0.0
	sync_combat_presentation()
	hit_audio.trigger_stagger()

func _clear_attacks() -> void:
	if player.hp<=0: pursuit_memory.clear()
	if guard.timed_active():
		guard.cancel()
		player.show_sword_guard(false,Vector2.ZERO)
	for id in spear_bleeds.keys(): clear_spear_bleed(id)
	discard_hammer_buffer()
	discard_spear_buffer()
	discard_dagger_buffer()
	player.clear_sword_contact()
	if sword_combo.active():
		sword_combo.reset()
		_attack_cooldown=0.0
		player.swing=0.0
	ability.cancel()
	special.cancel()
	sync_special_view()
	_pending_weapon = &""
	_effect.advance(_effect.time_left, weapon_id, player.facing)
	sync_combat_presentation()
	for shot in _shots:
		shot.queue_free()
	_shots.clear()

func clear_boundary_attacks() -> void:
	casting.clear()
	burning.clear()
	if player.hp<=0: balance.states.erase(&"player")
	pursuit_memory.clear()
	ranged_alerts.clear()
	_clear_attacks()
	player.clear_hit_feedback()
	_pending_time = 0.0
	_pending_direction = Vector2.DOWN
	player.swing = 0.0
	enemy_shots.clear()
	_enemy_view.queue_redraw()


func _loot_items(threat: Dictionary) -> Array[StringName]:
	var items: Array[StringName] = [SPECIES[threat.kind].loot]
	if adventure_drop.is_valid() and lifecycle != null:
		var bonus: StringName = adventure_drop.call(threat.id, threat.kind, threat.region,
			lifecycle.state.lives[threat.id].generation)
		if bonus != &"": items.append(bonus)
	return items

static func _loot_names(items: Array[StringName]) -> String:
	var labels := PackedStringArray()
	for id in items:
		var catalog := AdventureBag.FINDS if AdventureBag.FINDS.has(id) else AdventureBag.TRADE
		labels.append("%s ×1" % catalog[id][1])
	return " · ".join(labels)

func _same_loot_area(a: Vector2, b: Vector2) -> bool:
	if not same_space(a, b): return false
	var stream: Variant = _world_stream()
	return stream == null or Cave.contains(a) or stream.region_at(a).id == stream.region_at(b).id

func _refresh_ground_loot() -> void:
	var occupied: Array[Vector2] = []
	for threat in all_threats():
		var actor: MonsterActor = threat.actor
		if not is_instance_valid(actor) or actor.hp > 0: continue
		# Pick positions in roster order, including claimed corpses as anchors.
		# The same saved life/projected terrain reconstructs the same grouping.
		var origin := actor.global_position
		var anchor := origin
		var first: int = posmod(String(threat.id).hash(), LOOT_OFFSETS.size())
		for index in LOOT_OFFSETS.size():
			var point: Vector2 = origin + LOOT_OFFSETS[(first + index) % LOOT_OFFSETS.size()]
			if not _same_loot_area(origin, point) or (Cave.contains(origin) and not Cave.contains_floor(point)):
				continue
			if _blocked(origin, point): continue
			var clear := true
			for other in occupied:
				if point.distance_squared_to(other) < 22.0 * 22.0:
					clear = false
					break
			if clear:
				anchor = point
				break
		occupied.append(anchor)
		if threat.loot:
			actor.place_loot(_loot_items(threat), anchor)
		else:
			actor.show_loot(false)

func _find_loot() -> Dictionary:
	var nearest: Dictionary = {}
	if player.hp <= 0 or player.mounted: return nearest
	var origin := player.global_position
	var reach := LOOT_REACH * LOOT_REACH
	for threat in all_threats():
		var actor: MonsterActor = threat.actor
		if not is_instance_valid(actor) or actor.hp > 0 or not threat.loot or not is_instance_valid(actor.ground_loot):
			continue
		var point := actor.ground_loot.global_position
		if not _same_loot_area(origin, point): continue
		var distance := origin.distance_squared_to(point)
		if distance > reach or (not nearest.is_empty() and distance == reach): continue
		if _blocked(origin, point): continue
		nearest = threat
		reach = distance
	return nearest


func _spawn(threat: Dictionary) -> void:
	var profile: Dictionary = guardian_profile(threat.step_clock) if threat.kind == &"guardian" else (goblin_profile(threat.step_clock,threat.kind) if GoblinTactics.is_melee_kind(threat.kind) else SPECIES[threat.kind])
	var actor := MonsterActor.new()
	actor.kind = threat.kind
	actor.physical_archer=threat.kind==&"archer" and threat.region==Cave.REGION_ID
	if threat.kind==&"guardian": actor.show_guardian(threat.step_clock,GuardianTactics.charge_progress(threat),threat.cooldown)
	if actor.physical_archer:
		profile=ArcherTactics.profile(threat.step_clock,SPECIES[&"archer"])
		actor.show_evade(ArcherTactics.evade_progress(threat))
	if HeavyPursuit.active(threat): profile=HeavyPursuit.profile(threat.kind,profile)
	actor.show_pursuit(threat)
	actor.body_radius = profile.radius
	actor.warning_range = profile.reach
	actor.warning_cone = profile.cone
	actor.max_hp = profile.hp
	actor.hp = threat.hp
	actor.guarding = (threat.kind == &"armored" and not HeavyPursuit.active(threat) and threat.windup <= 0.0 and threat.cooldown <= 0.35) or (not road_claims.has(threat.id) and GoblinTactics.guard_window(threat))
	if GoblinTactics.is_melee_kind(threat.kind) and not road_claims.has(threat.id):
		actor.show_evade(GoblinTactics.evade_progress(threat))
		actor.show_stagger(goblin_poise.remaining(threat.id) if goblin_poise.phase(threat.id)==GoblinPoise.STAGGER else 0.0)
		if actor.guarding or actor.evade_progress>=0.0: actor.facing=threat.aim
	elif balance.phase(threat.id)==Balance.STAGGER:
		actor.show_stagger(float(balance.states[threat.id].left))
	actors.add_child(actor)
	# Authoritative live combat bodies also collide with one another.
	# Player mask, terrain layer, damage areas and authored radii remain
	# unchanged; isolated presentation/shape probes keep their old mask.
	actor.collision_mask |= 4
	if threat.region == Cave.REGION_ID: actor.enable_warning_contrast()
	actor.global_position = threat.position
	actor.home = threat.home
	if _projected_bounds(threat).has_area():
		actor.ground_motion = art_terrain.drive
	actor.reset_physics_interpolation()
	threat.actor = actor
	if actor.hp == 0:
		actor.disable_collisions()
		_refresh_ground_loot()


func _blocked(from: Vector2, to: Vector2) -> bool:
	if (_uses_art_terrain(from) or _uses_art_terrain(to)) and not art_terrain.clear_reach(from, to):
		return true
	var ray := PhysicsRayQueryParameters2D.create(from, to, 1)
	ray.hit_from_inside = true
	return not player.get_world_2d().direct_space_state.intersect_ray(ray).is_empty()


func _notify(message: String) -> void:
	if is_instance_valid(hud):
		hud.notify(message)


func _threat(id: StringName, region: StringName, kind: StringName, home: Vector2) -> Dictionary:
	return {"id": id, "region": region, "kind": kind, "home": home, "position": home,
		"hp": SPECIES[kind].hp, "cooldown": 0.0, "windup": 0.0, "aim": Vector2.RIGHT,
		"lunge": 0.0, "step_clock": 0.0, "engaged": false, "loot": true, "actor": null}

func _dormant(id: StringName, region: StringName, kind: StringName, home: Vector2) -> Dictionary:
	var result := _threat(id, region, kind, home)
	result.hp = 0
	result.loot = false
	return result

func respawn_threat(threat: Dictionary, generation: int) -> void:
	pursuit_memory.erase(threat.id)
	ranged_alerts.erase(threat.id)
	clear_hammer_stun(threat.id)
	clear_spear_bleed(threat.id)
	goblin_poise.clear(threat.id)
	goblin_decisions.erase(threat.id)
	var old: Variant = threat.actor
	if is_instance_valid(old):
		actors.remove_child(old)
		old.queue_free()
	var home: Vector2 = _west_wolf_home if threat.id == WestLayout.WOLF else threat.home
	var fresh := _threat(threat.id, threat.region, threat.kind, home)
	threat.clear()
	threat.merge(fresh)
	progression.restart_encounter(threat, generation)
	if on_life_started.is_valid(): on_life_started.call(threat.id, generation)
	if _active_regions.get(threat.region, false): _spawn(threat)

# All directional enemy hits use one authoritative reduction path. The
# source vector is supplied by the actual impact, never the current aim.
# Radial impacts and damage without a known source cannot be deflected.
func receive_player_hit(impact: Variant, toward_source: Vector2, unblockable := false, melee:=false, impulse:=0, kind: StringName=&"neutral") -> int:
	var amount:=Damage.total(impact,kind,protection.call() if protection.is_valid() else {})
	var before: int=player.hp
	if amount<=0 or before<=0: return 0
	var actual := amount
	var deflected:=false
	var mode: StringName=Defense.NONE
	if not player.mounted and guard.active():
		if guard.shield_active: mode=Defense.SHIELD
		elif weapon_id==&"sword" and armory.equipped_family()==&"sword": mode=Defense.SWORD
		elif weapon_id==&"axe" and armory.equipped_family()==&"axe" and guard.bracing(): mode=Defense.BRACE
	var contact:=Defense.contact(mode,guard.state.direction,toward_source,unblockable,melee,guard.perfect_left>0.0)
	if contact!=Defense.NONE:
		var cost:=Defense.contact_cost(contact,amount,Resources.GUARD_COST)
		if cost>0.0 and not resources.spend_guard_contact(cost):
			guard.break_guard()
			player.show_sword_guard(false,Vector2.ZERO)
			_notify("انكسر الدفاع — التحمّل غير كافٍ.")
		else:
			actual=amount-Defense.absorption(contact,amount)
			deflected=true
			if contact==Defense.BRACE:
				guard.cancel()
				player.show_sword_guard(false,Vector2.ZERO)
				if actual==0: player.show_brace_contact(-toward_source)
				_notify("ثبات المطرقة — اعتُرضت الضربة.")
			elif contact==Defense.SWORD:
				_notify("صد بالسيف — خُفّض الضرر بمقدار 1.")
			elif contact==Defense.PERFECT:
				guard.close_perfect_window()
				_notify("صدّ مثالي — فرصة للرد.")
	var style: StringName=HitFeedback.ARMOR if deflected else (HitFeedback.HEAVY if actual>=2 else HitFeedback.NORMAL)
	player.hurt(actual,-toward_source,style)
	if actual>0: _interrupt_cast()
	if player.hp<=0: balance.states.erase(&"player")
	elif not deflected and before>player.hp and balance.hit(&"player",&"player",impulse,not player.mounted and not player.dodging):
		_interrupt_player()
	if deflected or before>player.hp: hit_audio.trigger(style)
	return before-player.hp

func _step_enemy_shots(delta: float) -> bool:
	var hurt := false
	var redraw := not enemy_shots.is_empty()
	for index in range(enemy_shots.size() - 1, -1, -1):
		var shot: Dictionary = enemy_shots[index]
		var speed:=ArcherTactics.RED_ARROW_SPEED if shot.damage==2 else ArcherTactics.NORMAL_ARROW_SPEED
		var step: float = minf(shot.range_left, speed * delta)
		var next: Vector2 = shot.position + shot.direction * step
		var query := PhysicsRayQueryParameters2D.create(shot.position, next, 1)
		query.hit_from_inside = true
		var wall := player.get_world_2d().direct_space_state.intersect_ray(query)
		var end: Vector2 = wall.position if not wall.is_empty() else next
		var closest := Geometry2D.get_closest_point_to_segment(player.global_position + AIM_OFFSET, shot.position, end)
		var hit := same_space(player.global_position,shot.position) and player.hp > 0 and closest.distance_to(player.global_position + AIM_OFFSET) <= 9.0
		if hit:
			receive_player_hit(shot.damage,-shot.direction)
			hurt = true
		if hit or not wall.is_empty() or shot.range_left <= step:
			enemy_shots.remove_at(index)
		else:
			shot.position = next
			shot.range_left -= step
	if redraw: _enemy_view.queue_redraw()
	return hurt

func _draw_enemy_shots() -> void:
	for shot in enemy_shots:
		if shot.damage==2:
			var tip: Vector2=shot.position
			var direction: Vector2=shot.direction
			var side:=direction.orthogonal()
			_enemy_view.draw_line(tip-direction*18.0,tip,Color("#972d36"),5.0)
			_enemy_view.draw_line(tip-direction*18.0,tip,Color("#ff6454"),3.0)
			_enemy_view.draw_line(tip-direction*5.0+side*3.0,tip,Color("#ffb19b"),2.0)
			_enemy_view.draw_line(tip-direction*5.0-side*3.0,tip,Color("#ffb19b"),2.0)
		else:
			_enemy_view.draw_line(shot.position - shot.direction * 10.0, shot.position, Color("#d9bc82"), 2.0)
