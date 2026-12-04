extends Node2D

const Actor = preload("res://actor.gd")
const Resident = preload("res://resident.gd")
const WorldClock = preload("res://world_clock.gd")
const Trade = preload("res://market.gd")
const Hud = preload("res://hud.gd")
const Stream = preload("res://region_stream.gd")
const Combat = preload("res://combat.gd")
const Probe = preload("res://probe.gd")
const Equipment = preload("res://equipment.gd")
const Economy = preload("res://economy.gd")
const Livelihood = preload("res://livelihood.gd")
const WorkActivity = preload("res://work_activity.gd")
const LocalNews = preload("res://local_news.gd")
const NewsPanel = preload("res://news_panel.gd")

const SPAWN := Vector2(306, 306)
const REACH := 34.0
const PEOPLE := ["salma", "adel", "hazem", "rashid", "layla", "faris", "suhail", "maryam"]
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
var stream := Stream.new()
var combat := Combat.new()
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
var _light := CanvasModulate.new()
var _camera := Camera2D.new()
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

func _ready() -> void:
	_bind_input()
	add_child(_light)
	add_child(clock)
	_actors.y_sort_enabled = true
	add_child(_actors)
	player = preload("res://actor.tscn").instantiate()
	player.role = Actor.ROLE_PLAYER
	player.position = SPAWN
	player.tint = Color("#516d8b")
	player.light = Color("#9fc0c1")
	player.max_hp = 8
	player.hp = player.max_hp
	_actors.add_child(player)
	for id in PEOPLE:
		var resident := Resident.new()
		resident.configure(load("res://residents/%s.tres" % id))
		residents[resident.definition.id] = resident
		add_child(resident)
	economy.configure(trade, residents, clock.hours, true, true)
	economy.fact.connect(news.accept_fact)
	trade.transaction.connect(_trade_fact)
	player.add_child(_work_view)

	add_child(hud)
	add_child(news_panel)
	news.changed.connect(_news_changed)
	hud.news_requested.connect(_toggle_news)
	add_child(livelihood)
	livelihood.work_requested.connect(_begin_work)
	livelihood.work_cancelled.connect(_cancel_work)
	livelihood.bread_requested.connect(_eat_bread)
	atlas = preload("res://atlas.tscn").instantiate()
	add_child(atlas)
	hud.market_action.connect(_market_action)
	hud.resource_requested.connect(_select_resource)
	hud.atlas_requested.connect(_toggle_atlas)
	hud.equipment_requested.connect(_toggle_equipment)
	trade.changed.connect(_update_inventory)

	combat.player = player
	combat.actors = _actors
	combat.hud = hud
	combat.on_defeat = _return_to_village
	combat.inventory = trade.player
	combat.inventory_changed.connect(_update_inventory)
	add_child(combat)
	_world_genesis = _world_explained()
	if DisplayServer.get_name() != "headless":
		combat.warm_up()
	equipment = Equipment.new()
	add_child(equipment)
	equipment.configure(combat, trade, economy)
	equipment.changed.connect(_update_inventory)
	stream.z_index = -10
	stream.activated.connect(_region_activated)
	stream.deactivated.connect(_region_deactivated)
	add_child(stream)
	atlas.configure(stream.atlas_regions(), stream.atlas_places())

	var bounds: Rect2 = stream.definitions[0].bounds
	for region in stream.definitions:
		bounds = bounds.merge(region.bounds)
	_camera.limit_left = int(bounds.position.x)
	_camera.limit_top = int(bounds.position.y)
	_camera.limit_right = int(bounds.end.x)
	_camera.limit_bottom = int(bounds.end.y)
	_camera.process_callback = Camera2D.CAMERA2D_PROCESS_PHYSICS
	player.add_child(_camera)
	_update_inventory()
	_update_context()
	add_child(probe)
	probe.configure(self, OS.get_cmdline_user_args())

