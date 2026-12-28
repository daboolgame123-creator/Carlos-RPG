extends Node2D

const Actor = preload("res://actor.gd")
const Resident = preload("res://resident.gd")
const WorldClock = preload("res://world_clock.gd")
const CaveEnvironment = preload("res://cave_environment.gd")
const CaveLoading = preload("res://cave_loading.gd")
const CaveInterior = preload("res://cave_interior.gd")
const Trade = preload("res://market.gd")
const Hud = preload("res://hud.gd")
const Stream = preload("res://region_stream.gd")
const Combat = preload("res://combat.gd")
const Probe = preload("res://probe.gd")
const Equipment = preload("res://equipment.gd")
const Economy = preload("res://economy.gd")
const VillageLivelihood = preload("res://village_livelihood.gd")
var village_livelihood: RefCounted
const Livelihood = preload("res://livelihood.gd")
const WorkActivity = preload("res://work_activity.gd")
const LocalNews = preload("res://local_news.gd")
const NewsPanel = preload("res://news_panel.gd")
const Snapshot = preload("res://snapshot.gd")
const SaveStore = preload("res://save_store.gd")
const SessionMenu = preload("res://session_menu.gd")
const Guild = preload("res://guild.gd")
const EconomicRecovery = preload("res://economic_recovery.gd")
const GuildAdapter = preload("res://guild_combat_adapter.gd")
const GuildPanel = preload("res://guild_panel.gd")
const GuildViews = preload("res://guild_views.gd")
const Progression = preload("res://progression.gd")
const ProgressionPanel = preload("res://progression_panel.gd")
const Armory = preload("res://armory.gd")
const Weapons = preload("res://weapons.gd")
const MonsterLifecycle = preload("res://monster_lifecycle.gd")
const Feedback = preload("res://operation_feedback.gd")
const Recovery = preload("res://recovery.gd")
var recovery := Recovery.new()
const Dodge = preload("res://player_dodge.gd")
var dodge := Dodge.new()
var _dodge_pending := false
const Guard = preload("res://player_guard.gd")
var _guard_pending := false
const Special = preload("res://player_special.gd")
const Spear = preload("res://spear_action.gd")
const PlayerAim = preload("res://player_aim.gd")
var _aim:=PlayerAim.new()
const MomentumMeter=preload("res://momentum_meter.gd")
var _momentum_view:=MomentumMeter.new()
const Controller=preload("res://player_controller.gd")
var _pad:=Controller.new()
const PadBindings=preload("res://controller_bindings.gd")
const ControllerSettings=preload("res://controller_settings_panel.gd")
var controller_settings:=ControllerSettings.new()
# Tests may inject an isolated config path; normal sessions share one local preference.
var controller_settings_path:=""
var _pad_focus:=true
var _keyboard_menu_focus := false
const ControllerMenu=preload("res://controller_menu.gd")
var _pad_menu:=ControllerMenu.new()
var _pad_quick:=false
var _quick_cast_heading:=Vector2.ZERO
var _pending_cast_heading:=Vector2.ZERO
var _pad_confirming:=false
var _pad_session_pending:=false
var _legacy_backup_prompt := ""
var _special_pending := false
var _spell_pending: StringName=&""
var _enhancement_pending:=0
const Resources = preload("res://combat_resources.gd")
var _sprint_exhausted := false
const Mount = preload("res://mount.gd")
const MountPanel = preload("res://mount_panel.gd")
var mount := Mount.new()
var mount_panel := MountPanel.new()

const SPAWN := Vector2(306, 306)
const WindCache = preload("res://world/wind_cache.gd")
const REACH := 34.0
const PEOPLE := ["salma", "adel", "hazem", "rashid", "layla", "faris", "suhail", "maryam"]
# Optional local lore, not automatic knowledge of player actions.
const CAVE_RUMORS := {
	&"hazem": "شرق غدير السدر بوابة منجم مهجور.",
	&"rashid": "يقال إن في كهف الصخر نصلًا قديمًا.",
	&"faris": "سمعت عن حارس من حجر في وهدة الصخر.",
}
const RESOURCE_NAMES := {&"iron_ore": "خام الحديد", &"grain": "القمح", &"wood": "الخشب", &"gel": "هلام علاجي", &"hide": "جلود", &"bread": "الخبز", &"tools": "الأدوات", &"seed": "البذور", &"water": "الماء"}
const WORKERS := {&"mine": &"hazem", &"farm": &"maryam", &"chop": &"suhail", &"bake": &"adel", &"smith": &"rashid"}
const MARKET_SPOTS := {&"oak": Vector2(354, 266), &"willow": Vector2(1890, -310)}
const MERCHANTS := {&"oak": &"salma", &"willow": &"layla"}
const BUYERS := {&"oak": &"adel", &"willow": &"faris"}
const GATHER_SPOTS := [
	{"position": Vector2(585, 224), "resource": &"iron_ore"},
	{"position": Vector2(2121, -352), "resource": &"wood"},
	{"position": Vector2(2436, -186), "resource": &"grain"}
]

var clock := WorldClock.new()
var trade := Trade.new()
var hud := Hud.new()
var stream: Stream:
	get:
		if stream == null: stream = Stream.new(true, world_definition)
		return stream
var combat: Combat:
	get:
		if combat == null:
			combat = Combat.new(world_definition != null,
				null if world_definition == null else world_definition.region(world_definition.entry_region))
		return combat
var progression := Progression.new()
var progression_panel := ProgressionPanel.new()
var armory: RefCounted
var lifecycle: RefCounted
const Exploration = preload("res://exploration_ledger.gd")
var exploration := Exploration.new()
const Journey = preload("res://journey_state.gd")
const SoulTrail = preload("res://soul_trail.gd")
const RestPanel = preload("res://rest_panel.gd")
const P8BridgeArt = preload("res://presentation/p8_bridge_art.gd")
const WaterArt = preload("res://presentation/art01_water.gd")
const WestLife = preload("res://world/central_west_life.gd")
const WestLayout = preload("res://world/central_west_layout.gd")
const NatureArt = preload("res://presentation/art02_nature.gd")
const AuthoredPatch = preload("res://world_authoring/authored_patch.gd")
const SliceQuality = preload("res://presentation/p8d_slice_quality.gd")
const SliceAudio = preload("res://presentation/p8d_slice_audio.gd")
const SliceAmbiance = preload("res://presentation/p8d_ambiance.gd")
var _slice_quality := SliceQuality.FULL
var slice_quality_path := SliceQuality.FILE
var _slice_audio := SliceAudio.new()
var _slice_ambiance := SliceAmbiance.new()
const P8SliceLandmark = preload("res://world/p8c_slice_landmark.gd")
var _slice_props: Dictionary = {}
const RestCampfire = preload("res://rest_campfire.gd")
var journey := Journey.new()
var rest_panel := RestPanel.new()
var _rest_wait_until := 0.0
var _rest_fires: Dictionary = {}
var _essence_marker: Label
const HeroKit = preload("res://hero_kit.gd")
var hero_kit := HeroKit.new()
const AdventureBag = preload("res://adventure_bag.gd")
var adventure_bag := AdventureBag.new()
const CharacterSlots = preload("res://character_slots.gd")
var character_id := ""
var starter_kit := 0
var _last_progress_checkpoint: Array = []
var _save_milestone_pending := false
var initial_character_name := "كارلوس"
var probe := Probe.new()
var economy := Economy.new()
var livelihood := Livelihood.new()
var _work_view := WorkActivity.new()
var news := LocalNews.new()
var news_panel := NewsPanel.new()
var _news_village: StringName = &"oak"
var _caravan_views: Dictionary = {}
var economy_tick_max_usec := 0
var atlas: CanvasLayer
var equipment: CanvasLayer
var player: Actor
var residents: Dictionary = {}
var discovered: Array[StringName] = []
var selected_resource: StringName = &"iron_ore"
var market_village: StringName = &"oak"
var current_region: StringName = &"oak"
var _actors := Node2D.new()
var _p8_bridge_art: Node2D
var _nature_art: Dictionary = {}
var _authored_patches: Dictionary = {}
var _west_life: WestLife
var _west_tally := WestLayout.tally_place()
var _breeze_time := 0.0
var _hollow_water: Node2D
var _light := CanvasModulate.new()
var _cave_canvas := CanvasLayer.new()
var _cave_veil := CaveEnvironment.create_veil()
var _cave_player_light: PointLight2D
var _cave_fade_layer := CanvasLayer.new()
var _cave_fade := ColorRect.new()
var _cave_fade_tween: Tween
var _cave_loading := CaveLoading.new()
# 0 idle, 1 wait for resource, 2 prepared scene, 3 destination frame.
var _cave_loading_phase := 0
var _cave_loading_enter := false
var _cave_loading_presented := false
const CAVE_LOADING_MIN_USEC:=1000000
var _cave_loading_started_usec := 0
var _cave_loading_first_frame_usec:=0
var _cave_loading_stream_visible:=true
var _cave_loading_actors_visible:=true
var _camera := Camera2D.new()
# Presentation-only margin around the current actor's foot anchor.
# Never expands walkable terrain or changes a saved position.
const CAMERA_SIDE_CLEARANCE:=32.0
const CAMERA_HEAD_CLEARANCE:=64.0
const CAMERA_FOOT_CLEARANCE:=16.0
var _camera_bounds:=Rect2()
var _interact_pending := false
var _attack_pending := false
var _attack_direction := Vector2.ZERO
var _status_elapsed := 0.0
var _perf_visible := false
var _hint := ""
var _minute := ""
var _economy_elapsed := 0.0
var _player_was_working := false
var _world_genesis: Dictionary = {}
var _rest_fees := 0
const ArtTerrain = preload("res://world/art_identity/terrain.gd")
const WorldDefinition = preload("res://world/world_definition.gd")
@export var world_definition: WorldDefinition
var art_terrain: ArtTerrain
var _region_terrains := {}
var _art_profile := -1
var _art_ground: Node2D
var _art_lamps: Array[Node2D] = []
var _art_figure_script: Script
var _read_world_on_start := false

var boot_mode: StringName = &"menu"
var momentum_default:=true
var incoming_snapshot: Dictionary = {}
var persistence_enabled := true
# Deliberate opt-in. Read the usual save but never write or autosave it.
var cave_playtest := false
var test_persistence_override := false
var authoring_start := Vector2.INF
var force_boot_menu := false
var save_directory := "user://saves"
var persistence_modules: Dictionary = {}
var session_started := false
var load_result: Dictionary = {"ok": true, "error": ""}
var session_menu := SessionMenu.new()
const DeveloperPanel=preload("res://developer_panel.gd")
var developer_panel:=DeveloperPanel.new()
var developer_options: Dictionary={}
var developer_busy:=false
var _combat_test_enabled := false
var _combat_test_panel: CanvasLayer
var _tower: Node
const DEVELOPER_HELP:="تؤثر الخيارات في اللعب الحالي فقط. إحياء الحارس المقتول سابقًا يجعل الجلسة دون حفظ."
var guild: RefCounted
var economic_recovery: RefCounted
var guild_adapter := GuildAdapter.new()
var guild_panel := GuildPanel.new()
var guild_views := GuildViews.new()
var _guild_revision := 0
var _snapshot: Snapshot
var _save_store: RefCounted
var _save_thread: Thread
var _last_save_result: Dictionary = {}
var _autosave_elapsed := 0.0
var _quitting := false
var save_capture_max_usec := 0
var autosaves_completed := 0
const AUTOSAVE_SECONDS := 60.0

func _ready() -> void:
	_combat_test_enabled = world_definition != null and (OS.has_feature("combat_test") \
		or (OS.has_feature("editor") and "--combat-test" in OS.get_cmdline_user_args()))
	if world_definition != null and (not world_definition.valid() or SaveStore.world_directory(world_definition.id).is_empty()):
		load_result = {"ok": false, "error": "WORLD_DEFINITION_INVALID"}
		set_process(false)
		set_physics_process(false)
		set_process_input(false)
		push_error(load_result.error)
		return
	_snapshot = Snapshot.new(world_definition)
	if world_definition != null and not _configure_world():
		load_result = {"ok": false, "error": "WORLD_AUTHORING_INVALID"}
		set_process(false)
		set_physics_process(false)
		set_process_input(false)
		push_error(load_result.error)
		return
	if world_definition != null:
		hud.appearance.theme = world_definition.interface_theme
		hud.compact_gameplay = world_definition.compact_gameplay_hud
		_pad_menu.focus_tint = hud.appearance.color(Hud.GOLD)
		hud.legacy_world_panels = false
		session_menu.world_title = world_definition.display_name
		controller_settings.unavailable_actions.assign([&"talk", &"mount"])
	_bind_input()
	Input.joy_connection_changed.connect(_joy_connection_changed)
	clock.managed = true
	armory = combat.armory
	armory.sale_protected = adventure_bag.protected_from_sale
	trade.sale_protected = adventure_bag.protected_from_sale
	# Equipped load is recovered from the owned item, including mid-roll.
	# A committed roll cannot swap its load before the next physics tick.
	armory.configure(trade, _weapon_trade_allowed, func() -> bool: return not dodge.active() and combat.can_switch_weapon())
	progression.armory = armory
	hero_kit.enabled = not character_id.is_empty()
	progression.hero = hero_kit
	progression.attribute_site_reason = _attribute_site_reason
	progression.journey = journey
	armory.armor_burden = _armor_load
	combat.equipped_shield = func() -> bool: return hero_kit.enabled and hero_kit.state.slots.has(&"shield")
	combat.protection = _gear_resistance
	combat.spell_power = func() -> int: return HeroKit.spell_power(progression.attribute_rank(&"intellect"))
	progression.initialize(combat.threats, initial_character_name)
	add_child(_light)
	add_child(clock)
	clock.set_process(false)
	_actors.y_sort_enabled = true
	add_child(_actors)
	player = preload("res://actor.tscn").instantiate()
	player.role = Actor.ROLE_PLAYER
	player.position = SPAWN if world_definition == null else world_definition.entry_position
	player.tint = Color("#516d8b")
	player.light = Color("#9fc0c1")
	player.max_hp = 8
	player.hp = player.max_hp
	_actors.add_child(player)
	if art_terrain != null:
		player.ground_motion = art_terrain.drive
	_slice_quality = SliceQuality.read(slice_quality_path)
	player.add_child(_momentum_view)
	add_child(_aim)
	_cave_player_light = CaveInterior.make_light(Vector2(0,-8),Color("#f0c9a5"),0.55,1.2)
	_cave_player_light.enabled = false
	player.add_child(_cave_player_light)
	player.damaged.connect(recovery.interrupt)
	combat.player_attacked.connect(recovery.interrupt)
	for id in PEOPLE:
		var resident := Resident.new()
		resident.configure(load("res://residents/%s.tres" % id))
		residents[resident.definition.id] = resident
		add_child(resident)
	economy.configure(trade, residents, clock.hours, true, true)
	economy.fact.connect(news.accept_fact)
	trade.transaction.connect(_trade_fact)
	player.add_child(_work_view)

	_cave_canvas.layer = 0
	_cave_canvas.add_child(_cave_veil)
	CaveEnvironment.set_veil_quality(_cave_veil,_slice_quality)
	add_child(_cave_canvas)
	_cave_fade_layer.layer = 90
	add_child(_cave_fade_layer)
	_cave_fade_layer.add_child(_cave_fade)
	_cave_fade.color = Color.BLACK
	_cave_fade.modulate.a = 0.0
	_cave_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cave_fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_cave_fade_layer.add_child(_cave_loading)
	_cave_loading.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(hud)
	add_child(progression_panel)
	hud.progression_requested.connect(_toggle_progression)
	progression.changed.connect(_progression_changed)
	add_child(guild_panel)
	guild_panel.join_requested.connect(_guild_join)
	guild_panel.accept_requested.connect(_guild_accept)
	guild_panel.reject_requested.connect(_guild_reject)
	guild_panel.abandon_requested.connect(_guild_abandon)
	add_child(news_panel)
	news.changed.connect(_news_changed)
	hud.news_requested.connect(_toggle_news)
	hud.session_requested.connect(_open_session_menu)
	hud.guild_requested.connect(_toggle_guild)
	add_child(livelihood)
	livelihood.work_requested.connect(_begin_work)
	livelihood.work_cancelled.connect(_cancel_work)
	livelihood.bread_requested.connect(_eat_bread)
	atlas = preload("res://atlas.tscn").instantiate()
	atlas.appearance = hud.appearance
	atlas.legacy_cave_enabled = world_definition == null
	if world_definition != null: atlas.world_title = world_definition.display_name
	add_child(atlas)
	if world_definition == null:
		hud.market_action.connect(_market_action)
		hud.resource_requested.connect(_select_resource)
	hud.atlas_requested.connect(_toggle_atlas)
	hud.equipment_requested.connect(_toggle_equipment)
	trade.changed.connect(_update_inventory)

	combat.player = player
	combat.actors = _actors
	combat.hud = hud
	combat.on_defeat = _return_to_village
	combat.on_soul_damage = _record_soul_damage
	combat.on_life_started = _begin_soul_life
	combat.inventory = trade.player
	combat.progression = progression
	combat.world_hour = func() -> float: return clock.hours
	combat.inventory_changed.connect(_update_inventory)
	combat.adventure_drop = _adventure_drop
	combat.corpse_looted.connect(_record_adventure_loot)
	add_child(combat)
	_world_genesis = _world_explained()
	if DisplayServer.get_name() != "headless":
		combat.warm_up()
	equipment = Equipment.new()
	equipment.legacy_trade = world_definition == null
	add_child(equipment)
	add_child(rest_panel)
	_essence_marker=Label.new()
	_essence_marker.text="✦"
	_essence_marker.modulate=Color("#a8dbc7")
	_essence_marker.z_index=9
	_essence_marker.mouse_filter=Control.MOUSE_FILTER_IGNORE
	_essence_marker.hide()
	add_child(_essence_marker)
	equipment.configure(combat, trade, economy if world_definition == null else null)
	equipment.changed.connect(_update_inventory)
	armory.changed.connect(_armory_changed)
	armory.transaction.connect(_armory_transaction)
	armory.context_reason = _market_reason
	trade.context_reason = _market_reason
	for model in [armory, trade, economy, progression, combat]:
		model.rejected.connect(_operation_rejected)
	stream.z_index = -10
	stream.activated.connect(_region_activated)
	stream.deactivated.connect(_region_deactivated)
	add_child(stream)
	_slice_ambiance.z_index = -5
	add_child(_slice_ambiance)
	_slice_ambiance.set_profile(_slice_quality)
	add_child(_slice_audio)
	var atlas_places: Array=stream.atlas_places(world_definition != null)
	if world_definition == null and hero_kit.enabled:
		atlas_places.append(Exploration.QUIET)
		atlas_places.append(_west_tally)
		atlas_places.append_array(P8SliceLandmark.BY_REGION.values())
	atlas.configure(stream.atlas_regions(), atlas_places, world_definition == null)

	var bounds: Rect2 = stream.definitions[0].bounds
	for region in stream.definitions:
		bounds = bounds.merge(region.bounds)
	_camera_bounds=bounds
	_sync_camera_frame()
	_camera.process_callback = Camera2D.CAMERA2D_PROCESS_PHYSICS
	player.add_child(_camera)
	var arguments := OS.get_cmdline_user_args()
	if "--benchmark" in arguments and "--benchmark-saves" in arguments:
		test_persistence_override = true
		save_directory = "user://saves/tests/benchmark-%d" % OS.get_process_id()
	cave_playtest=world_definition == null and (cave_playtest or "--cave-test-respawn" in arguments)
	if cave_playtest:
		persistence_enabled=false
		test_persistence_override=false
	_snapshot.cave_playtest=cave_playtest
	_initialize_persistence_modules()
	mount.configure(self, world_definition == null)
	mount.rejected.connect(_operation_rejected)
	add_child(mount_panel)
	mount.changed.connect(func() -> void:
		mount_panel.refresh()
		_update_inventory())
	hud.mount_requested.connect(_toggle_mount_panel)
	add_child(guild_views)
	if world_definition == null:
		guild_views.configure(self)
		guild_views.sync(0.0)
	_snapshot.configure_modules(persistence_modules)
	_save_store = SaveStore.new(_snapshot.validate, save_directory)
	var art_load_error := ""
	if _read_world_on_start and _save_store.has_save():
		var existing: Dictionary = _save_store.read()
		if existing.ok:
			boot_mode = &"resume"
			incoming_snapshot = existing.state
		else:
			boot_mode = &"menu"
			art_load_error = _save_error_text(existing.error)
	add_child(session_menu)
	session_menu.action_requested.connect(_session_action)
	add_child(controller_settings)
	controller_settings.apply_requested.connect(_apply_controller_bindings)
	controller_settings.closed.connect(_controller_settings_closed)
	developer_panel.legacy_destinations = world_definition == null
	add_child(developer_panel)
	developer_panel.option_requested.connect(_developer_option)
	developer_panel.action_requested.connect(_developer_action)
	if _combat_test_enabled:
		_combat_test_panel = load("res://combat_test_panel.gd").new()
		add_child(_combat_test_panel)
		_combat_test_panel.settings_changed.connect(_apply_combat_test_settings)
		if world_definition.id == &"carlos_oak_spring_01a":
			_tower = load("res://combat_tower_session.gd").new()
			add_child(_tower)
			_tower.configure(self)
			_combat_test_panel.configure_tower(_tower)
	# Historical tests have exact timer and experimental-spend assertions.
	# Their explicit editor-only compatibility mode cannot change exports.
	momentum_default=not combat.legacy_momentum_contract
	combat.momentum.set_enabled(momentum_default)
	var automated := DisplayServer.get_name() == "headless" or "--verify" in arguments or "--benchmark" in arguments
	if automated and not test_persistence_override:
		persistence_enabled = false
	if not automated and controller_settings_path.is_empty(): controller_settings_path=PadBindings.PATH
	if not controller_settings_path.is_empty():
		var loaded:=PadBindings.read(controller_settings_path)
		_pad.set_bindings(loaded.bindings)
		_pad.set_aim_options(loaded.movement_facing,loaded.aim_assist)
		if not loaded.ok: hud.notify("تعذّر قراءة إعدادات اليد؛ استُخدم التوزيع الافتراضي.")
	hud.set_controller_bindings(_pad.bindings)
	hud.set_controller_aim_mode(_pad.movement_facing)
	if boot_mode == &"resume":
		load_result = _snapshot.apply_validated(self, incoming_snapshot)
		if load_result.ok:
			guild_views.sync(0.0)
			_start_session()
		else:
			_open_session_menu(_save_error_text(load_result.error))
	elif boot_mode == &"fresh" or (automated and not force_boot_menu and art_load_error.is_empty()):
		_start_session()
		if starter_kit == 1 and armory.state.owners.get(&"oak_bow") == &"oak":
			armory.state.owners[&"oak_bow"] = &"player"
			armory.state.equipped = &"oak_bow"
			_armory_changed()
		elif starter_kit == 2:
			var ids: Array[StringName] = [&"ember"]
			combat.setup_arcana(1, ids, false)
	else:
		_open_session_menu(art_load_error)
	_update_inventory()
	# Loading is not a new observation: keep legacy discovery/progress byte-for-
	# byte until the first actual running frame can reveal the new facilities.
	_update_context(boot_mode != &"resume" or not load_result.get("ok",false))
	add_child(probe)
	probe.configure(self, OS.get_cmdline_user_args())
	hud.set_modal_active(_modal_open() and not _pad_quick, equipment.is_open() or rest_panel.is_open() or progression_panel.is_open())
	if persistence_enabled:
		get_tree().auto_accept_quit = false

