extends Node2D

const Actor = preload("res://actor.gd")
const Resident = preload("res://resident.gd")
const WorldClock = preload("res://world_clock.gd")
const Market = preload("res://market.gd")
const Hud = preload("res://hud.gd")
const Terrain = preload("res://world.gd")
const Probe = preload("res://probe.gd")

const SPAWN := Vector2(306, 306)
const MARKET_SITE := Vector2(354, 266)
const MINE_SITE := Vector2(585, 224)
const WOLF_SITE := Vector2(1080, 305)
const REGION_EDGE := Terrain.AREA.position.x + Terrain.AREA.size.x * 0.5
const REACH := 34.0
const PLAYER_STRIKE_RANGE := 39.0
const WOLF_STRIKE_RANGE := 23.0

var clock := WorldClock.new()
var market := Market.new()
var hud := Hud.new()
var probe := Probe.new()
var player: Actor
var wolf: Actor
var salma: Resident
var adel: Resident
var miner: Resident
var _light := CanvasModulate.new()
var _interact_pending := false
var _attack_pending := false
var _attack_cooldown := 0.0
var _wolf_cooldown := 0.0
var _status_elapsed := 0.0
var _perf_visible := false
var _hint := ""
var _place := ""
var _day := 0
var _minute := ""

func _ready() -> void:
	_bind_input()
	add_child(Terrain.new())
	add_child(_light)
	add_child(clock)
	var actors := Node2D.new()
	actors.y_sort_enabled = true
	add_child(actors)

	player = _add_actor(actors, &"player", SPAWN, Color("#516d8b"), Color("#9fc0c1"))
	player.max_hp = 8
	player.hp = player.max_hp
	wolf = _add_actor(actors, &"wolf", WOLF_SITE, Color.WHITE, Color.WHITE)
	wolf.max_hp = 6
	wolf.hp = wolf.max_hp
	salma = _add_resident(actors, &"salma", Color("#577c52"), Color("#aeb875"),
		PackedVector2Array([Vector2(180, 350), Vector2(236, 348),
			Vector2(264, 306), Vector2(354, 306), Vector2(354, 274)]), 7.3, 18.0)
	adel = _add_resident(actors, &"adel", Color("#a5664a"), Color("#d9a982"),
		PackedVector2Array([Vector2(264, 350), Vector2(302, 324),
			Vector2(385, 306), Vector2(385, 274)]), 8.7, 17.0)
	miner = _add_resident(actors, &"miner", Color("#796483"), Color("#c2a5aa"),
		PackedVector2Array([Vector2(460, 353), Vector2(495, 306),
			Vector2(585, 306), Vector2(585, 232)]), 7.9, 16.0)

	var camera := Camera2D.new()
	camera.limit_left = 0
	camera.limit_top = 0
	camera.limit_right = int(Terrain.AREA.end.x)
	camera.limit_bottom = int(Terrain.AREA.end.y)
	camera.process_callback = Camera2D.CAMERA2D_PROCESS_PHYSICS
	player.add_child(camera)

	add_child(hud)
	hud.market_action.connect(_market_action)
	market.changed.connect(_update_inventory)
	_update_inventory()
	_update_context()
	add_child(probe)
	probe.configure(self, OS.get_cmdline_user_args())

func _physics_process(delta: float) -> void:
	var trading := hud.is_market_open()
	var direction := Vector2.ZERO
	var speed := Actor.WALK
	if not trading:
		direction = Input.get_vector(&"move_left", &"move_right", &"move_up", &"move_down")
		if Input.is_action_pressed(&"run"):
			speed = Actor.RUN
	player.drive(direction, speed, delta)
	_attack_cooldown = maxf(0.0, _attack_cooldown - delta)
	_wolf_cooldown = maxf(0.0, _wolf_cooldown - delta)

	if _interact_pending:
		_interact_pending = false
		_interact()
	if _attack_pending:
		_attack_pending = false
		if not hud.is_market_open():
			_player_attack()

	salma.advance(clock.hour, delta)
	adel.advance(clock.hour, delta)
	miner.advance(clock.hour, delta)
	_update_wolf(delta)
	if market.settle(clock.hours, adel.at_work):
		hud.notify("اشترى عادل خامًا من عرضك. وصلتك %d نحاس." % Market.OFFER_PRICE)
	_update_context()

func _process(delta: float) -> void:
	_light.color = clock.daylight()
	_status_elapsed += delta
	if _perf_visible and _status_elapsed >= 0.5:
		_status_elapsed = 0.0
		hud.show_performance(probe.performance_text())

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"interact"):
		_interact_pending = true
	elif event.is_action_pressed(&"attack"):
		_attack_pending = true
	elif event.is_action_pressed(&"diagnostics"):
		_perf_visible = not _perf_visible
		_status_elapsed = 0.5
		if not _perf_visible:
			hud.show_performance("")

func _input(event: InputEvent) -> void:
	if hud.is_market_open() and event.is_action_pressed(&"dismiss"):
		hud.close_market()
		get_viewport().set_input_as_handled()

func _bind_input() -> void:
	_add_action(&"move_left", [KEY_A, KEY_LEFT])
	_add_action(&"move_right", [KEY_D, KEY_RIGHT])
	_add_action(&"move_up", [KEY_W, KEY_UP])
	_add_action(&"move_down", [KEY_S, KEY_DOWN])
	_add_action(&"run", [KEY_SHIFT])
	_add_action(&"interact", [KEY_E])
	_add_action(&"attack", [KEY_SPACE])
	_add_action(&"diagnostics", [KEY_F3])
	_add_action(&"dismiss", [KEY_ESCAPE])

