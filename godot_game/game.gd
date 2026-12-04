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

const SPAWN := Vector2(306, 306)
const REACH := 34.0
const PEOPLE := ["salma", "adel", "hazem", "rashid", "layla", "faris", "suhail", "maryam"]
const RESOURCE_NAMES := {&"iron_ore": "خام الحديد", &"grain": "القمح", &"wood": "الخشب", &"gel": "هلام علاجي", &"hide": "جلود"}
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

	add_child(hud)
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
	if DisplayServer.get_name() != "headless":
		combat.warm_up()
	equipment = Equipment.new()
	add_child(equipment)
	equipment.configure(combat, trade)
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
	if not hud.is_market_open() and not atlas.is_open() and not equipment.is_open():
		direction = Input.get_vector(&"move_left", &"move_right", &"move_up", &"move_down")
		if Input.is_action_pressed(&"run"):
			speed = Actor.RUN
	player.drive(direction, speed, delta)
	if _interact_pending:
		_interact_pending = false
		if not atlas.is_open() and not equipment.is_open():
			_interact()
	if _attack_pending:
		_attack_pending = false
		if not hud.is_market_open() and not atlas.is_open() and not equipment.is_open():
			combat.attack(_attack_direction)
		_attack_direction = Vector2.ZERO

	for resident in residents.values():
		resident.advance(clock.hour, delta)
	if combat.tick(delta):
		_update_inventory()
	for village in BUYERS:
		var sold := trade.settle(village, clock.hours, residents[BUYERS[village]].at_work)
		for resource in sold:
			hud.notify("اشترى %s %s من عرضك." % [residents[BUYERS[village]].definition.title, RESOURCE_NAMES[resource]])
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
		if not hud.is_market_open() and not atlas.is_open() and not equipment.is_open():
			_attack_direction = (get_global_mouse_position() - player.position - Vector2(0, -12)).normalized()
			_attack_pending = true
		return
	if event.is_action_pressed(&"interact"):
		_interact_pending = true
	elif event.is_action_pressed(&"attack"):
		_attack_pending = true
	elif event.is_action_pressed(&"equipment"):
		_toggle_equipment()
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
		if equipment.is_open():
			equipment.close()
		elif atlas.is_open():
			atlas.close()
		elif hud.is_market_open():
			hud.close_market()
		get_viewport().set_input_as_handled()

func _toggle_atlas() -> void:
	equipment.close()
	hud.close_market()
	atlas.toggle()

func _toggle_equipment() -> void:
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
	for village in MARKET_SPOTS:
		if _near(MARKET_SPOTS[village]):
			market_village = village
			_update_inventory()
			hud.open_market()
			return
	for site in GATHER_SPOTS:
		if _near(site.position):
			if trade.gather(site.resource):
				hud.notify("جمعت قطعة من %s." % RESOURCE_NAMES[site.resource])
			else:
				hud.notify("نفد المخزون المتاح في هذا الموقع.")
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
			hint = "E  ·  السوق" if residents[MERCHANTS[village]].at_work else "E  ·  السوق، التاجر في الطريق"
	for site in GATHER_SPOTS:
		if _near(site.position):
			hint = "E  ·  جمع %s" % RESOURCE_NAMES[site.resource] if trade.sources[site.resource] > 0 else "نفد المخزون المتاح"
	if hint.is_empty() and combat.has_loot_nearby():
		hint = "E  ·  جمع الغنيمة"
	if hint != _hint:
		_hint = hint
		hud.set_hint(hint)

func _return_to_village() -> void:
	equipment.close()
	hud.close_market()
	atlas.close()
	stream.ensure_region(&"oak")
	player.position = SPAWN
	player.velocity = Vector2.ZERO
	player.reset_physics_interpolation()
	player.hp = player.max_hp
	hud.notify("أعادتك الإصابة إلى عين السنديان.")