# Only gameplay pointer input activates independent aim. Keyboard-only
# movement retains the previous facing and heading behavior.
func _aim_allowed() -> bool:
	return session_started and not _modal_open() and _cave_loading_phase==0 and not mount.state.mounted and player.hp>0 and economy.player_job.is_empty()

func _aim_heading(fallback: Vector2) -> Vector2:
	if not _aim_allowed(): return fallback
	if _on_art_ground() and _aim.active and not _aim.directional:
		return _art_pointer_heading(_aim.screen_position, fallback)
	return _aim.heading(get_canvas_transform(),player.global_position+Combat.AIM_OFFSET,player.facing if _aim.active else fallback)

func _assist_pad_attack(heading: Vector2) -> Vector2:
	# Resolve once at action request in the physics tick, not during flight.
	if not _pad.using_pad or not _pad.aim_assist or not _aim_allowed(): return heading
	return combat.assisted_heading(heading)

func _normal_attack_heading() -> Vector2:
	# Clicks keep their exact event direction. Space uses live aim.
	if not _attack_direction.is_zero_approx(): return _attack_direction
	return _aim_heading(player.facing) if _aim.active else Vector2.ZERO

func _sync_aim_marker() -> void:
	if not _aim_allowed():
		_aim.clear()
		return
	var locked: Vector2=dodge.locked_heading() if dodge.active() else combat.committed_heading()
	var origin:=player.global_position+Combat.AIM_OFFSET
	if not locked.is_zero_approx():
		_sync_projected_aim_marker(origin,locked,true)
		return
	var desired:=_aim_heading(player.facing)
	var candidate:=false
	# Reuse the existing tiny directional marker. This is only a
	# live preview; do not feed the corrected direction into stick
	# input, actor facing or the committed attack state.
	if _aim.active and _aim.directional and _pad.using_pad and _pad.aim_assist and combat.weapon_id==&"bow":
		var solution: Dictionary=combat.assist_solution(desired)
		desired=solution.heading
		candidate=solution.target_id!=&""
	_sync_projected_aim_marker(origin,desired,false,candidate)

func _sync_momentum_meter() -> void:
	var gauge:=combat.momentum.enabled and not combat.special_title().is_empty()
	var arrows: int=combat.bow_cycle.remaining if combat.weapon_id==&"bow" else -1
	if not _aim_allowed() or (not gauge and arrows<0):
		_momentum_view.hide()
		return
	_momentum_view.sync_charge(combat.momentum.points if gauge else -1,player,arrows)

func _physics_process(delta: float) -> void:
	if not _controller_gameplay(): _pad.suspend()
	if _rest_wait_until>0.0:
		_step_rest_wait()
		return
	if rest_panel.is_open(): return
	if not session_started or session_menu.is_open() or developer_panel.is_open() or _cave_loading_phase!=0:
		_aim.clear()
		_momentum_view.hide()
		return
	if not _aim_allowed(): _aim.clear()
	var direction := Vector2.ZERO
	var load: int=armory.equipped_load()
	var ground_factor:=Weapons.ground_speed_factor(load)
	var speed := progression.walk_speed()*ground_factor
	var wants_sprint:=_pad.run_held if _pad.using_pad else Input.is_action_pressed(&"run")
	if not wants_sprint: _sprint_exhausted=false
	if not _modal_open():
		direction = _pad.movement() if _pad.using_pad else Input.get_vector(&"move_left", &"move_right", &"move_up", &"move_down")
	if mount.state.mounted:
		speed = exploration.horse_predicted_speed(delta,wants_sprint and not direction.is_zero_approx()) if hero_kit.enabled else Mount.SPEED
	elif hero_kit.enabled and exploration.horse_energy<100.0:
		exploration.horse_energy=minf(100.0,exploration.horse_energy+12.0*delta)
	var dodge_allowed: bool = not _modal_open() and not mount.state.mounted and player.hp > 0 and economy.player_job.is_empty()
	# Do not tear down an already committed dodge. New presses wait for balance.
	if combat.player_staggered() and not dodge.active():
		direction=Vector2.ZERO
		dodge_allowed=false
	if _enhancement_pending!=0:
		var keys:=_enhancement_pending
		_enhancement_pending=0
		if dodge_allowed:
			for index in range(3):
				if keys & (1<<index): combat.activate_enhancement(index)
	if _spell_pending!=&"":
		var spell_id:=_spell_pending
		var direction_for_spell:=_pending_cast_heading
		_spell_pending=&""
		_pending_cast_heading=Vector2.ZERO
		if dodge_allowed and not dodge.active() and not _interact_pending:
			combat.begin_spell(spell_id,_aim_heading(player.facing) if direction_for_spell.is_zero_approx() else direction_for_spell)
	var casting_now: bool=combat.casting.busy()
	if casting_now: speed*=0.70
	var guard_allowed: bool = dodge_allowed and combat.supports_guard()
	if combat.special.active() and (not dodge_allowed or combat.special.state.family!=combat.weapon_id):
		combat.cancel_special_preparation()
		combat.sync_special_view()
	if combat.sword_focus_active() and (not dodge_allowed or combat.weapon_id!=&"sword"):
		combat.cancel_sword_focus()
	var wants_guard:=(_pad.guard_held if _pad.using_pad else Input.is_action_pressed(&"guard")) or _guard_pending
	var guard_pressed:=_guard_pending
	_guard_pending=false
	# Sword remains held; timed hammer/spear defense needs a new
	# press. Release does not cancel a paid committed window.
	if not wants_guard and not combat.guard.timed_active(): combat.guard.reset()
	elif not guard_allowed: combat.guard.cancel()
	if dodge.active() and not dodge_allowed: dodge.cancel()
	if _dodge_pending:
		_dodge_pending=false
		if dodge_allowed and combat.can_roll_during_attack():
			var heading: Vector2 = (_aim_heading(player.facing) if _pad.using_pad else player.facing) if direction.is_zero_approx() else direction
			if dodge.state.cooldown<=0.0:
				var roll_cost:=Weapons.action_cost(Resources.DODGE_COST,load)
				if not combat.resources.can_spend_stamina(roll_cost): combat.resource_rejected()
				elif dodge.begin(heading,load):
					combat.resources.spend_stamina(roll_cost)
					combat.commit_roll_cancel()
	# F/current guard mapping is a distinct lateral step for paired
	# daggers. Normal roll wins simultaneous requests; both share one
	# clock and the established no-cancel-before-contact contract.
	if guard_pressed and not _interact_pending and dodge_allowed and not combat._has_shield() and combat.weapon_id==&"dagger" and armory.equipped_family()==&"dagger" and not dodge.active() and dodge.state.cooldown<=0.0 and combat.can_roll_during_attack():
		if not combat.resources.can_spend_stamina(Dodge.STEP_COST): combat.resource_rejected()
		elif dodge.begin_sidestep(_aim_heading(player.facing),direction):
			combat.resources.spend_stamina(Dodge.STEP_COST)
			combat.commit_roll_cancel()
	var dodging_this_frame: bool = dodge.active()
	var stepping_this_frame: bool=dodge.sidestepping()
	var step_facing: Vector2=dodge.locked_heading() if stepping_this_frame else Vector2.ZERO
	var guard_requested:=guard_pressed if not combat._has_shield() and combat.weapon_id in [&"axe",&"spear"] else wants_guard
	if guard_requested and guard_allowed and not dodging_this_frame and not combat.guard.active() and not combat.guard.broken and combat.can_switch_weapon() and combat._attack_cooldown<=0.0:
		var heading: Vector2=_aim_heading(player.facing if direction.is_zero_approx() else direction)
		if not combat.begin_guard(heading) and guard_pressed and not combat.resources.can_spend_stamina(combat.guard_start_cost()): combat.resource_rejected()
	var guarding_this_frame: bool=combat.guard.active()
	if _special_pending:
		_special_pending=false
		if dodge_allowed and not guarding_this_frame and not dodging_this_frame:
			var heading: Vector2=_aim_heading(player.facing if direction.is_zero_approx() else direction)
			combat.begin_special(_assist_pad_attack(heading))
	var legacy_special_this_frame: bool=combat.special.active()
	var special_this_frame: bool=legacy_special_this_frame or combat.sword_focus_active() or casting_now
	if legacy_special_this_frame:
		player.facing=combat.special.state.direction
		if combat.special.dagger_active():
			# The short committed approach is integrated by combat.tick.
			direction=Vector2.ZERO
			speed=0.0
		elif combat.special.state.family==&"dagger":
			speed*=Special.DAGGER_MOVE_FACTOR
		elif combat.special.spear_active():
			speed*=Spear.MOVE_FACTOR
		else:
			direction=Vector2.ZERO
			speed=0.0
	if guarding_this_frame:
		player.facing=combat.guard.state.direction
		speed*=combat.guard.movement_factor()
	combat.sync_guard_view()
	if dodging_this_frame:
		direction=dodge.state.direction
		var roll_factor:=1.0 if stepping_this_frame else Weapons.roll_speed_factor(dodge.state.get("load",load))
		speed=dodge.motion_speed()*roll_factor*minf(1.0,float(dodge.state.remaining)/maxf(delta,Dodge.EPS))
	# A new normal sword stroke begins before movement so its slowdown applies
	# on the commitment frame as well. Keep E/portal interaction priority.
	if _attack_pending and combat.weapon_id in [&"sword",&"bow",&"axe",&"spear",&"dagger"] and not _interact_pending:
		_attack_pending=false
		if not special_this_frame and not guarding_this_frame and not dodging_this_frame and not _modal_open():
			combat.attack(_assist_pad_attack(_normal_attack_heading()))
		_attack_direction=Vector2.ZERO
	var sword_this_frame: bool=combat.sword_combo.active()
	if sword_this_frame:
		speed*=combat.sword_movement_factor()
	var bow_draw_this_frame: bool=combat._pending_weapon==&"bow"
	if bow_draw_this_frame: speed*=0.65
	var axe_factor: float=combat.axe_movement_factor() if not dodging_this_frame else 1.0
	speed*=axe_factor
	var spear_factor: float=combat.spear_movement_factor() if not dodging_this_frame else 1.0
	speed*=spear_factor
	var dagger_factor: float=combat.dagger_movement_factor() if not dodging_this_frame else 1.0
	speed*=dagger_factor
	var sprinting:=false
	var run_cost:=Resources.SPRINT_PER_SECOND*delta*(0.65 if combat.enhancements.active(&"stride") else 1.0)
	if wants_sprint and not casting_now and not _sprint_exhausted and not mount.state.mounted and not dodging_this_frame and not guarding_this_frame and not special_this_frame and not sword_this_frame and not bow_draw_this_frame and axe_factor>=1.0 and spear_factor>=1.0 and dagger_factor>=1.0 and not direction.is_zero_approx():
		if combat.resources.can_spend_stamina(run_cost):
			speed=progression.run_speed()*ground_factor
			sprinting=true
		else:
			# Holding Shift after exhaustion never oscillates between walk/run.
			# Walk freely to recover; release Shift to try sprinting again.
			_sprint_exhausted=true
			combat.resource_rejected()
	var previous_position := player.position
	player.show_dodge(dodging_this_frame,dodge.state.direction if stepping_this_frame else Vector2.ZERO)
	combat.sync_combat_presentation(dodge.progress())
	var travel_scale := 1.0
	if _combat_test_panel != null and not mount.state.mounted and not dodging_this_frame \
			and not special_this_frame and not _attack_pending and combat.can_switch_weapon():
		travel_scale = float(_combat_test_panel.speed)
	player.drive(direction, speed, delta, sprinting, travel_scale)
	if stepping_this_frame: player.face_aim(step_facing)
	if guarding_this_frame: player.facing=combat.guard.state.direction
	if sword_this_frame: player.facing=combat.sword_combo.state.aim
	if legacy_special_this_frame and (combat.special.state.family==&"dagger" or combat.special.spear_active()): player.facing=combat.special.state.direction
	if bow_draw_this_frame: player.facing=combat._pending_direction
	if axe_factor<1.0: player.facing=combat._pending_direction if combat._pending_weapon==&"axe" else combat._effect._direction
	if spear_factor<1.0: player.facing=combat._pending_direction if combat._pending_weapon==&"spear" else combat._effect._direction
	if dagger_factor<1.0: player.face_aim(combat.committed_heading())
	if sprinting and player.position.distance_to(previous_position)>0.04:
		combat.resources.spend_stamina(run_cost)
	dodge.advance(delta)
	if stepping_this_frame and not dodge.active(): player.show_dodge(false)
	if not _in_tower():
		mount.constrain_travel(previous_position)
		mount.sync()
		mount.advance(delta)
	if _interact_pending:
		_interact_pending = false
		if not special_this_frame and not combat.axe_focus_recovering() and not combat.spear_focus_recovering() and not combat.dagger_focus_recovering() and not guarding_this_frame and not dodging_this_frame and not mount_panel.is_open() and not atlas.is_open() and not equipment.is_open() and not livelihood.is_open() and not news_panel.is_open() and not guild_panel.is_open() and not progression_panel.is_open():
			_interact(DisplayServer.get_name()!="headless")
	if _cave_loading_phase!=0: return
	if _attack_pending:
		_attack_pending = false
		if not special_this_frame and not guarding_this_frame and not dodging_this_frame and not _modal_open():
			combat.attack(_assist_pad_attack(_normal_attack_heading()))
		_attack_direction = Vector2.ZERO
	# Translation is independent of facing. Committed aim wins over the
	# live pointer; dodging keeps its travel direction.
	if _aim.active and _aim_allowed() and not dodging_this_frame:
		var locked: Vector2=combat.committed_heading()
		player.face_aim(locked if not locked.is_zero_approx() else _aim_heading(player.facing))
	# A modal/work interaction must not start an uncommitted follow-up.
	if _modal_open() or not economy.player_job.is_empty():
		combat.sword_combo.discard_buffer()
		combat.discard_hammer_buffer()
		combat.discard_spear_buffer()
		combat.discard_dagger_buffer()

	if _in_tower():
		if combat.tick(delta):
			_update_inventory()
		if player.hp <= 0:
			_tower.reset_encounter()
			hud.notify("أُعيدت المواجهة من شعلة الاستراحة.")
		combat.sync_guard_view()
		_sync_camera_frame()
		_sync_aim_marker()
		_tower.refresh()
		return

	for step in clock.rate:
		_world_step(delta, delta if step == 0 else 0.0)
	_sync_caravan_views(delta)
	guild_views.sync(delta)
	if combat.tick(delta):
		_update_inventory()
	if player.hp <= 0:
		combat._clear_attacks()
		_return_to_village()
	combat.sync_guard_view()
	if recovery.advance(player, delta, _player_in_combat()): _update_inventory()
	_sync_camera_frame()
	_sync_aim_marker()
	_update_context()

func _world_step(delta: float, combat_delta: float) -> void:
	clock.advance_step(delta)
	if world_definition != null:
		lifecycle.advance(clock.hours, player.position)
		return
	for resident in residents.values(): resident.advance(clock.hour, delta)
	if is_instance_valid(_west_life):
		_west_life.advance(clock.hour, clock.day, delta)
	guild.tick_travel_and_combat(delta, clock.hours, player.position, player.hp, combat_delta)
	if player.hp <= 0:
		combat._clear_attacks()
		_return_to_village()
	economy.advance_travel(delta)
	_economy_elapsed += delta
	if _economy_elapsed >= 0.15:
		_economy_elapsed = 0.0
		economy.set_player_presence(player.position)
		var economy_started := Time.get_ticks_usec()
		economy.advance(clock.hours)
		guild.advance(clock.hours)
		economy_tick_max_usec = maxi(economy_tick_max_usec, Time.get_ticks_usec() - economy_started)
		for id in residents:
			residents[id].set_activity(economy.activity_for(id))
		var pending: bool = not economy.player_job.is_empty()
		if _player_was_working and not pending:
			hud.notify(Feedback.message(&"left_work") if economy.last_error == &"left_work" else "انتهى العمل. راجع حقيبتك ورصيدك.")
		_player_was_working = pending
		_refresh_livelihood()
		_refresh_guild()
		_update_inventory()
		for village in BUYERS:
			var buyer_present: bool = residents[BUYERS[village]].position.distance_to(MARKET_SPOTS[village]) <= REACH
			var sold := trade.settle(village, clock.hours, buyer_present)
			for resource in sold:
				hud.notify("اشترى %s %s من عرضك." % [residents[BUYERS[village]].definition.title, RESOURCE_NAMES[resource]])
	lifecycle.advance(clock.hours, player.position)
	economic_recovery.advance(clock.hours)