func _add_action(action: StringName, keys: Array) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	for key in keys:
		var binding := InputEventKey.new()
		binding.physical_keycode = key
		if not InputMap.action_has_event(action, binding):
			InputMap.action_add_event(action, binding)

func _add_actor(parent: Node2D, role: StringName, spot: Vector2, color: Color, trim: Color) -> Actor:
	var actor := Actor.new()
	actor.role = role
	actor.position = spot
	actor.tint = color
	actor.light = trim
	parent.add_child(actor)
	return actor

func _add_resident(parent: Node2D, role: StringName, color: Color, trim: Color,
		route: PackedVector2Array, shift_start: float, shift_end: float) -> Resident:
	var resident := Resident.new()
	resident.actor = _add_actor(parent, role, route[0], color, trim)
	resident.route = route
	resident.start_hour = shift_start
	resident.end_hour = shift_end
	add_child(resident)
	return resident

func _near(spot: Vector2) -> bool:
	return player.position.distance_squared_to(spot) <= REACH * REACH

func _interact() -> void:
	if hud.is_market_open():
		hud.close_market()
	elif _near(MARKET_SITE):
		hud.open_market()
	elif _near(MINE_SITE):
		if market.mine():
			hud.notify("استخرجت خام حديد من العرق.")
		else:
			hud.notify("نفد خام الحديد من هذا العرق.")

func _market_action(action: StringName) -> void:
	if action == &"close":
		hud.close_market()
		return
	if not hud.is_market_open() or not _near(MARKET_SITE):
		return
	match action:
		&"buy":
			if not salma.at_work:
				hud.notify("سلمى خارج البسطة. تبيع عندما تصل إلى السوق.")
			elif market.buy():
				hud.notify("اشتريت خام حديد من سلمى.")
			else:
				hud.notify("الرصيد أو المخزون غير كافٍ للشراء.")
		&"list":
			if market.list(clock.hours):
				hud.notify("حُجزت قطعة الخام للعرض. يفحصها عادل عند حضوره.")
			else:
				hud.notify("تحتاج إلى خام متاح، ويمكن فتح عرض واحد.")
		&"cancel":
			if market.cancel():
				hud.notify("أُلغي العرض وعاد الخام إلى حقيبتك.")
			else:
				hud.notify("لا يوجد عرض مفتوح للإلغاء.")

func _update_inventory() -> void:
	hud.show_status(player.hp, player.max_hp, market.copper, market.ore)
	hud.show_market(market.merchant_ore, market.copper, market.ore, market.has_offer,
		market.buyer_copper, Market.BUY_PRICE, Market.OFFER_PRICE)

func _update_context() -> void:
	var place := "البرية" if player.position.x >= REGION_EDGE else "قرية كارلوس"
	var minute := clock.display_time()
	if place != _place or clock.day != _day or minute != _minute:
		_place = place
		_day = clock.day
		_minute = minute
		hud.show_place(_place, _day, _minute)
	var hint := ""
	if _near(MARKET_SITE):
		hint = "E  ·  سوق سلمى" if salma.at_work else "E  ·  السوق، سلمى خارج البسطة"
	elif _near(MINE_SITE):
		hint = "E  ·  استخرج خام الحديد" if market.vein_ore > 0 else "نفد عرق الحديد"
	elif player.position.x >= REGION_EDGE and wolf.hp > 0:
		hint = "ذئب البرية  ·  Space للهجوم"
	if hint != _hint:
		_hint = hint
		hud.set_hint(hint)

func _player_attack() -> void:
	if _attack_cooldown > 0.0:
		return
	_attack_cooldown = 0.32
	player.strike()
	if wolf.hp == 0:
		return
	var offset := wolf.position - player.position
	if offset.length_squared() > PLAYER_STRIKE_RANGE * PLAYER_STRIKE_RANGE:
		return
	if player.facing.dot(offset.normalized()) < 0.15 or _has_wall(player.position, wolf.position):
		return
	wolf.hurt(2)
	if wolf.hp == 0:
		wolf.collision_layer = 0
		wolf.drive(Vector2.ZERO, 0.0, 0.0)
		hud.notify("سقط ذئب البرية.")

func _update_wolf(delta: float) -> void:
	if wolf.hp == 0:
		wolf.drive(Vector2.ZERO, 0.0, delta)
		return
	var offset := player.position - wolf.position
	var chasing := player.position.x >= REGION_EDGE and offset.length_squared() < 116.0 * 116.0
	chasing = chasing and player.position.distance_squared_to(wolf.home) < 155.0 * 155.0
	var direction := Vector2.ZERO
	if chasing:
		var blocked := _has_wall(wolf.position, player.position)
		if offset.length_squared() > WOLF_STRIKE_RANGE * WOLF_STRIKE_RANGE or blocked:
			direction = offset.normalized()
		else:
			wolf.facing = offset.normalized()
			if _wolf_cooldown <= 0.0:
				_wolf_cooldown = 0.95
				wolf.strike()
				player.hurt(1)
				if player.hp == 0:
					_return_to_village()
				_update_inventory()
	else:
		var to_home := wolf.home - wolf.position
		if to_home.length_squared() > 1.0:
			direction = to_home.normalized()
	wolf.drive(direction, 60.0, delta)

func _return_to_village() -> void:
	player.position = SPAWN
	player.velocity = Vector2.ZERO
	player.reset_physics_interpolation()
	player.hp = player.max_hp
	hud.notify("أعادتك الإصابة إلى القرية.")

func _has_wall(from: Vector2, to: Vector2) -> bool:
	var query := PhysicsRayQueryParameters2D.create(from, to, 1)
	return not get_world_2d().direct_space_state.intersect_ray(query).is_empty()