func _physics_process(delta: float) -> void:
	var direction := Vector2.ZERO
	var speed := Actor.WALK
	if not _modal_open():
		direction = Input.get_vector(&"move_left", &"move_right", &"move_up", &"move_down")
		if Input.is_action_pressed(&"run"):
			speed = Actor.RUN
	player.drive(direction, speed, delta)
	if _interact_pending:
		_interact_pending = false
		if not atlas.is_open() and not equipment.is_open() and not livelihood.is_open() and not news_panel.is_open():
			_interact()
	if _attack_pending:
		_attack_pending = false
		if not _modal_open():
			combat.attack(_attack_direction)
		_attack_direction = Vector2.ZERO

	for resident in residents.values():
		resident.advance(clock.hour, delta)
	economy.advance_travel(delta)
	_sync_caravan_views(delta)
	_economy_elapsed += delta
	if _economy_elapsed >= 0.15:
		_economy_elapsed = 0.0
		economy.set_player_presence(player.position)
		var economy_started := Time.get_ticks_usec()
		economy.advance(clock.hours)
		economy_tick_max_usec = maxi(economy_tick_max_usec, Time.get_ticks_usec() - economy_started)
		for id in residents:
			residents[id].set_activity(economy.activity_for(id))
		var pending: bool = not economy.player_job.is_empty()
		if _player_was_working and not pending:
			hud.notify("انتهى العمل. راجع حقيبتك ورصيدك.")
		_player_was_working = pending
		_refresh_livelihood()
		_update_inventory()
		for village in BUYERS:
			var buyer_present: bool = residents[BUYERS[village]].position.distance_to(MARKET_SPOTS[village]) <= REACH
			var sold := trade.settle(village, clock.hours, buyer_present)
			for resource in sold:
				hud.notify("اشترى %s %s من عرضك." % [residents[BUYERS[village]].definition.title, RESOURCE_NAMES[resource]])
	if combat.tick(delta):
		_update_inventory()
	_update_context()

func _process(delta: float) -> void:
	stream.update_position(player.position)
	_light.color = clock.daylight()
	atlas.update_player(player.position, discovered)
	_status_elapsed += delta
	if _perf_visible and _status_elapsed >= 0.5:
		_status_elapsed = 0.0
		hud.show_performance(probe.performance_text())

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		if not _modal_open():
			_attack_direction = (get_global_mouse_position() - player.position - Vector2(0, -12)).normalized()
			_attack_pending = true
		return
	if event.is_action_pressed(&"interact"):
		_interact_pending = true
	elif event.is_action_pressed(&"attack"):
		_attack_pending = true
	elif event.is_action_pressed(&"equipment"):
		_toggle_equipment()
	elif event.is_action_pressed(&"news"):
		_toggle_news()
	elif event.is_action_pressed(&"equip_sword"):
		_equip(&"sword")
	elif event.is_action_pressed(&"equip_axe"):
		_equip(&"axe")
	elif event.is_action_pressed(&"equip_bow"):
		_equip(&"bow")
	elif event.is_action_pressed(&"atlas"):
		_toggle_atlas()
	elif event.is_action_pressed(&"diagnostics"):
		_perf_visible = not _perf_visible
		_status_elapsed = 0.5
		if not _perf_visible:
			hud.show_performance("")

func _input(event: InputEvent) -> void:
	if event.is_action_pressed(&"dismiss"):
		if news_panel.is_open():
			news_panel.close()
		elif livelihood.is_open():
			livelihood.close()
		elif equipment.is_open():
			equipment.close()
		elif atlas.is_open():
			atlas.close()
		elif hud.is_market_open():
			hud.close_market()
		get_viewport().set_input_as_handled()

func _toggle_atlas() -> void:
	news_panel.close()
	livelihood.close()
	equipment.close()
	hud.close_market()
	atlas.toggle()

func _toggle_equipment() -> void:
	news_panel.close()
	livelihood.close()
	hud.close_market()
	atlas.close()
	equipment.toggle()

func _equip(id: StringName) -> void:
	if combat.equip(id):
		_update_inventory()
	else:
		hud.notify("انتظر انتهاء حركة السلاح.")