func _process(delta: float) -> void:
	# Hide even while physics is paused or a modal is opened.
	if not _aim_allowed():
		_aim.clear()
		_momentum_view.hide()
	if not _controller_gameplay(): _pad.suspend()
	_poll_save()
	_sync_pad_menu()
	if developer_busy: return
	if _cave_loading_phase!=0:
		_poll_cave_loading()
		return
	hud.set_modal_active(_modal_open() and not _pad_quick, equipment.is_open() or rest_panel.is_open() or progression_panel.is_open())
	if not session_started:
		_slice_audio.suspend()
		developer_panel.show_poise_readout(false,"")
		return
	if _in_tower():
		if _combat_test_panel.is_open() and _modal_open():
			_combat_test_panel.close()
		hud.update_discovery(delta, false)
		_slice_audio.suspend()
		return
	hud.update_discovery(delta, not _modal_open() and not _player_in_combat()
		and not dodge.active() and combat.can_switch_weapon())
	_refresh_poise_readout()
	_refresh_arcana_slots()
	stream.update_position(player.position)
	mount.sync()
	if mount_panel.is_open(): mount_panel.refresh()
	if _combat_test_panel != null and _combat_test_panel.is_open() and _modal_open():
		_combat_test_panel.close()
	_update_environment()
	_update_p8_review_presentation(delta)
	_slice_audio.update_scene(self, delta, not _modal_open())
	atlas.update_player(player.position, discovered)
	_status_elapsed += delta
	if _perf_visible and _status_elapsed >= 0.5:
		_status_elapsed = 0.0
		hud.show_performance(probe.performance_text())
	if persistence_enabled and not session_menu.is_open() and not developer_panel.is_open():
		_autosave_elapsed += delta
		if (_autosave_elapsed >= AUTOSAVE_SECONDS or _save_milestone_pending) and _save_thread == null:
			_save_milestone_pending = false
			_autosave_elapsed = 0.0
			_save_async()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventJoypadMotion or event is InputEventJoypadButton: return
	if event is InputEventKey and event.pressed and not event.is_echo(): _leave_controller()
	if not session_started or session_menu.is_open() or rest_panel.is_open() or developer_panel.is_open() or _cave_loading_phase!=0:
		return
	if event is InputEventMouseMotion:
		if _pad.using_pad and event.relative.length()<2.0: return
		_leave_controller()
		if _aim_allowed(): _aim.observe(event.position)
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		_leave_controller()
		if not _modal_open():
			if _aim_allowed(): _aim.observe(event.position)
			# Use the click event position, not a later cursor sample. This
			# also makes real mouse-event regression fixtures deterministic.
			var click_world: Vector2=get_canvas_transform().affine_inverse()*event.position
			_attack_direction = _art_pointer_heading(event.position, player.facing) if _on_art_ground() else (click_world - player.position - Combat.AIM_OFFSET).normalized()
			_attack_pending = true
		return
	if world_definition != null and _combat_test_panel == null and event is InputEventKey \
			and event.pressed and not event.is_echo() and event.physical_keycode == KEY_F10:
		_restore_world_session.call_deferred()
		return
	if hud.compact_gameplay and event is InputEventKey and event.pressed and not event.is_echo() and event.physical_keycode == KEY_F6:
		if not _modal_open(): _cycle_world_speed()
		return
	if event is InputEventKey and event.pressed and not event.is_echo() and event.physical_keycode==KEY_F1:
		if not _modal_open(): hud.toggle_help()
		return
	if event is InputEventKey and event.pressed and not event.is_echo() and event.physical_keycode==KEY_F7:
		if not _modal_open():
			var changed := (_slice_quality+1)%SliceQuality.NAMES.size()
			_set_slice_quality(changed)
			var can_write := persistence_enabled and (not authoring_start.is_finite() or slice_quality_path != SliceQuality.FILE)
			var status := SliceQuality.write(_slice_quality, slice_quality_path) if can_write else OK
			hud.notify("جودة الزينة: " + SliceQuality.NAMES[_slice_quality] + ("" if status==OK else " · لم تُحفظ" ))
		return
	if event.is_action_pressed(&"spell_spark") and not event.is_echo():
		if not _modal_open():
			_pending_cast_heading=Vector2.ZERO
			_spell_pending=&"spark"
	elif event.is_action_pressed(&"spell_mend") and not event.is_echo():
		if not _modal_open():
			_pending_cast_heading=Vector2.ZERO
			_spell_pending=&"mend"
	elif event is InputEventKey and event.pressed and not event.is_echo() and event.physical_keycode in [KEY_7,KEY_8,KEY_9]:
		if not _modal_open(): _enhancement_pending|=1<<int(event.physical_keycode-KEY_7)
	elif event.is_action_pressed(&"interact"):
		_interact_pending = true
	elif event.is_action_pressed(&"dodge") and not event.is_echo():
		if not _modal_open(): _dodge_pending=true
	elif event.is_action_pressed(&"guard") and not event.is_echo():
		if not _modal_open(): _guard_pending=true
	elif event.is_action_released(&"guard"):
		if combat.weapon_id not in [&"axe",&"spear",&"dagger"]:
			_guard_pending=false
			combat.guard.reset()
			player.show_sword_guard(false,Vector2.ZERO)
	elif event.is_action_pressed(&"special"):
		if not _modal_open(): _special_pending=true
	elif event.is_action_pressed(&"talk"):
		_talk_cave_contact()
	elif event.is_action_pressed(&"attack") and not event.is_echo():
		_attack_direction=Vector2.ZERO
		_attack_pending = true
	elif event.is_action_pressed(&"equipment"):
		_toggle_equipment()
	elif event.is_action_pressed(&"news"):
		_toggle_news()
	elif event.is_action_pressed(&"guild"):
		_toggle_guild()
	elif event.is_action_pressed(&"progression"):
		_toggle_progression()
	elif event.is_action_pressed(&"mount"):
		_toggle_mount_panel()
	elif event.is_action_pressed(&"equip_sword"):
		_equip(&"sword")
	elif event.is_action_pressed(&"equip_axe"):
		_equip(&"axe")
	elif event.is_action_pressed(&"equip_bow"):
		_equip(&"bow")
	elif event.is_action_pressed(&"equip_spear"):
		_equip(&"spear")
	elif event.is_action_pressed(&"equip_dagger"):
		_equip(&"dagger")
	elif event.is_action_pressed(&"atlas"):
		_toggle_atlas()
	elif event.is_action_pressed(&"diagnostics"):
		_perf_visible = not _perf_visible
		_status_elapsed = 0.5
		if not _perf_visible:
			hud.show_performance("")
	elif event.is_action_pressed(&"save_game"):
		if persistence_enabled:
			var result := save_now()
			hud.notify("حُفظ العالم." if result.ok else _save_error_text(result.error))

# Controller is a second input adapter for the same authoritative
# game actions, not a parallel combat implementation.
# Select one visible UI scope; never navigate through a lower CanvasLayer.
func _actual_menu_root() -> Control:
	if controller_settings.is_open(): return controller_settings._overlay
	if developer_panel.is_open(): return developer_panel._overlay
	if session_menu.is_open(): return session_menu._overlay
	if rest_panel.is_open(): return rest_panel.overlay
	if mount_panel.is_open(): return mount_panel._overlay
	if progression_panel.is_open(): return progression_panel._overlay
	if guild_panel.is_open(): return guild_panel._overlay
	if news_panel.is_open(): return news_panel._overlay
	if livelihood.is_open(): return livelihood._overlay
	if equipment.is_open(): return equipment._overlay
	if atlas.is_open(): return atlas._overlay
	if hud.is_market_open(): return hud._market
	return null

func _keyboard_review_panel(panel: Control) -> bool:
	return panel != null and (world_definition != null or panel in [rest_panel.overlay, progression_panel._overlay, equipment._overlay])

func _sync_pad_menu() -> void:
	if (not _pad.using_pad and not _keyboard_menu_focus) or not _pad_focus or _cave_loading_phase!=0 or developer_busy:
		_pad_menu.clear()
		return
	var panel:=_actual_menu_root()
	if not _pad.using_pad and not _keyboard_review_panel(panel):
		_keyboard_menu_focus = false
		_pad_menu.clear()
		return
	if panel!=null: _pad_quick=false
	elif _pad_quick: panel=hud._chrome
	hud.show_arcana_quick(_pad_quick and hero_kit.enabled and combat.arcana_enabled,combat.enhancements.equipped.size())
	var preferred: Control=null
	if panel==session_menu._overlay:
		if session_menu._confirm_new: preferred=session_menu._new
		elif session_started and not session_menu._resume.disabled: preferred=session_menu._resume
		elif not session_menu._continue.disabled: preferred=session_menu._continue
		else: preferred=session_menu._new
	elif panel==equipment._overlay: preferred=equipment._items
	elif panel==progression_panel._overlay:
		preferred=progression_panel._confirm if progression_panel._selection != &"" else progression_panel._buttons.get(progression_panel._tab)
	elif panel==livelihood._overlay and livelihood._smith.is_visible_in_tree() and livelihood._smith._items.item_count>0:
		preferred=livelihood._smith._items
	elif panel==atlas._overlay: preferred=atlas._picker
	elif panel==hud._chrome: preferred=hud._dock_buttons.get(&"equipment")
	_pad_menu.sync(panel,preferred)

func _close_pad_quick() -> void:
	_pad_quick=false
	hud.show_arcana_quick(false,0)
	_pad_menu.clear()
	hud.close_help()

func _open_pad_quick() -> void:
	if not _controller_gameplay(): return
	_quick_cast_heading=_aim_heading(player.facing)
	_discard_pad_intent()
	_aim.clear()
	_pad_quick=true
	hud.set_modal_active(false)
	_sync_pad_menu()

func _queue_pad_arcana(index: int) -> void:
	if not _pad_quick or not hero_kit.enabled or not combat.arcana_enabled: return
	var chosen_heading:=_quick_cast_heading
	_close_pad_quick()
	_discard_pad_intent()
	if not _aim_allowed(): return
	if index in [0,1]:
		_spell_pending=&"spark" if index==0 else &"mend"
		_pending_cast_heading=chosen_heading
	elif index>=2 and index<2+combat.enhancements.equipped.size():
		_enhancement_pending|=1<<(index-2)

func _controller_gameplay() -> bool:
	return _pad_focus and session_started and not _modal_open() and _cave_loading_phase==0 and player.hp>0

func _discard_pad_intent() -> void:
	_pad.suspend()
	_attack_pending=false
	_attack_direction=Vector2.ZERO
	_interact_pending=false
	_special_pending=false
	_dodge_pending=false
	_guard_pending=false

func _leave_controller() -> void:
	if not _pad.using_pad: return
	_discard_pad_intent()
	_pad.use_keyboard()
	_close_pad_quick()
	_aim.clear()
	hud.set_controller_mode(false)

func _joy_connection_changed(id: int,connected: bool) -> void:
	if connected or not is_node_ready(): return
	var was_pad:=_pad.using_pad
	if not _pad.disconnected(id): return
	if was_pad:
		_discard_pad_intent()
		_close_pad_quick()
		_aim.clear()
		combat.guard.reset()
		player.show_sword_guard(false,Vector2.ZERO)
		hud.set_controller_mode(false)

func _cycle_owned_weapon(step: int) -> void:
	if not _aim_allowed() or dodge.active() or not combat.can_switch_weapon(): return
	var families: Array[StringName]=Weapons.IDS
	var start:=families.find(combat.weapon_id)
	if start<0: start=-1 if step>0 else 0
	for offset in range(1,families.size()+1):
		var family:=families[posmod(start+step*offset,families.size())]
		if armory.preferred_item(family)!=&"":
			if family!=combat.weapon_id: _equip(family)
			return

func _controller_event(event: InputEvent) -> void:
	if not _pad_focus or _pad_session_pending: return
	var was_pad:=_pad.using_pad
	var allowed:=_controller_gameplay()
	var action:=_pad.observe(event,allowed)
	if not _pad.using_pad: return
	_keyboard_menu_focus = false
	if not was_pad:
		_aim.clear()
		hud.set_controller_mode(true)
	if _cave_loading_phase!=0 or developer_busy: return
	if action==&"dismiss" or action==&"back":
		_discard_pad_intent()
		if _pad_quick:
			_close_pad_quick()
			if action==&"dismiss" and session_started: _open_session_menu()
		else: _dismiss_current()
		_sync_pad_menu()
		return
	if not allowed:
		_pad.suspend()
		# Never redirect a confirm to a fallback control that the player
		# did not see selected. The first press can acquire focus only.
		var previous: Control=_pad_menu.current
		var scope: Control=_pad_menu.root
		_sync_pad_menu()
		if action in [&"menu_left",&"menu_right",&"menu_up",&"menu_down"]:
			session_menu.cancel_pad_exit()
		match action:
			&"menu_left": _pad_menu.move(Vector2.LEFT)
			&"menu_right": _pad_menu.move(Vector2.RIGHT)
			&"menu_up": _pad_menu.move(Vector2.UP)
			&"menu_down": _pad_menu.move(Vector2.DOWN)
			&"menu_confirm":
				if is_instance_valid(previous) and previous==_pad_menu.current and scope==_pad_menu.root:
					_pad_confirming=true
					_pad_menu.confirm()
					_pad_confirming=false
		if is_inside_tree(): _sync_pad_menu()
		return
	if _aim_allowed() and not _pad.aim().is_zero_approx():
		_aim.observe_direction(_pad.aim())
	match action:
		&"quick_menu": _open_pad_quick()
		&"attack":
			if _aim_allowed():
				var move:=_pad.movement()
				_attack_direction=_aim_heading(player.facing if move.is_zero_approx() else move.normalized())
				_attack_pending=true
		&"special":
			if _aim_allowed(): _special_pending=true
		&"dodge":
			if _aim_allowed(): _dodge_pending=true
		&"guard":
			if _aim_allowed(): _guard_pending=true
		&"interact": _interact_pending=true
		&"talk": _talk_cave_contact()
		&"equipment": _toggle_equipment()
		&"atlas": _toggle_atlas()
		&"progression": _toggle_progression()
		&"mount": _toggle_mount_panel()
		&"previous_weapon": _cycle_owned_weapon(-1)
		&"next_weapon": _cycle_owned_weapon(1)
	if not _controller_gameplay():
		_discard_pad_intent()
		_sync_pad_menu()

func _keyboard_review_action(event: InputEventKey) -> bool:
	if not event.pressed or event.is_echo() or not _keyboard_review_panel(_actual_menu_root()): return false
	var key: Key = event.keycode if event.keycode != KEY_NONE else event.physical_keycode
	if key not in [KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT, KEY_ENTER, KEY_KP_ENTER]: return false
	if get_viewport().gui_get_focus_owner() is LineEdit: return false
	_leave_controller()
	_keyboard_menu_focus = true
	_sync_pad_menu()
	match key:
		KEY_UP: _pad_menu.move(Vector2.UP)
		KEY_DOWN: _pad_menu.move(Vector2.DOWN)
		KEY_LEFT: _pad_menu.move(Vector2.LEFT)
		KEY_RIGHT: _pad_menu.move(Vector2.RIGHT)
		KEY_ENTER, KEY_KP_ENTER: _pad_menu.confirm()
	_sync_pad_menu()
	return true

func _input(event: InputEvent) -> void:
	if not is_node_ready(): return
	if event is InputEventJoypadMotion or event is InputEventJoypadButton:
		# Consume the native event before any UI callback. In particular
		# a New/Continue transition must not leave an old viewport access.
		get_viewport().set_input_as_handled()
		_controller_event(event)
		return
	if _pad_session_pending:
		get_viewport().set_input_as_handled()
		return
	if _combat_test_panel != null and event is InputEventKey and event.pressed and not event.is_echo() \
			and event.physical_keycode == KEY_F10:
		if _combat_test_panel.is_open() or (session_started and not _modal_open() and _cave_loading_phase == 0):
			_combat_test_panel.toggle()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and _keyboard_review_action(event):
		get_viewport().set_input_as_handled()
		return
	if (event is InputEventKey and event.pressed and not event.is_echo()) or (event is InputEventMouseButton and event.pressed) or (event is InputEventMouseMotion and event.relative.length()>=2.0):
		_keyboard_menu_focus = false
		_leave_controller()
	# Observe motion over passive HUD chrome, but only unhandled clicks
	# commit an attack (UI clicks do not attack).
	if event is InputEventMouseMotion and not _pad.using_pad and _aim_allowed(): _aim.observe(event.position)
	# Available from the main menu, in play and from modal panels.
	if event.is_action_pressed(&"toggle_fullscreen") and not event.is_echo():
		if DisplayServer.get_name()!="headless":
			var window:=get_window()
			window.mode=Window.MODE_WINDOWED if window.mode==Window.MODE_FULLSCREEN or window.mode==Window.MODE_EXCLUSIVE_FULLSCREEN else Window.MODE_FULLSCREEN
		get_viewport().set_input_as_handled()
		return
	if _cave_loading_phase!=0:
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed(&"developer_tools") and not event.is_echo():
		if not developer_busy and not _in_tower():
			if developer_panel.is_open(): developer_panel.close()
			elif session_started and not _modal_open(): _open_developer_panel()
		get_viewport().set_input_as_handled()
		return
	if developer_panel.is_open():
		if event.is_action_pressed(&"dismiss"):
			if not developer_busy: developer_panel.close()
			get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed(&"dismiss"):
		_dismiss_current()
		get_viewport().set_input_as_handled()

func _dismiss_current() -> void:
	if rest_panel.is_open():
		rest_panel.close()
		return
	if controller_settings.is_open(): controller_settings.back()
	elif developer_panel.is_open():
		if not developer_busy: developer_panel.close()
	elif session_menu.is_open():
		if session_menu._confirm_new: session_menu.cancel_new()
		elif session_menu.cancel_pad_exit(): pass
		elif session_started: _resume_session()
	elif mount_panel.is_open(): mount_panel.close()
	elif news_panel.is_open(): news_panel.close()
	elif progression_panel.is_open(): progression_panel.close()
	elif guild_panel.is_open(): guild_panel.close()
	elif livelihood.is_open(): livelihood.close()
	elif equipment.is_open(): equipment.close()
	elif atlas.is_open(): atlas.close()
	elif hud.is_market_open(): hud.close_market()
	elif hud.close_help(): pass
	elif session_started: _open_session_menu()

func _open_developer_panel() -> void:
	_close_pad_quick()
	_pad.suspend()
	_aim.clear()
	combat.sword_combo.discard_buffer()
	combat.discard_hammer_buffer()
	combat.discard_spear_buffer()
	combat.discard_dagger_buffer()
	_interact_pending=false
	_attack_pending=false
	_attack_direction=Vector2.ZERO
	_dodge_pending=false
	_special_pending=false
	_guard_pending=false
	var message := DEVELOPER_HELP if world_definition == null else "تؤثر أدوات الاختبار في الجلسة الحالية."
	if cave_playtest: message = "جلسة اختبار دون حفظ. أعد تشغيل اللعبة للعودة إلى الحفظ المعتاد."
	developer_panel.refresh(developer_options, message)
	developer_panel.open()
	_refresh_poise_readout()

func _refresh_poise_readout() -> void:
	var enabled: bool=developer_options.get(&"poise_debug",false) and not _modal_open()
	developer_panel.show_poise_readout(enabled,combat.poise_debug_text() if enabled else "")

func _developer_option(id: StringName) -> void:
	if not developer_panel.is_open() or developer_busy or not DeveloperPanel.OPTIONS.has(id): return
	developer_options[id]=not developer_options.get(id,false)
	var was_momentum: bool=combat.momentum.enabled
	combat.apply_test_options(developer_options)
	_update_inventory()
	_update_context(false)
	if was_momentum and not combat.momentum.enabled:
		developer_panel.refresh(developer_options,"أوقف خيار التدريب الزخم وأعاد المؤقت.")
		return
	developer_panel.refresh(developer_options,"تم تحديث الخيار." if not cave_playtest else "تم تحديث الخيار · جلسة دون حفظ.")
	_refresh_poise_readout()

func _developer_action(id: StringName) -> void:
	if not developer_panel.is_open() or developer_busy: return
	match id:
		&"close": developer_panel.close()
		&"momentum":
			if not combat.set_momentum_mode(not combat.momentum.enabled):
				developer_panel.refresh(developer_options,"أوقف خيارات التدريب وانتظر انتهاء الهجوم والسهام.")
				return
			_update_context(false)
			developer_panel.refresh(developer_options,"الزخم: يبدأ من الصفر ويُشحن بالإصابات العادية." if combat.momentum.enabled else "عادت القدرة إلى المؤقت المعتاد.")
		&"reset":
			developer_options.clear()
			combat.apply_test_options(developer_options)
			combat.ability.cancel()
			combat.momentum.set_enabled(momentum_default)
			_update_inventory()
			_update_context(false)
			developer_panel.refresh(developer_options,"عادت قواعد القتال المعتادة." if not cave_playtest else "عادت قواعد القتال · تبقى هذه الجلسة دون حفظ.")
			_refresh_poise_readout()
		&"arcana_kit", &"arcana_slots", &"arcana_cycle":
			var in_combat:=_player_in_combat() or combat.casting.busy()
			var count: int=combat.enhancements.slots
			var ids: Array[StringName]=combat.enhancements.equipped.duplicate()
			if id==&"arcana_slots":
				count=3
				ids.assign([&"ember",&"power",&"stride"])
			elif id==&"arcana_kit" and ids.is_empty(): ids.append(&"ember")
			elif id==&"arcana_cycle":
				var defs: Array=Combat.Enhancements.DATA.keys()
				var index:=defs.find(ids[0])+1 if not ids.is_empty() else 0
				for offset in defs.size():
					var choice: StringName=defs[(index+offset)%defs.size()]
					if not ids.has(choice):
						if ids.is_empty(): ids.append(choice)
						else: ids[0]=choice
						break
			var configured: bool=combat.setup_arcana(count,ids,in_combat)
			developer_panel.refresh(developer_options,"السحر Z / X · التعزيز 7–9" if configured else "غيّر التجهيزات خارج القتال.")
		&"grant_weapons":
			var added: int=armory.grant_test_weapons()
			_update_inventory()
			var note: String="أضيفت %d أسلحة إلى الحقيبة دون شراء." % added if added>0 else "جميع أنواع الأسلحة متاحة في حقيبتك."
			if cave_playtest: note+=" · جلسة دون حفظ."
			developer_panel.refresh(developer_options,note)
		&"grant_horse":
			if world_definition != null: return
			var granted: bool=mount.grant_test_horse()
			var note: String="أصبح حصان عين السنديان ملكك دون شراء. موقعه لم يتغير." if granted else "الحصان ملكك بالفعل."
			if cave_playtest: note+=" · جلسة دون حفظ."
			developer_panel.refresh(developer_options,note)
		&"revive":
			_developer_revive()
		&"village",&"entrance",&"goblin",&"archer",&"guardian":
			_developer_travel(id)

func _developer_revive() -> void:
	if progression.uses_souls() and persistence_enabled:
		developer_panel.refresh(developer_options, "إحياء التجربة متاح في جلسة اختبار دون حفظ.")
		return
	var region: Resource=stream.region_at(player.position)
	for threat in combat.all_threats():
		if threat.id!=CaveInterior.GUARDIAN_ID: continue
		if lifecycle.state.lives[threat.id].generation>=0 and lifecycle.can_test_respawn(threat,region.id,player.position) and not cave_playtest:
			# Existing canonical saves intentionally forbid a second guardian
			# life. Reuse the already supported read-only cave test rules.
			_finish_save()
			cave_playtest=true
			persistence_enabled=false
			lifecycle.cave_playtest=true
			_snapshot.cave_playtest=true
		break
	var count: int=lifecycle.test_respawn_region(region.id,player.position)
	_update_inventory()
	_sync_cave_chest()
	var note: String="عاد %d من الوحوش. ابتعد عن الجثث إن بقي بعضها." % count
	if cave_playtest: note+=" · جلسة دون حفظ."
	developer_panel.refresh(developer_options,note)

func _developer_travel(id: StringName) -> void:
	if world_definition != null:
		developer_panel.refresh(developer_options, "لا توجد وجهة تطوير مسجلة لهذا العالم.")
		return
	# Do not teleport a horse, interrupt a job, or relocate an escort
	# contract. The owner can finish/dismount first.
	if mount.state.mounted or not economy.player_job.is_empty():
		developer_panel.refresh(developer_options,"انزل عن الحصان وأنهِ العمل قبل التنقل السريع.")
		return
	for contract in guild.contracts.values():
		if contract.status==&"active" and contract.escort==&"player":
			developer_panel.refresh(developer_options,"أنه مهمة المرافقة قبل التنقل السريع.")
			return
	var old: Vector2=player.position
	var old_region: StringName=stream.region_at(old).id
	var region: StringName=&"oak" if id==&"village" else CaveInterior.REGION_ID
	var destination:=SPAWN if id==&"village" else CaveInterior.ARRIVAL
	var enemy: Dictionary={}
	var target_id: StringName={&"goblin":CaveInterior.GOBLIN_ID,&"archer":CaveInterior.ARCHER_ID,&"guardian":CaveInterior.GUARDIAN_ID}.get(id,&"")
	developer_busy=true
	developer_panel.refresh(developer_options,"تهيئة المنطقة…",true)
	lifecycle.advance(clock.hours,old)
	if not stream.ensure_region(region):
		developer_busy=false
		developer_panel.refresh(developer_options,"تعذر تحميل المنطقة.")
		return
	# Let the newly mounted collision bodies enter the physics space.
	await get_tree().physics_frame
	await get_tree().physics_frame
	if target_id!=&"":
		for threat in combat.all_threats():
			if threat.id==target_id:
				enemy=threat
				break
		if not enemy.is_empty():
			destination=enemy.actor.position if is_instance_valid(enemy.actor) else enemy.home
	var candidates: Array[Vector2]=[]
	if enemy.is_empty():
		candidates.append(destination)
	else:
		for radius in [36.0,52.0,68.0]:
			for direction in [Vector2.DOWN,Vector2.LEFT,Vector2.RIGHT,Vector2.UP,Vector2(1,1).normalized(),Vector2(-1,1).normalized()]:
				candidates.append(destination+direction*radius)
	var landing:=Vector2.INF
	for point in candidates:
		if region==CaveInterior.REGION_ID and (not CaveInterior.contains_floor(point) or CaveInterior.secret_position(point)): continue
		# The horse's bounds deliberately exclude caves. Query the player's
		# real feet against the active terrain/monster collision layers.
		var circle:=CircleShape2D.new()
		circle.radius=7.0
		var query:=PhysicsShapeQueryParameters2D.new()
		query.shape=circle
		query.transform=Transform2D(0.0,point)
		query.collision_mask=player.collision_mask
		query.exclude=[player.get_rid()]
		if not player.get_world_2d().direct_space_state.intersect_shape(query,1).is_empty(): continue
		if not enemy.is_empty() and combat._blocked(point,destination): continue
		var occupied:=false
		for threat in combat.all_threats():
			if threat.hp>0 and is_instance_valid(threat.actor) and threat.actor.position.distance_to(point)<20.0:
				occupied=true
				break
		if not occupied:
			landing=point
			break
	if not landing.is_finite():
		stream.ensure_region(old_region)
		developer_busy=false
		developer_panel.refresh(developer_options,"لا يوجد موضع آمن للتنقل. بقي موقعك كما هو.")
		return
	if mount.state.owner==&"player" and mount.state.mode==&"follow": mount.set_following(false)
	combat.guard.reset()
	player.show_sword_guard(false,Vector2.ZERO)
	dodge.cancel()
	player.show_dodge(false)
	combat.clear_boundary_attacks()
	_close_pad_quick()
	_pad.suspend()
	_aim.clear()
	_attack_pending=false
	_attack_direction=Vector2.ZERO
	_interact_pending=false
	_special_pending=false
	_guard_pending=false
	_dodge_pending=false
	player.position=landing
	player.velocity=Vector2.ZERO
	player.moving=false
	player.running=false
	player.reset_physics_interpolation()
	if not enemy.is_empty(): player.facing=(destination-landing).normalized()
	stream.update_position(landing)
	mount.sync()
	_sync_caravan_views(0.0)
	guild_views.sync(0.0)
	_update_context()
	_update_environment()
	_activate_player_camera()
	_update_inventory()
	developer_busy=false
	developer_panel.refresh(developer_options,"تم التنقل. اضغط F8 لمتابعة الاختبار." if not cave_playtest else "تم التنقل · جلسة دون حفظ.")

func _toggle_atlas() -> void:
	mount_panel.close()
	progression_panel.close()
	guild_panel.close()
	news_panel.close()
	livelihood.close()
	equipment.close()
	hud.close_market()
	atlas.update_player(player.position, discovered)
	atlas.set_journal(_journal_rows() if hero_kit.enabled else [])
	atlas.toggle()

func _toggle_equipment() -> void:
	mount_panel.close()
	progression_panel.close()
	guild_panel.close()
	news_panel.close()
	livelihood.close()
	hud.close_market()
	atlas.close()
	equipment.toggle()

func _equip(id: StringName) -> void:
	if dodge.active(): return
	if combat.equip(id):
		_update_inventory()
	else:
		hud.notify(Feedback.message(combat.last_error))

func _bind_input() -> void:
	_add_action(&"move_left", [KEY_A, KEY_LEFT])
	_add_action(&"move_right", [KEY_D, KEY_RIGHT])
	_add_action(&"move_up", [KEY_W, KEY_UP])
	_add_action(&"move_down", [KEY_S, KEY_DOWN])
	_add_action(&"run", [KEY_SHIFT])
	_add_action(&"interact", [KEY_E])
	_add_action(&"talk", [KEY_T])
	_add_action(&"attack", [KEY_SPACE])
	_add_action(&"dodge", [KEY_V])
	_add_action(&"guard", [KEY_F])
	_add_action(&"special", [KEY_Q])
	var right := InputEventMouseButton.new()
	right.button_index = MOUSE_BUTTON_RIGHT
	if not InputMap.action_has_event(&"dodge",right): InputMap.action_add_event(&"dodge",right)
	_add_action(&"atlas", [KEY_M, KEY_TAB])
	_add_action(&"diagnostics", [KEY_F3])
	_add_action(&"developer_tools", [KEY_F8])
	_add_action(&"toggle_fullscreen", [KEY_F11])
	_add_action(&"dismiss", [KEY_ESCAPE])
	_add_action(&"equipment", [KEY_I])
	_add_action(&"news", [KEY_N])
	_add_action(&"save_game", [KEY_F5])
	_add_action(&"guild", [KEY_G])
	_add_action(&"progression", [KEY_C])
	_add_action(&"mount", [KEY_H])
	_add_action(&"equip_sword", [KEY_1])
	_add_action(&"equip_axe", [KEY_2])
	_add_action(&"equip_bow", [KEY_3])
	_add_action(&"equip_spear", [KEY_4])
	_add_action(&"equip_dagger", [KEY_5])
	_add_action(&"spell_spark", [KEY_Z])
	_add_action(&"spell_mend", [KEY_X])

func _add_action(action: StringName, keys: Array) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	for key in keys:
		var binding := InputEventKey.new()
		binding.physical_keycode = key
		if not InputMap.action_has_event(action, binding):
			InputMap.action_add_event(action, binding)

func _region_activated(id: StringName) -> void:
	var terrain: Node2D = stream.loaded[id]
	if id==CaveInterior.REGION_ID: terrain.set_cave_quality(_slice_quality)
	var definition: Resource = world_definition.region(id) if world_definition != null else stream.region_at(terrain.position)
	var authored_bounds := Rect2()
	if definition.id == id and definition.authored_scene != null:
		var projection := _terrain_for_region(definition) if world_definition != null else null
		if world_definition != null and projection == null:
			push_error("Invalid projected region: " + str(id))
			return
		var patch := definition.authored_scene.instantiate() as AuthoredPatch
		if projection != null:
			patch.configure_projection(projection, world_definition.asset_catalog, definition)
			if terrain.has_method("configure_profiles"):
				terrain.configure_profiles(definition.ground_textures)
		if patch.is_valid():
			authored_bounds = patch.authoring_area()
			patch.position = _actors.to_local(terrain.global_position)
			if projection != null and id == world_definition.entry_region:
				_art_ground = terrain
				_art_profile = -1
			_actors.add_child(patch)
			patch.set_quality(_slice_quality)
			_authored_patches[id] = patch
			if projection != null and definition.show_projected_rest_fires:
				var fires := Node2D.new()
				fires.y_sort_enabled = patch.y_sort_enabled
				for point in rest_points().values():
					if point.region != id: continue
					var fire := RestCampfire.new()
					if patch.y_sort_enabled:
						var foot := Node2D.new()
						foot.position = point.position
						fire.position = projection.project(point.position) - point.position
						foot.add_child(fire)
						fires.add_child(foot)
					else:
						fire.position = projection.project(point.position)
						fires.add_child(fire)
				_actors.add_child(fires)
				_rest_fires[id] = fires
			if id == &"central_west":
				_west_life = WestLife.new()
				terrain.add_child(_west_life)
				_west_life.configure(patch, _actors)
				_west_life.set_quality(_slice_quality)
		else:
			patch.free()
			push_error("Invalid authored patch: " + str(id))
	if world_definition == null and hero_kit.enabled and P8SliceLandmark.BY_REGION.has(id) and not _slice_props.has(id):
		var prop := P8SliceLandmark.new()
		prop.position = P8SliceLandmark.BY_REGION[id].position
		prop.is_shore = id == &"hollow"
		_actors.add_child(prop)
		_slice_props[id] = prop
	if id==&"forest":
		_p8_bridge_art = P8BridgeArt.new()
		_p8_bridge_art.configure(terrain,_actors,true,authored_bounds)
		_set_slice_quality(_slice_quality)
	if NatureArt.GROUND.has(id):
		var plants := NatureArt.new()
		plants.configure(id, terrain, _actors, authored_bounds)
		plants.set_quality(_slice_quality)
		_nature_art[id] = plants
	if id == &"hollow":
		_hollow_water = WaterArt.new()
		stream.loaded[id].add_child(_hollow_water)
		_hollow_water.configure(&"hollow")
		_hollow_water.set_quality(_slice_quality)
	if world_definition == null and hero_kit.enabled and Journey.POINTS.has(id) and not _rest_fires.has(id):
		var fire := RestCampfire.new()
		fire.position = Journey.POINTS[id].position
		_actors.add_child(fire)
		_rest_fires[id] = fire
	if id==&"wind": _sync_wind_cache()
	for resident in residents.values():
		if resident.definition.region == id:
			resident.bind(_actors)
	combat.set_region_active(id, true)

func _set_slice_quality(value: int) -> void:
	_slice_quality=SliceQuality.normalize(value)
	CaveEnvironment.set_veil_quality(_cave_veil,_slice_quality)
	var cave: Node2D=stream.loaded.get(CaveInterior.REGION_ID)
	if is_instance_valid(cave): cave.set_cave_quality(_slice_quality)
	for patch in _authored_patches.values():
		patch.set_quality(_slice_quality)
	if is_instance_valid(_west_life):
		_west_life.set_quality(_slice_quality)
	for plants in _nature_art.values():
		plants.set_quality(_slice_quality)
	if is_instance_valid(_p8_bridge_art):
		_p8_bridge_art.set_decorative_profile(_slice_quality)
	if is_instance_valid(_hollow_water):
		_hollow_water.set_quality(_slice_quality)
	if _slice_ambiance.is_inside_tree(): _slice_ambiance.set_profile(_slice_quality)

func _update_p8_review_presentation(delta: float) -> void:
	var canopy := 0.0
	var observer: Vector2 = player.global_position
	_breeze_time += clampf(delta, 0.0, 0.1)
	RenderingServer.global_shader_parameter_set(&"art02_breeze",
		Vector4(_breeze_time, _slice_quality, observer.x, observer.y))
	var subjects := P8BridgeArt.sample_subjects(_actors, player)
	if is_instance_valid(_p8_bridge_art):
		_p8_bridge_art.update_art(player,clock.daylight(),delta,subjects)
		canopy = _p8_bridge_art.player_cover(player)
	for plants in _nature_art.values():
		canopy = maxf(canopy, plants.update_cover(player, subjects, delta))
	for patch in _authored_patches.values():
		canopy = maxf(canopy, patch.update_cover(player, subjects, delta))
	if is_instance_valid(_hollow_water):
		_hollow_water.advance(player.global_position,clock.daylight(),delta)
	if is_instance_valid(_west_life):
		_west_life.present(observer, clock.daylight(), delta)
	var night := clampf((1.0-_light.color.r)/0.51,0.0,1.0)
	player.use_p8b3_visibility(night,SliceAmbiance.readable_canopy(canopy,night))
	for subject in subjects:
		if subject.has("wolf"):
			subject.wolf.set_wolf_night(night)
	_slice_ambiance.update_frame(current_region,player.position,clock.daylight(),Exploration.weather(clock.hours)==&"mist",delta)

func _region_deactivated(id: StringName) -> void:
	if world_definition != null and id != world_definition.entry_region:
		_region_terrains.erase(id)
	if id == &"central_west" and is_instance_valid(_west_life):
		_west_life.release()
		_west_life = null
	var patch: Node2D = _authored_patches.get(id)
	if patch != null:
		_actors.remove_child(patch)
		patch.queue_free()
		_authored_patches.erase(id)
	if _nature_art.has(id):
		var plants: Node2D = _nature_art[id]
		_actors.remove_child(plants)
		plants.queue_free()
		_nature_art.erase(id)
	if _slice_props.has(id):
		var prop: Node2D = _slice_props[id]
		_actors.remove_child(prop)
		prop.queue_free()
		_slice_props.erase(id)
	if id==&"forest" and is_instance_valid(_p8_bridge_art):
		_p8_bridge_art.clear_art()
		_p8_bridge_art = null
	if id == &"hollow":
		_hollow_water = null
	if _rest_fires.has(id):
		var fire: Node2D = _rest_fires[id]
		_actors.remove_child(fire)
		fire.queue_free()
		_rest_fires.erase(id)
	for resident in residents.values():
		if resident.definition.region == id:
			resident.unbind()
	combat.set_region_active(id, false)

func _near(spot: Vector2) -> bool:
	return player.position.distance_squared_to(spot) <= REACH * REACH

# Residents speak only when actually nearby, loaded and unobstructed.
func _near_cave_contact() -> StringName:
	if not session_started or player.hp <= 0 or mount.state.mounted or CaveInterior.contains(player.position):
		return &""
	var region: Resource = stream.region_at(player.position)
	var nearest: StringName = &""
	var best := REACH * REACH
	for id in CAVE_RUMORS:
		var resident: Node = residents[id]
		if resident.definition.region != region.id or not is_instance_valid(resident.actor): continue
		var distance: float = player.position.distance_squared_to(resident.actor.position)
		if distance > best or (nearest != &"" and distance >= best): continue
		if combat._blocked(player.position,resident.actor.position): continue
		nearest = id
		best = distance
	return nearest

func _talk_cave_contact() -> bool:
	if _modal_open() or dodge.active() or combat.guard.active() or combat.special.active() or combat.sword_focus_active(): return false
	var id := _near_cave_contact()
	if id == &"": return false
	hud.notify("%s: %s" % [residents[id].definition.title,CAVE_RUMORS[id]])
	return true

func _can_read_cave_inscription() -> bool:
	return player.hp > 0 and CaveInterior.contains(player.position) and _near(CaveInterior.INSCRIPTION_POINT) \
		and not combat._blocked(player.position,CaveInterior.INSCRIPTION_POINT)

func _begin_soul_life(id: StringName, generation: int) -> void:
	if progression.uses_souls(): journey.begin_life(id, generation)

func _record_soul_damage(threat: Dictionary, generation: int, damage: int, from_player: bool, point: Vector2) -> void:
	if not progression.uses_souls(): return
	var defeated: bool = threat.hp == 0
	var amount := journey.record_damage(threat.id, threat.kind, generation, Combat.SPECIES[threat.kind].hp,
		damage, from_player, defeated)
	if defeated: _save_milestone()
	if amount > 0:
		_update_inventory()
		hud.show_soul_gain(amount)
		_show_soul_trail(point)

var _soul_trails: Array[Node2D] = []

func _show_soul_trail(point: Vector2) -> void:
	if DisplayServer.get_name() == "headless" or not Combat.same_space(point, player.global_position):
		return
	if point.distance_squared_to(player.global_position) > 280.0 * 280.0: return
	for index in range(_soul_trails.size() - 1, -1, -1):
		if not is_instance_valid(_soul_trails[index]): _soul_trails.remove_at(index)
	if _soul_trails.size() >= 3: return
	var trail := SoulTrail.new()
	_soul_trails.append(trail)
	add_child(trail)
	trail.launch(point, player)