func _bind_input() -> void:
	_add_action(&"move_left", [KEY_A, KEY_LEFT])
	_add_action(&"move_right", [KEY_D, KEY_RIGHT])
	_add_action(&"move_up", [KEY_W, KEY_UP])
	_add_action(&"move_down", [KEY_S, KEY_DOWN])
	_add_action(&"run", [KEY_SHIFT])
	_add_action(&"interact", [KEY_E])
	_add_action(&"attack", [KEY_SPACE])
	_add_action(&"atlas", [KEY_M, KEY_TAB])
	_add_action(&"diagnostics", [KEY_F3])
	_add_action(&"dismiss", [KEY_ESCAPE])
	_add_action(&"equipment", [KEY_I])
	_add_action(&"news", [KEY_N])
	_add_action(&"equip_sword", [KEY_1])
	_add_action(&"equip_axe", [KEY_2])
	_add_action(&"equip_bow", [KEY_3])

func _add_action(action: StringName, keys: Array) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	for key in keys:
		var binding := InputEventKey.new()
		binding.physical_keycode = key
		if not InputMap.action_has_event(action, binding):
			InputMap.action_add_event(action, binding)

func _region_activated(id: StringName) -> void:
	for resident in residents.values():
		if resident.definition.region == id:
			resident.bind(_actors)
	if id in [&"forest", &"hollow"]:
		combat.set_region_active(id, true)

func _region_deactivated(id: StringName) -> void:
	for resident in residents.values():
		if resident.definition.region == id:
			resident.unbind()
	if id in [&"forest", &"hollow"]:
		combat.set_region_active(id, false)

func _near(spot: Vector2) -> bool:
	return player.position.distance_squared_to(spot) <= REACH * REACH

func _interact() -> void:
	if hud.is_market_open():
		hud.close_market()
		return
	# The baker works beside the stall. At his bench, E must reach the job
	# rather than always selecting the overlapping market interaction radius.
	for profession in WORKERS:
		if player.position.distance_to(residents[WORKERS[profession]].definition.route[-1]) <= 18.0:
			_open_work(profession)
			return
	for village in MARKET_SPOTS:
		if _near(MARKET_SPOTS[village]):
			market_village = village
			_update_inventory()
			hud.open_market()
			return
	for profession in WORKERS:
		if _near(residents[WORKERS[profession]].definition.route[-1]):
			_open_work(profession)
			return
	for site in GATHER_SPOTS:
		if _near(site.position):
			_open_work({&"iron_ore": &"mine", &"wood": &"chop", &"grain": &"farm"}[site.resource])
			return
	combat.collect_loot()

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
			if not residents[MERCHANTS[market_village]].at_work:
				hud.notify("التاجر خارج البسطة. انتظر وصوله إلى السوق.")
			elif trade.buy(market_village, selected_resource):
				hud.notify("اشتريت قطعة من %s." % RESOURCE_NAMES[selected_resource])
			else:
				hud.notify("الرصيد أو المخزون غير كافٍ للشراء.")
		&"list":
			if trade.list_offer(market_village, selected_resource, clock.hours):
				hud.notify("حُجزت قطعة للعرض. يفحصها المشتري عند حضوره.")
			else:
				hud.notify("تحتاج إلى مخزون متاح وعرض جديد لهذه المادة.")
		&"cancel":
			if trade.cancel(market_village, selected_resource):
				hud.notify("أُلغي العرض وعادت المادة إلى حقيبتك.")
			else:
				hud.notify("لا يوجد عرض مفتوح لهذه المادة.")

func _update_inventory() -> void:
	if is_instance_valid(equipment):
		equipment.refresh()
	hud.show_weapon({&"sword": "سيف", &"axe": "فأس", &"bow": "قوس"}[combat.weapon_id])
	var local: Dictionary = trade.villages[market_village]
	var merchant: String = residents[MERCHANTS[market_village]].definition.title
	var buyer: String = residents[BUYERS[market_village]].definition.title
	hud.configure_market("سوق السنديان" if market_village == &"oak" else "سوق السنابل",
		RESOURCE_NAMES[selected_resource], merchant, buyer, null, selected_resource)
	hud.show_status(player.hp, player.max_hp, trade.player[&"copper"], trade.player[&"iron_ore"])
	hud.show_goods("خام %d   ·   قمح %d   ·   خشب %d" % [
		trade.player[&"iron_ore"], trade.player[&"grain"], trade.player[&"wood"]])
	hud.show_market(local.stock[selected_resource], trade.player[&"copper"],
		trade.player[selected_resource], local.offers.has(selected_resource),
		local.buyer_copper, local.buy[selected_resource], local.sell[selected_resource])
	_refresh_livelihood()