func _adventure_drop(id: StringName, kind: StringName, region: StringName, generation: int) -> StringName:
	return adventure_bag.corpse_find(id, kind, region, generation) if _uses_profiles() else &""

func _record_adventure_loot(id: StringName, kind: StringName, region: StringName, generation: int) -> void:
	if not _uses_profiles(): return
	if id == CaveInterior.GUARDIAN_ID and hero_kit.claim(&"guardian"):
		if journey.claim_legacy(&"guardian", generation): _update_inventory()
	var found := adventure_bag.record_corpse(id, kind, region, generation)
	if found == &"spring_pearl" and hero_kit.enabled and journey.claim_legacy(&"spring_pearl", generation):
		_update_inventory()
	_save_milestone()

func _read_cave_inscription() -> bool:
	if not session_started or not _can_read_cave_inscription(): return false
	# A legacy explorer can return to the original source once, not get
	# automatically awarded an item solely by importing old bytes.
	if _uses_profiles() and adventure_bag.record_inscription(): _save_milestone()
	if hero_kit.claim(&"inscription"):
		_learn_arcana(&"ember")
		_progression_changed()
	if CaveInterior.INSCRIPTION_ID not in discovered:
		discovered.append(CaveInterior.INSCRIPTION_ID)
		hud.notify_discovery("اكتشاف · نقش الرحّال")
	else:
		hud.notify(CaveInterior.INSCRIPTION_TEXT)
	atlas.update_player(player.position, discovered)
	return true

func _near_cave_chest() -> bool:
	var point := CaveInterior.BLADE_POINT if _cave_blade_available() else CaveInterior.CHEST_POINT
	return player.hp > 0 and CaveInterior.contains(player.position) and _near(point) and not combat._blocked(player.position, point)

func _cave_blade_available() -> bool:
	return not armory.cave_chest_opened() and _cave_chest_guard_defeated()

func _cave_chest_guard_defeated() -> bool:
	for threat in combat.extra_threats:
		if threat.id == CaveInterior.ARCHER_ID:
			return threat.hp == 0 and lifecycle.spawned(threat.id)
	return false

func _sync_cave_chest() -> void:
	var cave: Variant = stream.loaded.get(CaveInterior.REGION_ID)
	if is_instance_valid(cave):
		cave.set_chest_opened(armory.cave_chest_opened())
		cave.set_blade_on_ground(_cave_blade_available())
		cave.set_mine_cache_opened(armory.mine_cache_opened())
		cave.set_secret_state(CaveInterior.SECRET_ID in discovered,armory.secret_chest_opened())

func _open_cave_chest() -> bool:
	if not session_started or not _near_cave_chest(): return false
	if armory.cave_chest_opened():
		hud.notify("الصندوق فارغ؛ أخذت كنزه سابقًا.")
		return false
	if not _cave_chest_guard_defeated():
		hud.notify("اهزم رامِي الكهف أولًا لفتح الصندوق.")
		return false
	if not armory.claim_cave_blade(): return false
	_save_milestone()
	_sync_cave_chest()
	hud.notify_pickup("التقطت نصل الرحّال ×1")
	return true

func _near_mine_cache() -> bool:
	return player.hp > 0 and CaveInterior.contains(player.position) and _near(CaveInterior.MINE_CACHE_POINT) \
		and not combat._blocked(player.position,CaveInterior.MINE_CACHE_POINT)

func _open_mine_cache() -> bool:
	if not session_started or not _near_mine_cache(): return false
	if armory.mine_cache_opened():
		hud.notify("صندوق المنجم فارغ.")
		return false
	for threat in combat.extra_threats:
		if threat.id != CaveInterior.MINE_GOBLIN_ID: continue
		if threat.hp != 0 or not lifecycle.spawned(threat.id):
			hud.notify("تخلص من حارس المنجم أولًا.")
			return false
		if not armory.claim_mine_axe(): return false
		_sync_cave_chest()
		hud.notify("وجدت مطرقة المنجمي! يمكنك تجهيزها من حقيبتك.")
		_save_milestone()
		return true
	return false

func _near_secret_switch() -> bool:
	return player.hp > 0 and CaveInterior.contains(player.position) and CaveInterior.SECRET_ID not in discovered \
		and _near(CaveInterior.SECRET_SWITCH) and not combat._blocked(player.position,CaveInterior.SECRET_SWITCH)

func _reveal_secret() -> bool:
	if not session_started or not _near_secret_switch(): return false
	discovered.append(CaveInterior.SECRET_ID)
	_sync_cave_chest()
	atlas.update_player(player.position,discovered)
	hud.notify_discovery("اكتشاف · مخبأ الصخر")
	_save_milestone()
	return true

func _near_secret_chest() -> bool:
	return player.hp > 0 and CaveInterior.SECRET_ID in discovered and CaveInterior.secret_position(player.position) \
		and _near(CaveInterior.SECRET_CHEST) and not combat._blocked(player.position,CaveInterior.SECRET_CHEST)

func _open_secret_chest() -> bool:
	if not session_started or not _near_secret_chest(): return false
	if not armory.claim_secret_dagger():
		hud.notify("صندوق المخبأ فارغ.")
		return false
	_save_milestone()
	_sync_cave_chest()
	hud.notify("وجدت ناب الظل، خنجرًا نادرًا!")
	return true

# Only the small physical clue is visible initially. Atlas discovery
# and finite custody are authoritative; this view never holds save state.
func _sync_wind_cache() -> void:
	var terrain: Node2D=stream.loaded.get(&"wind")
	if not is_instance_valid(terrain): return
	var cache: Node2D=terrain.get_node_or_null("WindCache")
	if cache==null:
		cache=WindCache.new()
		cache.name="WindCache"
		cache.position=WindCache.POINT-terrain.position
		cache.z_index=1
		terrain.add_child(cache)
	cache.set_cache_state(WindCache.ID in discovered,armory.wind_cache_opened())

func _near_wind_cache() -> bool:
	return player.hp>0 and not player.mounted and stream.loaded.has(&"wind") \
		and stream.region_at(player.position).id==&"wind" and _near(WindCache.POINT) \
		and not combat._blocked(player.position,WindCache.POINT)

func _inspect_wind_cache() -> bool:
	if not session_started or not _near_wind_cache(): return false
	if WindCache.ID not in discovered:
		if &"wind" not in discovered: discovered.append(&"wind")
		discovered.append(WindCache.ID)
		if hero_kit.claim(&"wind_cache"): _progression_changed()
		_sync_wind_cache()
		atlas.update_player(player.position,discovered)
		hud.notify_discovery("اكتشاف · مخبأ المراقب")
		return true
	if not armory.claim_wind_spear():
		hud.notify("مخبأ المراقب فارغ؛ أخذت ما بداخله سابقًا.")
		return false
	_sync_wind_cache()
	hud.notify("وجدت رمح المراقب! مداه أطول قليلًا، ويمكنك تجهيزه من الحقيبة.")
	_save_milestone()
	return true

func _interact(animated_crossing:=false) -> void:
	if _cave_loading_phase!=0: return
	if _tower != null and (_in_tower() or _tower.near_gate()):
		_tower.interact()
		return
	if hero_kit.enabled and _recover_essence(): return
	if not _modal_open() and combat.collect_loot(): return
	if world_definition != null and _inspect_world_place(): return
	if hero_kit.enabled:
		if _discover_quiet_place(): return
		if _discover_west_tally(): return
		if _inspect_slice_landmark(): return
		if _near_rest() != &"" and _safe_to_gear() and economy.player_job.is_empty():
			_close_pad_quick()
			_discard_pad_intent()
			rest_panel.open()
			return
	if world_definition != null: return
	if CaveInterior.contains(player.position):
		if _near(CaveInterior.EXIT_POINT):
			if animated_crossing: _begin_cave_loading(false)
			else: _cross_cave(false)
		else:
			if _near_cave_chest(): _open_cave_chest()
			elif _near_mine_cache(): _open_mine_cache()
			elif _near_secret_switch(): _reveal_secret()
			elif _near_secret_chest(): _open_secret_chest()
			else: _read_cave_inscription()
		return
	if _near(CaveInterior.OUTSIDE_PORTAL):
		if animated_crossing: _begin_cave_loading(true)
		else: _cross_cave(true)
		return
	if mount.state.mounted or (mount.state.owner == &"player" and player.position.distance_to(mount.state.position) <= Mount.REACH):
		mount.toggle()
		return
	if player.position.distance_to(Mount.HOME) <= 30.0 and mount.state.owner == &"oak":
		_toggle_mount_panel()
		return
	if _near_wind_cache():
		_inspect_wind_cache()
		return
	if hud.is_market_open():
		hud.close_market()
		return
	if player.position.distance_to(Guild.HALL) <= Guild.JOIN_REACH:
		_toggle_guild()
		return
	# The baker works beside the stall. At his bench, E must reach the job
	# rather than always selecting the overlapping market interaction radius.
	for profession in WORKERS:
		if player.position.distance_to(residents[WORKERS[profession]].definition.route[-1]) <= 18.0:
			_open_work(profession, true)
			return
	if _smith_ready():
		_open_work(&"smith", true)
		return
	for village in MARKET_SPOTS:
		if _near(MARKET_SPOTS[village]):
			market_village = village
			_update_inventory()
			hud.open_market()
			return
	for profession in WORKERS:
		if _near(residents[WORKERS[profession]].definition.route[-1]):
			_open_work(profession, true)
			return
	for site in GATHER_SPOTS:
		if _near(site.position):
			_open_work({&"iron_ore": &"mine", &"wood": &"chop", &"grain": &"farm"}[site.resource])
			return

func _select_resource(resource: StringName) -> void:
	if resource in Trade.RESOURCES:
		selected_resource = resource
		_update_inventory()

func _market_action(action: StringName) -> void:
	if action == &"close":
		hud.close_market()
		return
	if not hud.is_market_open() or not _near(MARKET_SPOTS[market_village]):
		return
	match action:
		&"buy":
			if trade.buy(market_village, selected_resource):
				hud.notify("اشتريت قطعة من %s." % RESOURCE_NAMES[selected_resource])
		&"list":
			if trade.list_offer(market_village, selected_resource, clock.hours):
				hud.notify("حُجزت قطعة للعرض. يفحصها المشتري عند حضوره.")
		&"cancel":
			if trade.cancel(market_village, selected_resource):
				hud.notify("أُلغي العرض وعادت المادة إلى حقيبتك.")

func _update_inventory() -> void:
	hud.show_progression(progression.state.name, progression.character_track(), journey.state.essence if progression.uses_souls() else -1)
	if rest_panel.is_open(): rest_panel.refresh()
	if is_instance_valid(equipment):
		equipment.refresh()
	hud.show_weapon(Weapons.DATA[combat.weapon_id].title if combat.weapon_id != &"" else "بلا سلاح")
	hud.show_status(player.hp, player.max_hp, trade.player[&"copper"], trade.player[&"iron_ore"])
	hud.show_goods("خام %d   ·   قمح %d   ·   خشب %d" % [
		trade.player[&"iron_ore"], trade.player[&"grain"], trade.player[&"wood"]])
	if world_definition != null: return
	var local: Dictionary = trade.villages[market_village]
	var merchant: String = residents[MERCHANTS[market_village]].definition.title
	var buyer: String = residents[BUYERS[market_village]].definition.title
	hud.configure_market("سوق السنديان" if market_village == &"oak" else "سوق السنابل",
		RESOURCE_NAMES[selected_resource], merchant, buyer, null, selected_resource)
	hud.show_market(local.stock[selected_resource], trade.player[&"copper"],
		trade.player[selected_resource], local.offers.has(selected_resource),
		local.buyer_copper, local.buy[selected_resource], local.sell[selected_resource])
	Feedback.button(hud._buy_button, trade.buy_reason(market_village, selected_resource))
	Feedback.button(hud._list_button, trade.offer_reason(market_village, selected_resource))
	Feedback.button(hud._cancel_button, &"" if local.offers.has(selected_resource) else &"no_offer")
	_refresh_livelihood()

func _update_context(discover := true) -> void:
	if _in_tower():
		_tower.refresh()
		return
	if hero_kit.enabled and discover and stream.contains_loaded_point(player.position) and exploration.observe(player.position):
		atlas._map.show_cells(exploration.cells)
	var region: Resource = stream.region_at(player.position)
	if region == null: return
	var minute := clock.display_time()
	if region.id != current_region:
		current_region = region.id
		if MARKET_SPOTS.has(region.id):
			market_village = region.id
			selected_resource = &"grain" if region.id == &"willow" else &"iron_ore"
			_update_inventory()
		_minute = ""
	if minute != _minute:
		_minute = minute
		hud.show_place(region.title, clock.day, minute)
	if discover and region.id not in discovered:
		discovered.append(region.id)
	for place in region.places:
		# The cache is revealed by examining the actual weathered stones,
		# not by the normal landmark proximity radius.
		if place.id==WindCache.ID: continue
		if discover and not place.get("inspect", false) and place.id not in discovered and player.position.distance_squared_to(place.position) < 92.0 * 92.0:
			discovered.append(place.id)
			hud.notify_discovery("اكتشاف · " + place.name)
	var hint := ""
	if world_definition == null:
		hint = _legacy_interaction_hint(region)
	else:
		var place := _reachable_world_place(region)
		if not place.is_empty(): hint = "E · " + place.name
	_update_action_hints(hint)

func _legacy_interaction_hint(region: Resource) -> String:
	var hint := ""
	for village in MARKET_SPOTS:
		if _near(MARKET_SPOTS[village]):
			hint = "E  ·  السوق   ·   N  أخبار" if residents[MERCHANTS[village]].at_work else "E  ·  السوق، التاجر في الطريق"
	for profession in WORKERS:
		if _near(residents[WORKERS[profession]].definition.route[-1]):
			var near_bench: bool = player.position.distance_to(residents[WORKERS[profession]].definition.route[-1]) <= 18.0
			if hint.is_empty() or near_bench:
				hint = "E  ·  %s — عمل أو إنتاج" % Livelihood.TITLES[profession]
	if _smith_ready(): hint = "E  ·  راشد الحداد — شراء وترقية أو عمل"
	if player.position.distance_to(Guild.HALL) <= Guild.JOIN_REACH:
		hint = "G أو E  ·  نقابة درب القريتين"
	if mount.state.mounted:
		hint = "E · نزول    H · الحصان    انزل قبل القتال"
	elif player.position.distance_to(mount.state.position) <= Mount.REACH:
		hint = "E أو H · حصانك" if mount.state.owner == &"player" else "H · حصان سلمى للبيع قرب السوق"
	if _west_tally_reachable(): hint = "E · تفحص الجرار عند النبع"
	if CaveInterior.contains(player.position):
		_sync_cave_chest()
		if _near(CaveInterior.EXIT_POINT): hint = "E · الخروج من كهف الصخر"
		elif _near_cave_chest():
			if _cave_blade_available(): hint = "E · جمع نصل الرحّال ×1"
			else: hint = "E · تفقد صندوق الرحّال"
		elif _near_mine_cache(): hint = "E · تفقد صندوق المنجم" if armory.mine_cache_opened() else "E · فتح صندوق المنجم"
		elif _near_secret_switch(): hint = "E · تفحص الشق في الصخر"
		elif _near_secret_chest(): hint = "E · تفقد الصندوق" if armory.secret_chest_opened() else "E · فتح صندوق المخبأ"
		elif _can_read_cave_inscription(): hint = "E · قراءة نقش الرحّال"
	elif region.id==&"wind":
		_sync_wind_cache()
		if hint.is_empty() and _near_wind_cache():
			if WindCache.ID not in discovered: hint="E · تفحص الحجارة المتآكلة"
			else: hint="E · تفقد المخبأ" if armory.wind_cache_opened() else "E · فتح مخبأ المراقب"
	elif _near(CaveInterior.OUTSIDE_PORTAL):
		hint = "E · دخول كهف الصخر"
	elif not _modal_open() and hint.is_empty():
		var contact := _near_cave_contact()
		if contact != &"": hint = "T · الحديث مع %s" % residents[contact].definition.title
	return hint

func _update_action_hints(hint: String) -> void:
	hud.set_slice_combat_focus(_player_in_combat())
	hud.show_resources(combat.resources.state.stamina,combat.resources.state.mana,combat.resources.capacity)
	hud.show_dodge(dodge.active() and not dodge.sidestepping(),combat.resources.can_spend_stamina(Weapons.action_cost(Resources.DODGE_COST,armory.equipped_load())))
	if combat.weapon_id==&"axe":
		hud.show_hammer_brace(combat.guard.bracing(),combat.can_switch_weapon() and combat._attack_cooldown<=0.0 and not dodge.active(),combat.resources.can_spend_stamina(combat.guard_start_cost()))
	elif combat.weapon_id==&"spear":
		hud.show_spear_intercept(combat.guard.intercepting(),combat.can_switch_weapon() and combat._attack_cooldown<=0.0 and not dodge.active(),combat.resources.can_spend_stamina(Guard.INTERCEPT_COST))
	elif combat.weapon_id==&"dagger":
		hud.show_dagger_step(dodge.sidestepping(),dodge.state.cooldown<=0.0 and combat.can_roll_during_attack(),combat.resources.can_spend_stamina(Dodge.STEP_COST))
	else:
		hud.show_sword_guard(combat.weapon_id==&"sword",combat.guard.active(),combat.guard.broken,combat.resources.can_spend_stamina(Resources.GUARD_COST))
	hud.show_special(combat.special_title(),combat.special.active() or combat.focus_preparing(),combat.special.state.cooldown,Special.COOLDOWN,combat.resources.can_spend_stamina(Resources.focused_attack_cost(combat.weapon_id,armory.equipped_load())),combat.momentum.points if combat.momentum.enabled else -1)
	_sync_momentum_meter()
	hud.show_arcana_discovery(hero_kit.enabled and combat.arcana_enabled and not _modal_open() and not mount.state.mounted,combat.enhancements.equipped.size())
	if hero_kit.enabled and not _in_tower():
		_sync_essence_marker()
		if _near_rest()!=&"" and not mount.state.mounted: hint="E · موقد الراحة والسفر"
		if _essence_in_reach(): hint="E · استعد جوهر الأرواح"
		elif world_definition == null and _quiet_reachable(): hint="E · تفحّص فسحة الضباب"
		elif hint.is_empty():
			var landmark := _reachable_slice_landmark()
			if not landmark.is_empty(): hint = "E · تفحّص " + landmark.name
	if not _in_tower():
		var ground_hint := combat.ground_loot_hint(not _modal_open() and not _essence_in_reach())
		if not ground_hint.is_empty(): hint = ground_hint
	if _pad.using_pad:
		var interact:=PadBindings.label_for(_pad.bindings,&"interact")
		var horse:=PadBindings.label_for(_pad.bindings,&"mount")
		var talk:=PadBindings.label_for(_pad.bindings,&"talk")
		var quick:=PadBindings.label_for(_pad.bindings,&"quick_menu")
		hint=hint.replace("G أو E","{interact}").replace("E أو H","{interact} أو {horse}").replace("E ","{interact} ").replace("T ","{talk} ").replace("H ","{horse} ").replace("N  أخبار","{quick}  أخبار")
		hint=hint.replace("{interact}",interact).replace("{horse}",horse).replace("{talk}",talk).replace("{quick}",quick)
	if _tower != null and _tower.near_gate():
		var key := PadBindings.label_for(_pad.bindings, &"interact") if _pad.using_pad else "E"
		hint = "%s · بوابة برج اختبار القتال" % key
	if hint != _hint:
		_hint = hint
		hud.set_hint(hint)

func _return_to_village() -> void:
	if player.hp == 0: player.show_defeat_pose()
	var destination := SPAWN
	var region: StringName = &"oak"
	if world_definition != null:
		var rest: Dictionary = rest_points()[journey.state.last]
		region = rest.region
		destination = _world_arrival(region, rest.position)
		if not destination.is_finite():
			region = world_definition.entry_region
			destination = _world_arrival(region, world_definition.entry_position)
		if not destination.is_finite() or not stream.ensure_region(region):
			hud.notify("تعذّر العثور على نقطة عودة آمنة في هذا العالم.")
			return
	elif hero_kit.enabled:
		region = journey.state.last
		destination = Journey.POINTS[region].position
	if hero_kit.enabled:
		journey.drop_at(_death_drop_point(player.position, destination))
		_rest_wait_until=0.0
		rest_panel.close()
	combat.momentum.points=0
	combat.bow_cycle.reset()
	combat.resources.reset()
	_sprint_exhausted=false
	combat.special.reset()
	_special_pending=false
	combat.guard.reset()
	_guard_pending=false
	player.show_sword_guard(false,Vector2.ZERO)
	dodge.reset()
	_dodge_pending=false
	player.show_dodge(false)
	combat.clear_boundary_attacks()
	_close_pad_quick()
	_pad.suspend()
	_aim.clear()
	_attack_pending = false
	_attack_direction = Vector2.ZERO
	mount.on_defeat()
	mount_panel.close()
	progression_panel.close()
	if guild != null:
		guild.abandon(player.position)
	guild_panel.close()
	news_panel.close()
	if not economy.player_job.is_empty(): economy.cancel_player_work()
	livelihood.close()
	equipment.close()
	hud.close_market()
	atlas.close()
	if world_definition == null and not stream.ensure_region(region):
		stream.ensure_region(&"oak")
		destination=SPAWN
	player.position = destination
	player.velocity = Vector2.ZERO
	player.reset_physics_interpolation()
	player.hp = player.max_hp
	_update_environment()
	_activate_player_camera()
	_sync_momentum_meter()
	if world_definition != null:
		hud.notify("عدت إلى نقطة الراحة في هذا العالم.", true)
	else:
		hud.notify("عدت إلى آخر موقد؛ المعدات والعملات المادية والتقدم محفوظة." if hero_kit.enabled else "أعادتك الإصابة إلى عين السنديان.", true)
	_sync_essence_marker()
	if progression.uses_souls(): hud.show_soul_balance(journey.state.essence)
	_save_milestone()

func _open_work(profession: StringName, prefer_smith := false) -> void:
	mount_panel.close()
	if mount.state.mounted:
		_operation_rejected(&"mounted_work")
		return
	hud.close_market()
	var recipe: Dictionary = Economy.RECIPES[profession]
	var inputs: Array[String] = []
	var outputs: Array[String] = []
	for resource in recipe.get("inputs", {}):
		inputs.append("%s ×%d" % [RESOURCE_NAMES.get(resource, str(resource)), recipe.inputs[resource]])
	for resource in recipe.get("outputs", {}):
		outputs.append("%s ×%d" % [RESOURCE_NAMES.get(resource, str(resource)), recipe.outputs[resource]])
	var description := "%s: %s\nالناتج: %s\nالمدة %.0f ثانية · الأجر %d نحاس، أو إنتاج لحسابك." % [
		"المصدر المحدود" if recipe.source else "المواد", "، ".join(inputs), "، ".join(outputs), recipe.duration * WorldClock.SECONDS_PER_HOUR, recipe.wage]
	livelihood.open_site(profession, description, prefer_smith and profession == &"smith" and _smith_ready())
	_refresh_livelihood()

func _begin_work(profession: StringName, own_inputs: bool) -> void:
	if mount.state.mounted:
		_operation_rejected(&"mounted_work")
		return
	if not livelihood.is_open() or not WORKERS.has(profession) or not _near(residents[WORKERS[profession]].definition.route[-1]):
		_operation_rejected(&"too_far")
		return
	economy.set_player_presence(player.position)
	if economy.begin_player_work(profession, clock.hours, own_inputs):
		_player_was_working = true
		_refresh_livelihood("بدأ العمل. الابتعاد عن الموقع يلغي العمل ويعيد الحجز.")
	else:
		_refresh_livelihood(Feedback.message(economy.last_error))

func _cancel_work() -> void:
	if economy.cancel_player_work():
		_player_was_working = false
		_refresh_livelihood("أُلغي العمل وأُعيدت المواد والأموال المحجوزة.")

func _eat_bread() -> void:
	if economy.eat_player_bread():
		_refresh_livelihood("تناولت رغيفًا من حقيبتك.")

func _refresh_livelihood(message := "") -> void:
	if not livelihood.is_node_ready():
		return
	var pending: bool = not economy.player_job.is_empty()
	var status := "لا يوجد عمل جارٍ"
	var activity: StringName = &"idle"
	if pending:
		activity = economy.player_job.profession
		status = "عمل جارٍ: %s — المتبقي %.0f ثانية" % [Livelihood.TITLES.get(activity, "عمل"),
			maxf(0.0, economy.player_job.due - clock.hours) * WorldClock.SECONDS_PER_HOUR]
	_work_view.set_activity(activity)
	livelihood.refresh("نحاس %d · خبز %d · أدوات %d · جوع %.0f/100\n%s" % [trade.player[&"copper"],
		trade.player.get(&"bread", 0), trade.player.get(&"tools", 0), economy.player_hunger, status], pending,
		trade.player.get(&"bread", 0) > 0, message)
	if livelihood.is_open():
		Feedback.button(livelihood._paid, economy.work_reason(livelihood._profession, clock.hours, false))
		Feedback.button(livelihood._own, economy.work_reason(livelihood._profession, clock.hours, true))
		Feedback.button(livelihood._eat, economy.bread_reason())

func _world_explained() -> Dictionary:
	var result: Dictionary = economy.audited_totals()
	var reserve: Dictionary = combat.loot_reserve()
	for resource in reserve:
		result[resource] = result.get(resource, 0) + reserve[resource]
	if guild != null:
		var extra: Dictionary = guild.wallet_escrow_totals()
		for resource in extra:
			result[resource] = result.get(resource, 0) + extra[resource]
	if lifecycle != null:
		for item in MonsterLifecycle.GOODS:
			result[item] += lifecycle.state.discarded[item] - lifecycle.state.created[item]
	if _rest_fees > 0: result[&"copper"] += _rest_fees
	return result

func world_audit() -> Dictionary:
	var current := _world_explained()
	var guild_ok: bool = guild == null or guild.validate_save(guild.capture_save()).get("ok", false)
	var economic_ok: bool = economic_recovery == null or economic_recovery.validate_save(economic_recovery.capture_save()).ok
	var village_ok: bool = village_livelihood == null or village_livelihood.validate_save(village_livelihood.state).ok
	return {"valid": current == _world_genesis and economy._owners_nonnegative() and guild_ok and economic_ok and village_ok and Armory.validate(armory.state) and Mount.validate(mount.state, player.position, player.hp),
		"initial": _world_genesis.duplicate(), "explained": current,
		"renewable_sources": lifecycle.state.created.duplicate() if lifecycle != null else {},
		"expired_loot": lifecycle.state.discarded.duplicate() if lifecycle != null else {},
		"horse": {"source": &"finite_oak_horse", "count": 1, "owner": mount.state.owner}}

func _modal_open() -> bool:
	return rest_panel.is_open() or _pad_quick or controller_settings.is_open() or developer_panel.is_open() or session_menu.is_open() or mount_panel.is_open() or progression_panel.is_open() or guild_panel.is_open() or hud.is_market_open() or atlas.is_open() or equipment.is_open() or livelihood.is_open() or news_panel.is_open()

func _player_in_combat() -> bool:
	if combat.player_threatened(): return true
	if world_definition != null: return false
	for enemy in guild.enemy_ai.values():
		if enemy.target == &"player": return true
	return false

func _toggle_mount_panel() -> void:
	if world_definition != null: return
	if mount_panel.is_open():
		mount_panel.close()
		return
	if not session_started: return
	progression_panel.close()
	guild_panel.close()
	news_panel.close()
	livelihood.close()
	equipment.close()
	hud.close_market()
	atlas.close()
	_attack_pending = false
	_interact_pending = false
	mount_panel.open()

func _sync_caravan_views(_delta: float) -> void:
	if world_definition != null: return
	for id in economy.caravans:
		var model = economy.caravans[id]
		var region: Resource = stream.region_at(model.position)
		if not stream.loaded.has(region.id):
			if _caravan_views.has(id):
				var old: Node = _caravan_views[id]
				_actors.remove_child(old)
				old.queue_free()
				_caravan_views.erase(id)
			continue
		if not _caravan_views.has(id):
			var view: Actor = preload("res://actor.tscn").instantiate()
			view.role = id
			view.tint = Color("#9c6954") if id == economy.caravans.keys()[0] else Color("#5e8091")
			view.light = Color("#dfc68a")
			view.position = model.position
			_actors.add_child(view)
			# Authoritative travel follows tested road geometry. This disposable
			# view must never collide with gates for an unloaded player region.
			view.collision_layer = 0
			view.collision_mask = 0
			var cargo_view := WorkActivity.new()
			view.add_child(cargo_view)
			cargo_view.set_activity(&"trade")
			view.add_nameplate(model.title, hud._font)
			view.reset_physics_interpolation()
			_caravan_views[id] = view
		var actor: Actor = _caravan_views[id]
		if guild != null:
			actor.modulate = Color("#86817d") if guild.caravan_condition[id].hp <= 0 else Color.WHITE
		var movement: Vector2 = model.position - actor.position
		var was_moving := actor.moving
		actor.moving = movement.length_squared() > 0.001
		if actor.moving:
			actor.facing = movement.normalized()
			actor.stride = fposmod(actor.stride + movement.length(), 24.0)
		elif was_moving:
			actor.stride = 0.0
		actor.position = model.position
		if actor.moving or was_moving:
			actor.queue_redraw()

func _toggle_news() -> void:
	if world_definition != null: return
	mount_panel.close()
	progression_panel.close()
	guild_panel.close()
	if news_panel.is_open():
		news_panel.close()
		return
	for village in MARKET_SPOTS:
		if _near(MARKET_SPOTS[village]):
			_news_village = village
			hud.close_market()
			atlas.close()
			equipment.close()
			livelihood.close()
			_refresh_news()
			return
	hud.notify("اقترب من سوق القرية لقراءة لوحتها المحلية.")

func _refresh_news() -> void:
	var prices: Array[String] = []
	var local: Dictionary = trade.villages[_news_village]
	for resource in [&"grain", &"wood", &"iron_ore", &"bread", &"tools"]:
		prices.append("%s %d/%d" % [RESOURCE_NAMES[resource], local.buy[resource], local.sell[resource]])
	news_panel.open_board("السنديان" if _news_village == &"oak" else "السنابل", news.rows(_news_village),
		"شراء / بيع بالنحاس: " + " · ".join(prices))

func _news_changed(village: StringName) -> void:
	if news_panel.is_open() and village == _news_village:
		_refresh_news()

func _trade_fact(village: StringName, kind: StringName, resource: StringName, quantity: int, copper: int) -> void:
	news.accept_fact({"village": village, "kind": kind, "hour": clock.hours,
		"details": {"resource": resource, "quantity": quantity, "copper": copper}})

func _begin_cave_loading(enter: bool) -> bool:
	if world_definition != null: return false
	if _cave_loading_phase!=0 or not session_started or player.hp<=0 or _modal_open(): return false
	var inside:=CaveInterior.contains(player.position)
	if (enter and (inside or not _near(CaveInterior.OUTSIDE_PORTAL))) or (not enter and (not inside or not _near(CaveInterior.EXIT_POINT))): return false
	var destination: StringName=CaveInterior.REGION_ID if enter else &"hollow"
	if not stream.request_crossing(destination):
		hud.notify("تعذّر بدء تحميل الطريق.")
		return false
	_cave_loading_enter=enter
	_cave_loading_phase=1
	_close_pad_quick()
	_pad.suspend()
	_cave_loading_presented=false
	_cave_loading_started_usec=Time.get_ticks_usec()
	_cave_loading_first_frame_usec=0
	player.drive(Vector2.ZERO,0.0,0.0)
	_interact_pending=false
	_attack_pending=false
	_attack_direction=Vector2.ZERO
	_dodge_pending=false
	_guard_pending=false
	_special_pending=false
	if _cave_fade_tween!=null and _cave_fade_tween.is_valid(): _cave_fade_tween.kill()
	_cave_fade.modulate.a=0.0
	_cave_loading.begin(enter)
	# Avoid drawing an expensive covered source scene during the waiting
	# frames. Collision/ownership stay intact; restore visibility at commit.
	_cave_loading_stream_visible=stream.visible
	_cave_loading_actors_visible=_actors.visible
	stream.hide()
	_actors.hide()
	_cave_veil.hide()
	RenderingServer.frame_post_draw.connect(_cave_loading_frame,CONNECT_ONE_SHOT)
	return true

func _cave_loading_frame() -> void:
	if _cave_loading_first_frame_usec==0:
		_cave_loading_first_frame_usec=Time.get_ticks_usec()
	_cave_loading_presented=true

func _end_cave_loading() -> void:
	if RenderingServer.frame_post_draw.is_connected(_cave_loading_frame):
		RenderingServer.frame_post_draw.disconnect(_cave_loading_frame)
	stream.discard_crossing()
	stream.visible=_cave_loading_stream_visible
	_actors.visible=_cave_loading_actors_visible
	_update_environment()
	_cave_loading_phase=0
	_cave_loading_presented=false
	_cave_loading_first_frame_usec=0
	_cave_loading.hide()
	_interact_pending=false
	_attack_pending=false
	_attack_direction=Vector2.ZERO
	_dodge_pending=false
	_guard_pending=false
	_special_pending=false

func _poll_cave_loading() -> void:
	# Owner requested one real second of visible animation, not one
	# additional second after loading. Finish only when both gates pass.
	if not _cave_loading_presented: return
	if _cave_loading_phase==3:
		if Time.get_ticks_usec()-_cave_loading_first_frame_usec<CAVE_LOADING_MIN_USEC:
			# Destination already drew once. Avoid rendering the covered
			# expensive world during the remaining animation-only frames.
			stream.hide()
			_actors.hide()
			_cave_veil.hide()
			return
		_end_cave_loading()
		return
	if _cave_loading_phase==1:
		var destination: StringName=CaveInterior.REGION_ID if _cave_loading_enter else &"hollow"
		var status: int=stream.crossing_status(destination)
		if status==ResourceLoader.THREAD_LOAD_IN_PROGRESS and Time.get_ticks_usec()-_cave_loading_started_usec<30000000: return
		if status!=ResourceLoader.THREAD_LOAD_LOADED or not stream.prepare_crossing(destination):
			_end_cave_loading()
			hud.notify("تعذّر تحميل الطريق. حاول مجددًا.")
			return
		_cave_loading_phase=2
	else:
		if not _cross_cave(_cave_loading_enter,true):
			_end_cave_loading()
			hud.notify("تعذّر تحميل الطريق. حاول مجددًا.")
			return
		stream.visible=_cave_loading_stream_visible
		_actors.visible=_cave_loading_actors_visible
		_cave_loading_phase=3
	_cave_loading.next_stage()
	_cave_loading_presented=false
	RenderingServer.frame_post_draw.connect(_cave_loading_frame,CONNECT_ONE_SHOT)

func _cross_cave(enter: bool, prepared:=false) -> bool:
	if world_definition != null: return false
	if not session_started or player.hp <= 0: return false
	var inside := CaveInterior.contains(player.position)
	if enter:
		if inside or not _near(CaveInterior.OUTSIDE_PORTAL): return false
		# Dismount at the actual surface location, never teleport the horse.
		if mount.state.mounted and not mount.toggle(): return false
		if mount.state.owner == &"player" and mount.state.mode == &"follow":
			mount.set_following(false)
	else:
		if not inside or not _near(CaveInterior.EXIT_POINT): return false
	_special_pending=false
	combat.guard.cancel()
	_guard_pending=false
	player.show_sword_guard(false,Vector2.ZERO)
	dodge.cancel()
	_dodge_pending=false
	player.show_dodge(false)
	combat.clear_boundary_attacks()
	_close_pad_quick()
	_pad.suspend()
	_aim.clear()
	_attack_pending = false
	_attack_direction = Vector2.ZERO
	if not stream.ensure_region(CaveInterior.REGION_ID if enter else &"hollow",prepared): return false
	player.position = CaveInterior.ARRIVAL if enter else CaveInterior.RETURN_POINT
	player.velocity = Vector2.ZERO
	player.reset_physics_interpolation()
	stream.update_position(player.position)
	if enter and cave_playtest and not persistence_enabled:
		var restored: int=lifecycle.respawn_cave_playtest(player.position)
		hud.notify("اختبار الكهف دون حفظ · عاد %d من الوحوش" % restored)
	mount.sync()
	_sync_caravan_views(0.0)
	guild_views.sync(0.0)
	_update_context()
	_update_environment()
	_activate_player_camera()
	if not prepared and DisplayServer.get_name() != "headless":
		if _cave_fade_tween != null and _cave_fade_tween.is_valid(): _cave_fade_tween.kill()
		_cave_fade.modulate.a = 1.0
		_cave_fade_tween = create_tween()
		_cave_fade_tween.tween_property(_cave_fade,"modulate:a",0.0,0.22)
	return true

func _apply_combat_test_settings() -> void:
	combat.resources.stamina_costs_paused = _combat_test_panel.free_stamina
	_update_environment()
	_camera.force_update_scroll()


func _lighting_hours() -> float:
	return clock.hours if _combat_test_panel == null else _combat_test_panel.lighting_hours(clock.hours)


func _update_environment() -> void:
	if _in_tower():
		_light.color = Color("#9eabc7") if _combat_test_panel.light_mode == 2 else Color.WHITE
		_cave_veil.hide()
		_cave_player_light.enabled = false
		_sync_camera_frame()
		return
	var inside := world_definition == null and CaveInterior.contains(player.position)
	_light.color = CaveInterior.AMBIENT if inside else clock.daylight(_lighting_hours())
	if not inside and hero_kit.enabled and Exploration.weather(clock.hours)==&"mist": _light.color=_light.color.lerp(Color("#b8c7c3"),0.15)
	if _on_art_ground():
		_light.color = Color.WHITE
		_update_art_identity_view()
	_cave_veil.visible = inside
	_cave_veil.modulate.a = 0.6 if inside else 0.0
	_cave_player_light.enabled = inside

func _start_session() -> void:
	if world_definition != null and boot_mode == &"fresh" and (not authoring_start.is_finite() or not stream.ensure_region(world_definition.entry_region)):
		load_result = {"ok": false, "error": "WORLD_ENTRY_UNAVAILABLE"}
		_open_session_menu("تعذّر بدء هذا العالم عند نقطة دخول آمنة.")
		return
	if world_definition != null and boot_mode == &"fresh":
		player.position = authoring_start
		player.reset_physics_interpolation()
	session_started = true
	session_menu.close()
	clock.set_process(true)
	if world_definition == null and boot_mode == &"fresh" and authoring_start.is_finite():
		var region: Resource = stream.region_at(authoring_start)
		var open := Mount.HorseRoutes.segment_clear(authoring_start, authoring_start, 7.0)
		if open and stream.ensure_region(region.id):
			player.position = authoring_start
			player.reset_physics_interpolation()
			var message := "اختبار الرقعة · الحفظ معزول"
			if region.authored_scene != null and not _authored_patches.has(region.id):
				message = "الرقعة غير محمّلة · راجع تحذير المشهد في المحرر"
			hud.notify.call_deferred(message)
		else:
			hud.notify.call_deferred("تعذّر بدء الاختبار عند العلامة · تحقق من خلوها من المصادمات")
	_update_environment()
	_activate_player_camera()

# Preserve the authored camera limits everywhere except where they would
# clip the controlled actor. Minimal gradual overscan is presentation only;
# outside-world pixels can be visible at the perimeter, never traversable.
func _sync_camera_frame() -> void:
	if not _camera_bounds.has_area() or not is_instance_valid(player): return
	if _in_tower():
		_camera.offset = Vector2.ZERO
		_camera.zoom = Vector2.ONE * _combat_test_panel.zoom
	if _on_art_ground():
		var region := world_definition.region(art_terrain.region_id)
		var focus := art_terrain.project(player.global_position, ArtTerrain.CAMERA_HEIGHT) \
			if region.follow_projected_player else art_terrain.camera_center()
		_camera.offset = focus - player.global_position
		var view := get_viewport_rect().size
		var fit := maxf(view.x / ArtTerrain.PLATE_SIZE.x, view.y / ArtTerrain.PLATE_SIZE.y)
		var zoom_scale: float = 1.0 if _combat_test_panel == null else _combat_test_panel.zoom
		_camera.zoom = Vector2.ONE * fit * zoom_scale
		_camera.limit_left = -10000000
		_camera.limit_right = 10000000
		_camera.limit_top = -10000000
		_camera.limit_bottom = 10000000
		return
	var foot:=player.global_position
	var left:=floori(minf(_camera_bounds.position.x,foot.x-CAMERA_SIDE_CLEARANCE))
	var top:=floori(minf(_camera_bounds.position.y,foot.y-CAMERA_HEAD_CLEARANCE))
	var right:=ceili(maxf(_camera_bounds.end.x,foot.x+CAMERA_SIDE_CLEARANCE))
	var bottom:=ceili(maxf(_camera_bounds.end.y,foot.y+CAMERA_FOOT_CLEARANCE))
	if _camera.limit_left==left and _camera.limit_top==top and _camera.limit_right==right and _camera.limit_bottom==bottom: return
	_camera.limit_left=left
	_camera.limit_top=top
	_camera.limit_right=right
	_camera.limit_bottom=bottom
	if _camera.is_inside_tree(): _camera.force_update_scroll()