func _update_context() -> void:
	var region: Resource = stream.region_at(player.position)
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
	if region.id not in discovered:
		discovered.append(region.id)
	for place in region.places:
		if place.id not in discovered and player.position.distance_squared_to(place.position) < 92.0 * 92.0:
			discovered.append(place.id)
			hud.notify("اكتشفت %s." % place.name)
	var hint := ""
	for village in MARKET_SPOTS:
		if _near(MARKET_SPOTS[village]):
			hint = "E  ·  السوق   ·   N  أخبار" if residents[MERCHANTS[village]].at_work else "E  ·  السوق، التاجر في الطريق"
	for profession in WORKERS:
		if _near(residents[WORKERS[profession]].definition.route[-1]):
			var near_bench: bool = player.position.distance_to(residents[WORKERS[profession]].definition.route[-1]) <= 18.0
			if hint.is_empty() or near_bench:
				hint = "E  ·  %s — عمل أو إنتاج" % Livelihood.TITLES[profession]
	if hint.is_empty() and combat.has_loot_nearby():
		hint = "E  ·  جمع الغنيمة"
	if hint != _hint:
		_hint = hint
		hud.set_hint(hint)

func _return_to_village() -> void:
	news_panel.close()
	economy.cancel_player_work()
	livelihood.close()
	equipment.close()
	hud.close_market()
	atlas.close()
	stream.ensure_region(&"oak")
	player.position = SPAWN
	player.velocity = Vector2.ZERO
	player.reset_physics_interpolation()
	player.hp = player.max_hp
	hud.notify("أعادتك الإصابة إلى عين السنديان.")

func _open_work(profession: StringName) -> void:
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
	livelihood.open_site(profession, description)
	_refresh_livelihood()

func _begin_work(profession: StringName, own_inputs: bool) -> void:
	if not livelihood.is_open() or not WORKERS.has(profession) or not _near(residents[WORKERS[profession]].definition.route[-1]):
		return
	economy.set_player_presence(player.position)
	if economy.begin_player_work(profession, clock.hours, own_inputs):
		_player_was_working = true
		_refresh_livelihood("بدأ العمل. الابتعاد عن الموقع يلغي العمل ويعيد الحجز.")
	else:
		_refresh_livelihood("تعذّر البدء: عمل قائم، أو نقص في المواد أو ميزانية الأجر.")

func _cancel_work() -> void:
	if economy.cancel_player_work():
		_player_was_working = false
		_refresh_livelihood("أُلغي العمل وأُعيدت المواد والأموال المحجوزة.")

func _eat_bread() -> void:
	if trade.player.get(&"bread", 0) > 0 and economy.eat_player_bread():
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

func _world_explained() -> Dictionary:
	var result: Dictionary = economy.audited_totals()
	var reserve: Dictionary = combat.loot_reserve()
	for resource in reserve:
		result[resource] = result.get(resource, 0) + reserve[resource]
	return result

func world_audit() -> Dictionary:
	var current := _world_explained()
	return {"valid": current == _world_genesis and economy._owners_nonnegative(),
		"initial": _world_genesis.duplicate(), "explained": current}

func _modal_open() -> bool:
	return hud.is_market_open() or atlas.is_open() or equipment.is_open() or livelihood.is_open() or news_panel.is_open()

func _sync_caravan_views(_delta: float) -> void:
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
			var title := Label.new()
			title.text = model.title
			title.position = Vector2(-25, -45)
			title.size = Vector2(50, 12)
			title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			title.add_theme_font_override("font", hud._font)
			title.add_theme_font_size_override("font_size", 9)
			view.add_child(title)
			view.reset_physics_interpolation()
			_caravan_views[id] = view
		var actor: Actor = _caravan_views[id]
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