func _activate_player_camera() -> void:
	var bounds: Rect2 = stream.definitions[0].bounds
	for region in stream.definitions: bounds = bounds.merge(region.bounds)
	if world_definition == null and CaveInterior.contains(player.position): bounds = CaveInterior.BOUNDS
	if _in_tower():
		bounds = Rect2(Vector2(16384, 16384), Vector2(568, 420))
	_camera_bounds=bounds
	_sync_camera_frame()
	# A replacement session can enter the tree while the old camera is current.
	_camera.make_current()
	_camera.reset_smoothing()
	_camera.force_update_scroll()

func _open_session_menu(message := "") -> void:
	if _rest_wait_until>0.0: return
	rest_panel.close()
	_close_pad_quick()
	_pad.suspend()
	_aim.clear()
	developer_panel.close()
	if _cave_loading_phase!=0: _end_cave_loading()
	combat.sword_combo.discard_buffer()
	combat.discard_hammer_buffer()
	combat.discard_spear_buffer()
	combat.discard_dagger_buffer()
	mount_panel.close()
	clock.set_process(false)
	_interact_pending = false
	_attack_pending = false
	_dodge_pending = false
	_guard_pending = false
	combat.guard.reset()
	player.show_sword_guard(false,Vector2.ZERO)
	Input.action_release(&"guard")
	_special_pending = false
	var profiles: Array[Dictionary] = []
	if _uses_profiles():
		profiles = CharacterSlots.entries()
		if CharacterSlots.legacy_available() and _legacy_save().has_save():
			profiles.push_front({"id": CharacterSlots.LEGACY, "label": "استيراد الحفظ السابق"})
	session_menu.configure_profiles(_uses_profiles(), profiles, character_id)
	session_menu.open_menu(session_started, not profiles.is_empty() if _uses_profiles() else _save_store.has_save(), message,cave_playtest)

func _uses_profiles() -> bool:
	return persistence_enabled and not cave_playtest and (save_directory == "user://saves" or save_directory.begins_with(CharacterSlots.ROOT + "/"))

func _legacy_save() -> RefCounted:
	return SaveStore.new(_snapshot.validate)

func _prepare_profile_switch() -> bool:
	if not session_started: return true
	var result := save_now()
	if not result.ok: session_menu.feedback(_save_error_text(result.error))
	return result.ok

func _resume_session() -> void:
	if session_started:
		session_menu.close()
		clock.set_process(true)

func _finish_pad_session_action(action: StringName) -> void:
	if not is_inside_tree() or not _pad_session_pending: return
	_pad_session_pending=false
	_session_action(action)

func _open_controller_settings() -> void:
	if not session_menu.is_open() or session_menu._confirm_new: return
	_discard_pad_intent()
	_aim.clear()
	controller_settings.open(_pad.bindings,_pad.movement_facing,_pad.aim_assist)
	_sync_pad_menu()

func _controller_settings_closed() -> void:
	_discard_pad_intent()
	_sync_pad_menu()

func _apply_controller_bindings(data: Dictionary,movement_facing:=false,aim_assist:=false) -> void:
	if not controller_settings.is_open(): return
	var ok:=PadBindings.write(controller_settings_path,data,movement_facing,aim_assist)
	if ok:
		_discard_pad_intent()
		_aim.clear()
		_pad.set_bindings(data)
		_pad.set_aim_options(movement_facing,aim_assist)
		hud.set_controller_bindings(_pad.bindings)
		hud.set_controller_aim_mode(_pad.movement_facing)
		_hint=""
	controller_settings.applied(ok)
	_sync_pad_menu()

func _session_action(action: StringName) -> void:
	if _pad_session_pending: return
	if _pad_confirming and action in [&"new",&"continue"]:
		# Replace the scene only after the input dispatch unwinds. Do
		# not let a repeated A, release or mouse click start it twice.
		_pad_session_pending=true
		call_deferred("_finish_pad_session_action",action)
		return
	if _pad_confirming and action in [&"quit",&"quit_without_save"] and session_menu.arm_pad_exit():
		return
	if action not in [&"quit",&"quit_without_save"]: session_menu.cancel_pad_exit()
	match action:
		&"settings": _open_controller_settings()
		&"tools":
			if session_started:
				_resume_session()
				_open_developer_panel()
		&"resume":
			_resume_session()
		&"save":
			var result := save_now()
			session_menu.feedback("حُفظ العالم." if result.ok else _save_error_text(result.error))
		&"new":
			if not _uses_profiles():
				_replace_session(&"fresh", {}, session_menu.character_name())
				return
			if not _prepare_profile_switch(): return
			var id := CharacterSlots.new_id()
			if id.is_empty():
				session_menu.feedback("تعذّر تخصيص معرّف للشخصية.")
				return
			_replace_session(&"fresh", {}, session_menu.character_name(), id, session_menu.starter(), true)
		&"continue":
			_finish_save()
			var id := session_menu.selected_profile() if _uses_profiles() else ""
			if _uses_profiles() and (not CharacterSlots.valid_id(id) or not _prepare_profile_switch()): return
			var import_legacy := id == CharacterSlots.LEGACY and CharacterSlots.legacy_available()
			var store: RefCounted = _legacy_save() if import_legacy else (_save_store if id.is_empty() else SaveStore.new(_snapshot.validate, CharacterSlots.path_for(id)))
			var saved: Dictionary = store.read()
			if not saved.ok:
				session_menu.feedback(_save_error_text(saved.error))
				return
			var migration: bool = _uses_profiles() and saved.state.rules == SaveStore.Codec.LEGACY_RULES
			if migration and saved.get("recovered", false):
				var approval := id + ":" + SaveStore.Codec._digest(saved.bytes).hex_encode()
				if approval != _legacy_backup_prompt:
					_legacy_backup_prompt = approval
					session_menu.feedback("تعذر فتح الحفظ الأساسي. أعد اختيار المتابعة لترحيل الاحتياطي من ساعة العالم %.2f." % saved.state.clock.hours)
					return
			_legacy_backup_prompt = ""
			var replacement := _replace_session(&"resume", saved.state, "كارلوس", id, 0, import_legacy or migration)
			if replacement != null and saved.get("recovered", false):
				replacement.hud.notify("استُعيدت النسخة الاحتياطية للحفظ.")
		&"quit":
			_request_quit()
		&"quit_without_save":
			_finish_save()
			_quitting = true
			get_tree().quit()

func _replace_session(mode: StringName, state: Dictionary = {}, character_name := "كارلوس", target_id := "", kit := 0, publish_initial := false) -> Node:
	_finish_save()
	if mode == &"resume":
		var checked: Dictionary = _snapshot.validate(state)
		if not checked.ok:
			session_menu.feedback(_save_error_text(checked.error))
			return null
	var replacement: Node = load("res://game.tscn").instantiate()
	replacement.boot_mode = mode
	replacement.world_definition = world_definition
	replacement.initial_character_name = character_name
	replacement.incoming_snapshot = state.duplicate(true)
	replacement.persistence_enabled = persistence_enabled
	replacement.cave_playtest = cave_playtest
	replacement.test_persistence_override = test_persistence_override
	replacement.authoring_start = authoring_start
	replacement.character_id = character_id if authoring_start.is_finite() else target_id
	replacement.starter_kit = kit
	replacement.save_directory = save_directory if target_id.is_empty() or authoring_start.is_finite() else CharacterSlots.path_for(target_id)
	replacement.controller_settings_path=controller_settings_path
	replacement.slice_quality_path = slice_quality_path
	replacement._pad.set_bindings(_pad.bindings)
	get_parent().add_child(replacement)
	if not replacement.load_result.ok:
		session_menu.feedback(_save_error_text(replacement.load_result.error))
		replacement.queue_free()
		return null
	if publish_initial:
		var created: Dictionary = replacement.save_now()
		if not created.ok:
			session_menu.feedback(_save_error_text(created.error))
			replacement.queue_free()
			_activate_player_camera()
			return null
	if get_tree().current_scene == self:
		get_tree().current_scene = replacement
	get_parent().remove_child(self)
	# Reclaim the viewport after the previous camera has actually left it.
	replacement._activate_player_camera()
	queue_free()
	return replacement

func save_now() -> Dictionary:
	if _in_tower():
		return {"ok": false, "error": "عُد إلى عين السنديان للحفظ."}
	if cave_playtest or not persistence_enabled or not session_started:
		return {"ok": false, "error": "لم تبدأ جلسة قابلة للحفظ."}
	_finish_save()
	var state: Dictionary = _snapshot.capture(self)
	_last_save_result = _save_store.write(state)
	return _last_save_result

func _save_milestone() -> void:
	if _uses_profiles() and not character_id.is_empty() and session_started:
		_save_milestone_pending = true

func _save_async() -> void:
	if _in_tower() or cave_playtest or not persistence_enabled or not session_started:
		return
	var capture_started := Time.get_ticks_usec()
	var state: Dictionary = _snapshot.capture(self)
	save_capture_max_usec = maxi(save_capture_max_usec, Time.get_ticks_usec() - capture_started)
	_save_thread = Thread.new()
	var error := _save_thread.start(func() -> Dictionary: return _save_store.write(state))
	if error != OK:
		_save_thread = null
		hud.notify("تعذّر بدء الحفظ التلقائي.")

func _poll_save() -> void:
	if _save_thread != null and not _save_thread.is_alive():
		_finish_save()
		if not _last_save_result.get("ok", false):
			hud.notify(_save_error_text(_last_save_result.get("error", "خطأ كتابة")))

func _finish_save() -> void:
	if _save_thread != null:
		var result = _save_thread.wait_to_finish()
		_last_save_result = result if result is Dictionary else {"ok": false, "error": "لم تكتمل كتابة الحفظ."}
		if _last_save_result.get("ok", false):
			autosaves_completed += 1
		_save_thread = null

func _initialize_persistence_modules() -> void:
	guild_adapter.configure(combat)
	guild = Guild.new()
	guild.configure(economy, guild_adapter, clock.hours)
	guild.changed.connect(_guild_changed)
	guild.notice.connect(_guild_notice)
	guild.actor_damaged.connect(func(id: StringName, amount: int) -> void:
		var view: Variant = guild_views._views.get(id, _caravan_views.get(id))
		if is_instance_valid(view): view.show_damage(amount))
	persistence_modules[&"guild"] = guild
	economic_recovery = EconomicRecovery.new()
	economic_recovery.configure(economy, guild)
	persistence_modules[&"economic_recovery"] = economic_recovery
	village_livelihood = VillageLivelihood.new()
	village_livelihood.configure(economy)
	persistence_modules[&"village_livelihood"] = village_livelihood
	lifecycle = MonsterLifecycle.new()
	lifecycle.configure(combat, clock.hours, _can_respawn)
	lifecycle.cave_playtest=cave_playtest and not persistence_enabled
	hud.speed_requested.connect(_cycle_world_speed)
	hud.show_speed(clock.rate)

func _can_respawn(id: StringName) -> bool:
	if guild.enemy_ai.has(id): return false
	if id == Guild.GOBLIN:
		for contract in guild.contracts.values():
			if contract.status == &"active" and contract.saw_dead: return false
	return true

func _cycle_world_speed() -> void:
	clock.rate = {1: 2, 2: 4, 4: 1}[clock.rate]
	hud.show_speed(clock.rate)

func _toggle_progression() -> void:
	mount_panel.close()
	hud.close_market()
	news_panel.close()
	livelihood.close()
	equipment.close()
	atlas.close()
	guild_panel.close()
	_interact_pending = false
	_attack_pending = false
	progression_panel.toggle()

func _sync_hero_caps() -> void:
	var caps := HeroKit.caps(hero_kit.state,progression.state.attributes) if hero_kit.enabled else Vector2(100,100)
	combat.resources.set_caps(caps)

func _refresh_arcana_slots() -> void:
	if not hero_kit.enabled or not combat.arcana_enabled or combat.enhancements.slots != 1 or progression.character_track().level < 3 or _player_in_combat(): return
	var current: Array[StringName]=combat.enhancements.equipped.duplicate()
	current.append(&"stride")
	if combat.setup_arcana(2,current,false):
		hud.notify("فُتحت خانة التعزيز الثانية · خطوة خفيفة على 8.")
		_save_milestone()

func _learn_arcana(enhancement: StringName) -> void:
	var current: Array[StringName]=combat.enhancements.equipped.duplicate()
	if current.is_empty(): current.append(enhancement)
	var slots := maxi(combat.enhancements.slots,2 if progression.character_track().level >= 3 else 1)
	if combat.setup_arcana(slots,current,false):
		hud.notify("تعلّمت الشرارة والشفاء · Z وX، وتعزيزًا على 7.")
		_save_milestone()

func _armor_load() -> int:
	if not hero_kit.enabled: return 0
	return HeroKit.armor_burden(hero_kit.state, progression.attribute_rank(&"endurance"))

func _gear_resistance() -> Dictionary:
	var factors := {}
	if not hero_kit.enabled: return factors
	for id in hero_kit.state.slots.values():
		var kind: StringName=HeroKit.GEAR[id].get("resist",&"")
		if kind != &"":
			factors[kind] = float(factors.get(kind,1.0)) * (0.60 if hero_kit.state.gear_ranks.has(id) else 0.75)
	return factors

func _safe_to_gear() -> bool:
	return hero_kit.enabled and session_started and player.hp > 0 and not _player_in_combat() and not dodge.active() and combat.can_switch_weapon() and not mount.state.mounted

func _smith_ready() -> bool:
	return _smith_service_reason() == &""

func _smith_service_reason() -> StringName:
	if world_definition != null: return &"invalid"
	if not _safe_to_gear(): return &"busy"
	var smith = residents[&"rashid"]
	if not smith.at_work: return &"merchant_absent"
	if player.position.distance_to(smith.position) > 34.0: return &"too_far"
	return &""

func _pay_smith(price: int) -> bool:
	if not _smith_ready() or trade.player[&"copper"] < price: return false
	_credit_smith(price)
	return true

func _credit_smith(price: int) -> void:
	trade.player[&"copper"] -= price
	economy.sites[&"smith"].copper += price
	economy._record(&"oak",&"hero_smith_payment",{"copper":price})

func buy_gear(id: StringName) -> bool:
	if not HeroKit.GEAR.has(id) or hero_kit.state.owned.has(id) or not _pay_smith(HeroKit.GEAR[id].price): return false
	hero_kit.state.owned[id]=true
	_save_milestone()
	return true

func equip_gear(id: StringName) -> bool:
	if not _safe_to_gear() or not hero_kit.state.owned.has(id): return false
	var slot: StringName=HeroKit.GEAR[id].slot
	if hero_kit.state.slots.get(slot) == id: hero_kit.state.slots.erase(slot)
	else: hero_kit.state.slots[slot]=id
	_sync_hero_caps()
	_save_milestone()
	return true

func upgrade_gear(id: StringName) -> bool:
	var weapon: bool = armory.state.owners.get(id) == &"player"
	if not weapon and not hero_kit.state.owned.has(id): return false
	if not weapon and not HeroKit.GEAR[id].has("resist"): return false
	var ranks: Dictionary=hero_kit.state.weapon_ranks if weapon else hero_kit.state.gear_ranks
	if ranks.has(id) or not _pay_smith(3): return false
	ranks[id]=1
	if not combat.arcana_enabled: _learn_arcana(&"power")
	_save_milestone()
	return true

func _attribute_site_reason() -> StringName:
	# Standalone legacy arenas have no journey or flame.
	if not progression.adventure_enabled(): return &""
	if _near_rest() == &"" or not _safe_to_gear() or _rest_wait_until > 0.0 or not economy.player_job.is_empty():
		return &"at_flame"
	return &""

func respec_reason() -> StringName:
	if not progression.adventure_enabled(): return &"invalid"
	var location := _attribute_site_reason()
	if location != &"": return location
	if not combat._shots.is_empty(): return &"busy"
	if progression.attribute_rank(&"intellect") + Progression._sum(progression.state.attributes) == 0: return &"no_ranks"
	return &"funds" if trade.player[&"copper"] < 2 else &""

func respec_attributes() -> bool:
	if respec_reason() != &"": return false
	if world_definition == null:
		_credit_smith(2)
	else:
		trade.player[&"copper"] -= 2
		_rest_fees += 2
	for id in progression.state.attributes: progression.state.attributes[id]=0
	hero_kit.state.intellect=0
	player.hp=mini(player.hp,progression.max_health())
	_progression_changed()
	return true

func _progression_changed() -> void:
	_sync_hero_caps()
	var checkpoint: Array=[progression.character_track().level,progression.state.attributes.duplicate(),progression.attribute_rank(&"intellect")]
	if checkpoint != _last_progress_checkpoint:
		_last_progress_checkpoint=checkpoint
		_save_milestone()
	# Increasing vitality raises the cap only; it never heals or resurrects.
	player.max_hp = progression.max_health()
	_update_inventory()

func _weapon_trade_allowed(village: StringName) -> bool:
	return _market_reason(village) == &""

func _market_reason(village: StringName) -> StringName:
	if world_definition != null or village not in MARKET_SPOTS: return &"invalid"
	if not session_started: return &"no_session"
	if player.hp <= 0: return &"dead"
	if not _near(MARKET_SPOTS[village]): return &"too_far"
	var merchant = residents[MERCHANTS[village]]
	if clock.hour < merchant.definition.start_hour or clock.hour >= merchant.definition.end_hour: return &"closed"
	if not merchant.at_work or merchant.position.distance_to(MARKET_SPOTS[village]) > REACH: return &"merchant_absent"
	return &""

func _operation_rejected(code: StringName) -> void:
	hud.reject(code)

func _armory_changed() -> void:
	_sync_wind_cache()
	combat.weapon_id = armory.equipped_family()
	combat._effect.advance(0.0, combat.weapon_id, player.facing)
	combat.sync_weapon_view()
	_update_inventory()
	progression_panel.refresh()

func _armory_transaction(village: StringName, kind: StringName, item: StringName, copper: int) -> void:
	_save_milestone()
	economy._record(village, kind, {"item": item, "definition": Armory.GENESIS[item].definition, "copper": copper})

func _toggle_guild() -> void:
	if world_definition != null: return
	mount_panel.close()
	progression_panel.close()
	if guild_panel.is_open():
		guild_panel.close()
		return
	if player.position.distance_to(Guild.HALL) > Guild.JOIN_REACH:
		hud.notify("مقر النقابة في عين السنديان، إلى الشرق من السوق.")
		return
	hud.close_market()
	news_panel.close()
	livelihood.close()
	equipment.close()
	atlas.close()
	guild_panel.open_board()
	_refresh_guild()

func _refresh_guild() -> void:
	if guild != null and guild_panel.is_node_ready() and guild_panel.is_open():
		var history: Array = guild.reports.map(func(record: Dictionary): return record.text)
		history.append_array(guild.journal)
		guild_panel.refresh(guild.board_entries(), guild.player_member, guild.player_trust,
			guild.player_contract, history, _guild_revision, clock.hours)

func _guild_changed() -> void:
	_guild_revision += 1
	_refresh_guild()

func _guild_notice(message: String) -> void:
	hud.notify(message)

func _guild_join() -> void:
	if guild.join(player.position):
		guild_panel.feedback("أصبحت عضوًا. يمكنك قبول المهام أو مواصلة استكشافك بحرية.")
	_refresh_guild()

func _guild_accept(identifier: int) -> void:
	if guild.accept(identifier, player.position):
		guild_panel.feedback("قابل القافلة عند سوق السنديان قبل الانطلاق، ثم سر برفقتها.")
	else:
		guild_panel.feedback("تعذّر القبول؛ قد يكون مغامر آخر تولى المهمة أو انتهى موعدها.")
	_refresh_guild()

func _guild_reject(identifier: int) -> void:
	if guild.reject(identifier):
		guild_panel.feedback("رُفض العرض دون عقوبة. يبقى متاحًا لغيرك.")
	_refresh_guild()

func _guild_abandon() -> void:
	if guild.abandon(player.position):
		guild_panel.feedback("انتهت مرافقتك؛ أُعيد الحجز إلى صاحب العقد ولم تُدفع مكافأة.")
	_refresh_guild()

func _save_error_text(error: String) -> String:
	print("CARLOS_SAVE_ERROR ", error)
	if "VERSION" in error:
		return "هذا الحفظ يحتاج إصدارًا آخر من اللعبة. بقيت ملفاتك كما هي."
	if "UNAVAILABLE" in error or "NOT_READABLE" in error:
		return "لا توجد نسخة محفوظة سليمة يمكن متابعتها."
	if "WRITE_FAILED" in error or "PUBLISH_FAILED" in error:
		return "تعذّرت الكتابة إلى مجلد الحفظ. أعد المحاولة."
	return "تعذّر التحقق من الحفظ. لم أغيّر العالم الحالي."

func _request_quit() -> void:
	if _quitting:
		return
	if _in_tower():
		_tower.leave()
	if persistence_enabled and session_started:
		var result := save_now()
		if not result.ok:
			_open_session_menu("تعذّر الحفظ، أبقيت اللعبة مفتوحة: %s" % result.error)
			session_menu.offer_unsaved_exit("تعذّر حفظ التغييرات. يمكنك إعادة الحفظ أو الخروج دونها.")
			return
	_quitting = true
	get_tree().quit()

func _notification(what: int) -> void:
	if what==NOTIFICATION_WM_WINDOW_FOCUS_IN: _pad_focus=true
	if what==NOTIFICATION_WM_WINDOW_FOCUS_OUT and is_node_ready():
		_pad_focus=false
		_close_pad_quick()
		_pad.suspend()
		_aim.clear()
		combat.discard_spear_buffer()
		combat.discard_dagger_buffer()
		_attack_pending=false
		_attack_direction=Vector2.ZERO
		_special_pending=false
		_spell_pending=&""
		_enhancement_pending=0
		_dodge_pending=false
		_guard_pending=false
		combat.guard.reset()
		player.show_sword_guard(false,Vector2.ZERO)
		Input.action_release(&"guard")
	if what == NOTIFICATION_WM_CLOSE_REQUEST and is_node_ready() and persistence_enabled:
		_request_quit()

func _exit_tree() -> void:
	_finish_save()


func _in_tower() -> bool:
	return is_instance_valid(_tower) and _tower.active()

func rest_points() -> Dictionary:
	return Journey.POINTS if world_definition == null else world_definition.rest_points

func _near_rest() -> StringName:
	if not hero_kit.enabled: return &""
	var points := rest_points()
	for id in points:
		var point: Vector2=points[id].position
		if player.position.distance_to(point)<=30.0 and not combat._blocked(player.position,point): return id
	return &""

func _other_rest() -> StringName:
	var here := _near_rest()
	if world_definition == null:
		return &"oak" if here==&"willow" else &"willow"
	for id in rest_points():
		if id != here and journey.state.visited.has(id): return id
	return &""

func _rest_here() -> bool:
	var id:=_near_rest()
	if id==&"" or not _safe_to_gear() or not economy.player_job.is_empty(): return false
	journey.state.last=id
	journey.state.visited[id]=true
	player.hp=player.max_hp
	combat.resources.reset()
	_sprint_exhausted=false
	_update_inventory()
	_save_milestone()
	hud.notify("استعدت مواردك. سُجلت نقطة الراحة.")
	return true

func _begin_rest_wait(hour: float) -> bool:
	if hour not in [7.0,19.0] or _rest_wait_until>0.0 or not _rest_here(): return false
	var target:=floorf(clock.hours/24.0)*24.0+hour
	_rest_wait_until=target if target>clock.hours+0.001 else target+24.0
	return true

func _step_rest_wait() -> void:
	for i in 36:
		if _rest_wait_until<=clock.hours+0.000001 or _near_rest()==&"" or _player_in_combat():
			_rest_wait_until=0.0
			rest_panel.refresh()
			_save_milestone()
			return
		var step:=minf(0.15,(_rest_wait_until-clock.hours)*clock.SECONDS_PER_HOUR)
		_world_step(step,0.0)
	_sync_caravan_views(0.0)
	guild_views.sync(0.0)

func _travel_to_rest(id: StringName) -> bool:
	var points := rest_points()
	if not points.has(id) or not journey.state.visited.has(id) or id==_near_rest() or _near_rest()==&"" \
		or _rest_wait_until>0.0 or not _safe_to_gear() or not economy.player_job.is_empty(): return false
	for contract in guild.contracts.values():
		if contract.escort==&"player" and contract.status in [&"active",&"accepted"]: return false
	var point: Vector2 = points[id].position
	var region := id if world_definition == null else StringName(points[id].region)
	if world_definition != null: point = _world_arrival(region, point)
	if not point.is_finite() or not stream.ensure_region(region): return false
	combat.clear_boundary_attacks()
	_discard_pad_intent()
	player.position=point
	player.velocity=Vector2.ZERO
	player.reset_physics_interpolation()
	rest_panel.close()
	_activate_player_camera()
	_update_context()
	_save_milestone()
	return true

func _death_drop_point(origin: Vector2, fallback: Vector2) -> Vector2:
	var definition: Resource=stream.region_at(origin)
	if definition == null: return fallback
	var circle:=CircleShape2D.new()
	circle.radius=7.0
	var query:=PhysicsShapeQueryParameters2D.new()
	query.shape=circle
	query.collision_mask=1
	var space:=player.get_world_2d().direct_space_state
	for offset in [Vector2.ZERO,Vector2(14,0),Vector2(-14,0),Vector2(0,14),Vector2(0,-14),Vector2(20,20),Vector2(-20,20),Vector2(20,-20),Vector2(-20,-20)]:
		var point: Vector2=origin+offset
		if not definition.bounds.grow(-8).has_point(point): continue
		if world_definition == null and CaveInterior.contains(origin) and not CaveInterior.contains_floor(point): continue
		if not offset.is_zero_approx() and combat._blocked(origin,point): continue
		query.transform=Transform2D(0,point)
		if space.intersect_shape(query,1).is_empty(): return point
	if journey.state.essence>0: hud.notify("تعذّر تثبيت الجوهر قرب موضع السقوط؛ نُقل إلى موقدك.")
	return fallback

func _essence_in_reach() -> bool:
	if journey.state.drop.is_empty() or player.hp<=0 or mount.state.mounted: return false
	var point: Vector2=journey.state.drop.point
	return Combat.same_space(player.position,point) and player.position.distance_to(point)<=24.0 and not combat._blocked(player.position,point)

func _recover_essence() -> bool:
	if not _essence_in_reach() or not journey.take(): return false
	_sync_essence_marker()
	hud.show_soul_balance(journey.state.essence)
	_save_milestone()
	hud.notify("استعدت جوهر الأرواح.", true)
	return true

func _sync_essence_marker() -> void:
	if not is_instance_valid(_essence_marker): return
	var point: Vector2=journey.state.drop.get("point",Vector2.INF)
	_essence_marker.visible=point.is_finite() and Combat.same_space(player.position,point)
	if _essence_marker.visible:
		var drawing_point := art_terrain.project(point) if _on_art_ground() and art_terrain.contains(point) else point
		_essence_marker.position = drawing_point + Vector2(-5, -13)

func soul_level_blocker() -> StringName:
	if not progression.uses_souls() or not rest_panel.is_open() or _near_rest() == &"" \
		or not _safe_to_gear() or _rest_wait_until > 0.0 or not economy.player_job.is_empty():
		return &"busy"
	if journey.level() >= Journey.MAX_LEVEL: return &"level_limit"
	if progression.attribute_points() >= progression.remaining_attribute_ranks():
		return &"ranks_covered"
	if journey.state.essence < journey.level_cost(): return &"souls_short"
	return &""

func buy_soul_level(expected_level: int, expected_cost: int) -> bool:
	if soul_level_blocker() != &"": return false
	if not journey.buy_level(expected_level, expected_cost): return false
	_progression_changed()
	hud.notify("بلغت المستوى %d وحصلت على نقطتي تطوير." % journey.level(), true)
	return true

func _west_tally_reachable() -> bool:
	if WestLayout.TALLY in discovered or not _authored_patches.has(WestLayout.REGION) or not _safe_to_gear() or _modal_open():
		return false
	var point: Vector2 = _west_tally.position
	return player.position.distance_to(point) <= 23.0 and not combat._blocked(player.position, point)

func _discover_west_tally() -> bool:
	if not _west_tally_reachable() or not adventure_bag.record_west_tally(): return false
	discovered.append(WestLayout.TALLY)
	atlas.update_player(player.position, discovered)
	hud.notify_discovery("اكتشاف · " + WestLayout.TALLY_NAME)
	_update_inventory()
	_save_milestone()
	return true

func _quiet_reachable() -> bool:
	return hero_kit.enabled and player.hp>0 and not mount.state.mounted and not discovered.has(Exploration.QUIET_ID) \
		and Exploration.weather(clock.hours)==&"mist" and player.position.distance_to(Exploration.QUIET_POINT)<=28.0 \
		and not combat._blocked(player.position,Exploration.QUIET_POINT)

func _discover_quiet_place() -> bool:
	if not _quiet_reachable(): return false
	discovered.append(Exploration.QUIET_ID)
	atlas.update_player(player.position,discovered)
	hud.notify_discovery("اكتشاف · المقعد الحجري")
	_save_milestone()
	return true

func _reachable_world_place(region: Resource) -> Dictionary:
	if region == null or player.hp <= 0 or _modal_open() or _player_in_combat():
		return {}
	for place in region.places:
		if place.get("inspect", false) and player.position.distance_squared_to(place.position) <= 32.0 * 32.0 \
				and not combat._blocked(player.position, place.position):
			return place
	return {}

func _inspect_world_place() -> bool:
	var place := _reachable_world_place(stream.region_at(player.position))
	if place.is_empty():
		return false
	if place.id not in discovered:
		discovered.append(place.id)
		atlas.update_player(player.position, discovered)
		_save_milestone()
	hud.notify(place.description)
	return true

func _reachable_slice_landmark() -> Dictionary:
	if not _safe_to_gear() or _rest_wait_until > 0.0 or _modal_open() or combat.has_loot_nearby(): return {}
	var region: Resource = stream.region_at(player.position)
	var landmark: Dictionary = P8SliceLandmark.BY_REGION.get(region.id, {})
	if landmark.is_empty() or not _slice_props.has(region.id) or landmark.id in discovered: return {}
	if player.position.distance_to(landmark.position) > P8SliceLandmark.REACH: return {}
	if combat._blocked(player.position, landmark.position): return {}
	return landmark

func _inspect_slice_landmark() -> bool:
	var landmark := _reachable_slice_landmark()
	if landmark.is_empty(): return false
	var learned := false
	if landmark.id == P8SliceLandmark.POOL_ID:
		# Do not reconfigure an existing mage's enhancement slots/cooldowns.
		if not combat.arcana_enabled:
			_learn_arcana(&"ember")
			if not combat.arcana_enabled: return false
			learned = true
		if not adventure_bag.record_river_votive(): return false
	discovered.append(landmark.id)
	atlas.update_player(player.position, discovered)
	_save_milestone()
	if learned:
		hud.notify("وجدت وشاح الرحّال وتعلّمت الشرارة والترميم وتعزيز اللهب. راجع تلميحات السحر.")
	elif landmark.id == P8SliceLandmark.POOL_ID:
		hud.notify_discovery("اكتشاف · وشاح الرحّال")
	else:
		hud.notify_discovery("اكتشاف · " + landmark.name)
	return true

func _journal_rows() -> Array:
	if world_definition != null:
		var known: Array = []
		for place in stream.atlas_places(true):
			if place.id in discovered: known.append({"name": place.name, "description": place.description})
		return [[], [], [], known]
	var quests: Array = []
	for contract in guild.contracts.values():
		if contract.escort != &"player": continue
		var label: String={&"accepted":"مقبول", &"active":"جارٍ", &"completed":"مكتمل", &"failed":"غير مكتمل"}.get(contract.status,"عرض")
		quests.append({"name":"مرافقة القافلة · %s" % label,"description":"تابع تفاصيل المسار والمكافأة من نافذة النقابة."})
	if quests.is_empty(): quests.append({"name":"نقابة درب القريتين","description":"تقدم النقابة مهام مرافقة اختيارية. لا توجد مهمة مسجلة الآن."})
	var information: Array=[
		{"name":"الموقد","description":"استرح لحفظ تقدمك، وانتظر الصباح أو المساء، وسافر بين المواقد التي استخدمتها."},
		{"name":"الاستعداد للمغامرة","description":"راشد في ورشة عين السنديان يبيع المعدات ويطوّرها أثناء عمله. من غابة الندى يقود الفرع الجنوبي إلى أطلال المراقب، ثم إلى وهدة الصخر."}
	]
	if CaveInterior.INSCRIPTION_ID in discovered: information.append({"name":CaveInterior.INSCRIPTION_TITLE,"description":CaveInterior.INSCRIPTION_TEXT})
	var rumors: Array=[{"name":"شائعة المقعد الحجري","description":"يقول أهل الصفصاف إن على الطريق فسحة تُرى في الضباب الصباحي. لا علامة لها قبل العثور عليها."}]
	var discoveries: Array=[]
	for place in atlas._places:
		if place.id in discovered: discoveries.append({"name":place.name,"description":place.description})
	if CaveInterior.SECRET_ID in discovered:
		discoveries.append({"name":"مخبأ الصخر","description":"وجدت مدخلًا مخفيًا خلف الحجر المتشقق."})
	return [quests,rumors,information,discoveries]


func _terrain_for_region(region: Resource) -> ArtTerrain:
	if region == null or region.authored_scene == null:
		return null
	if _region_terrains.has(region.id):
		return _region_terrains[region.id]
	var projection := world_definition.terrain_script.new(region) as ArtTerrain
	if projection == null or not projection.has_samples():
		return null
	var scene: Node = region.authored_scene.instantiate()
	if not scene is AuthoredPatch:
		scene.free()
		return null
	var patch := scene as AuthoredPatch
	patch.configure_projection(projection, world_definition.asset_catalog, region)
	if not patch.is_valid():
		patch.free()
		return null
	projection.authored_shapes = patch.solid_shapes(region.bounds.position)
	patch.free()
	_region_terrains[region.id] = projection
	return projection


func _configure_world() -> bool:
	if world_definition.asset_catalog == null or not is_finite(world_definition.asset_catalog.pixel_scale) or world_definition.asset_catalog.pixel_scale <= 0.0:
		return false
	art_terrain = _terrain_for_region(world_definition.region(world_definition.entry_region))
	if art_terrain == null:
		return false
	authoring_start = _world_arrival(world_definition.entry_region, world_definition.entry_position)
	current_region = world_definition.entry_region
	journey.state.last = world_definition.starting_rest
	character_id = String(world_definition.id)
	if not test_persistence_override or not save_directory.begins_with("user://saves/tests/"):
		save_directory = SaveStore.world_directory(world_definition.id)
		if _combat_test_enabled:
			save_directory = save_directory.path_join("combat-test")
	if controller_settings_path.is_empty():
		controller_settings_path = save_directory + "/controller.cfg"
	if slice_quality_path == SliceQuality.FILE:
		slice_quality_path = save_directory + "/quality.cfg"
	if boot_mode == &"menu":
		_read_world_on_start = true
		boot_mode = &"fresh"
	combat.art_terrain = art_terrain
	_art_figure_script = load(ArtTerrain.ROOT + "figure.gd")
	return true


func _restore_world_session() -> bool:
	_finish_save()
	var saved: Dictionary = _save_store.read()
	if not saved.ok:
		hud.notify("تعذّر استعادة حفظ العالم")
		return false
	return _replace_session(&"resume", saved.state) != null


func _world_arrival(region_id: StringName, point: Vector2) -> Vector2:
	var region := world_definition.region(region_id)
	var projection := _terrain_for_region(region)
	if region == null or projection == null or not projection.contains(point): return Vector2.INF
	return Mount.HorseRoutes.recovery_position(point, 7.0, region.bounds,
		func(_point: Vector2) -> bool: return true, projection.placement_blocked)


func _on_art_ground() -> bool:
	return art_terrain != null and is_instance_valid(player) and art_terrain.contains(player.global_position)


func _art_pointer_heading(screen_point: Vector2, fallback: Vector2) -> Vector2:
	var visual := get_canvas_transform().affine_inverse() * screen_point
	var offset := art_terrain.unproject(visual, 0.62) - player.global_position
	return fallback if offset.length_squared() < PlayerAim.DEADZONE * PlayerAim.DEADZONE else offset.normalized()


func _sync_projected_aim_marker(origin: Vector2, heading: Vector2, locked: bool, candidate := false) -> void:
	if _on_art_ground():
		var foot := player.global_position
		origin = art_terrain.project(foot, 0.62)
		heading = origin.direction_to(art_terrain.project(foot + heading * PlayerAim.MARKER_DISTANCE, 0.62))
	_aim.sync_marker(origin, heading, locked, candidate)


func _art_figure(actor: Actor, wolf_index := -1) -> Node2D:
	var figure := actor.get_node_or_null("AuthoredFigure") as Node2D
	if figure == null:
		figure = _art_figure_script.new()
		figure.name = "AuthoredFigure"
		figure.terrain = art_terrain
		figure.actor = actor
		figure.wolf_index = wolf_index
		actor.authored_figure = true
		actor.queue_redraw()
		actor.add_child(figure)
	return figure


func _update_art_identity_view() -> void:
	var profile := art_terrain.profile(_lighting_hours())
	if profile != _art_profile:
		var patch: Node2D = _authored_patches.get(art_terrain.region_id)
		var props := [] if patch == null else patch.get_node("Props").get_children()
		_art_lamps.clear()
		if is_instance_valid(_art_ground):
			_art_ground.set_profile(profile)
		for prop in props:
			if prop.has_method("set_profile"):
				prop.set_profile(profile)
			var lamp: Variant = prop.get("porch_offset")
			if lamp is Vector2 and lamp.is_finite():
				_art_lamps.append(prop)
		_art_profile = profile
	_sync_camera_frame()
	if is_instance_valid(combat._effect):
		combat._effect.position = art_terrain.project(player.global_position) - player.global_position
		combat._effect.scale.y = ArtTerrain.SIN_PITCH
	var figure := _art_figure(player)
	figure.light_profile = profile
	figure.porch_fill = _art_porch_fill(player.global_position, profile)
	figure.update_pose()
	var wolf_index := 0
	for threat: Dictionary in combat.threats:
		if threat.region != art_terrain.region_id or threat.kind != &"wolf":
			continue
		var index := wolf_index % ArtTerrain.WOLF_STARTS.size()
		wolf_index += 1
		var actor: Combat.MonsterActor = threat.actor
		if not is_instance_valid(actor):
			continue
		figure = _art_figure(actor, index)
		figure.light_profile = profile
		figure.porch_fill = _art_porch_fill(actor.global_position, profile)
		figure.update_pose()
		if is_instance_valid(actor.ground_loot):
			var point: Vector2 = actor.ground_loot.global_position
			actor.ground_loot.set_projection_offset(art_terrain.project(point) - point)


func _art_porch_fill(point: Vector2, profile: int) -> float:
	if profile == 0:
		return 0.0
	var amount := 0.0
	for prop in _art_lamps:
		if not is_instance_valid(prop): continue
		var lamp: Vector2 = prop.global_position + prop.get("porch_offset")
		var distance := point.distance_to(lamp) / ArtTerrain.UNITS
		if distance < 2.75 and art_terrain.clear_reach(lamp, point):
			amount = maxf(amount, 1.0 - smoothstep(0.35, 2.75, distance))
	return amount * (0.20 if profile == 2 else 0.09)
