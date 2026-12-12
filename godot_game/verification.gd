extends Node

const Economy = preload("res://market.gd")
const SwordCombo = preload("res://sword_combo.gd")
const Resources = preload("res://combat_resources.gd")
var _game: Node
var _errors: Array[String] = []
var _initial_totals: Dictionary

func run(game: Node) -> void:
	_game = game
	_initial_totals = _world_totals()
	_game.economy.people[&"hazem"].copper -= 7
	_game.economy.sites[&"mine"].copper += 7
	_expect(not _game.world_audit().valid, "world audit hid a negative personal wallet behind balanced global cash")
	_game.economy.people[&"hazem"].copper += 7
	_game.economy.sites[&"mine"].copper -= 7
	_expect(ProjectSettings.get_setting("application/config/use_custom_user_dir", false)
		and ProjectSettings.get_setting("application/config/custom_user_dir_name", "") == "CarlosRPG-ART03-Terrain-Review",
		"player data directory is not configured independently")
	_economy()
	await _movement()
	await _oak_trade_and_gather()
	await _atlas()
	await _atlas_list_bounds()
	await _compact_interface()
	await _equipment_and_mouse()
	await _region_journey()
	await _return_and_routines()
	_expect(_game.stream.max_loaded <= 3, "loaded the entire region graph")
	_expect(_world_totals() == _initial_totals and _game.world_audit().valid, "world production, consumption, loot and trade conservation")
	if _errors.is_empty():
		print("CARLOS_VERIFY PASS: movement, clock, 8 routines, finite trade, aimed input, equipment, loot, bridges, 4 regions, atlas, combat, round trip")
	else:
		printerr("CARLOS_VERIFY FAIL: ", _errors)
	get_tree().quit(0 if _errors.is_empty() else 1)

func _world_totals() -> Dictionary:
	return _game._world_explained()

func _compact_interface() -> void:
	var hud = _game.hud
	await _ticks(2)
	_expect(hud._chrome.visible and hud._dock_buttons.size() == 8, "compact HUD dock missing")
	for id in [&"equipment", &"atlas", &"guild", &"news", &"session", &"progression", &"mount", &"help"]:
		_expect(hud._dock_buttons.has(id), "compact HUD action missing: %s" % id)
	var occupied := 0.0
	var panels: Array[Rect2]=[]
	for child in hud._chrome.get_children():
		if child is Control and child.visible and child != hud._hint_card and child != hud._performance_card:
			var rect: Rect2=child.get_global_rect()
			occupied += rect.get_area()
			_expect(Rect2(0, 0, 640, 360).encloses(rect), "HUD control escaped viewport")
			for other in panels:
				_expect(not rect.intersects(other), "persistent HUD panels overlap")
			panels.append(rect)
	# Owner chose readable HUD at the original 08D5 sizes, not shrinking
	# it to meet a pre-resource 10% budget. Keep actual layout checks.
	# 41,439px / 230,400px = 17.99%; 20% is a provisional regression ceiling.
	print("CARLOS_VERIFY_HUD occupied=",occupied," ratio=",occupied/(640.0*360.0))
	_expect(occupied < 0.20 * 640.0 * 360.0, "persistent HUD occupies too much of the playfield")
	var indicators: Dictionary={"health":hud._health,"xp":hud._experience,"stamina":hud._stamina_bar,"mana":hud._mana_bar,"stamina_text":hud._stamina_number,"mana_text":hud._mana_number,"guard_text":hud._guard_label,"dodge_text":hud._dodge_label}
	# Keep the original timer checks when that presentation is selected.
	# In the approved default the actual world-space meter replaces it.
	if _game.combat.momentum.enabled:
		var gauge: Node2D=_game._momentum_view
		var gauge_screen:=gauge.get_global_transform_with_canvas().origin
		_expect(not hud._special_card.visible and gauge.is_visible_in_tree() and gauge.show_gauge,"approved momentum must replace timer HUD")
		_expect(gauge.get_parent()==_game.player and gauge.position.y<0.0 and get_viewport().get_visible_rect().has_point(gauge_screen),"momentum meter must be attached above the visible player")
		_expect(gauge.displayed_points==_game.combat.momentum.points and gauge.fill_width()==floori(float(gauge.displayed_points)*18.0/100.0),"momentum display must match the actual resource")
	else:
		indicators.focus_text=hud._special_label
		indicators.focus=hud._special_bar
	for id in indicators:
		var control: Control=indicators[id]
		_expect(control.is_visible_in_tree() and control.get_parent().get_global_rect().encloses(control.get_global_rect()), "combat HUD indicator missing or clipped: %s %s parent=%s" %[id,control.get_global_rect(),control.get_parent().get_global_rect()])
	for pair in [[hud._health,hud._experience],[hud._stamina_number,hud._stamina_bar],[hud._mana_number,hud._mana_bar],[hud._special_label,hud._special_bar]]:
		_expect(not pair[0].get_global_rect().intersects(pair[1].get_global_rect()), "HUD indicator overlaps its neighboring bar/label")
	_expect(ProjectSettings.get_setting("display/window/size/mode")==3 and InputMap.has_action(&"toggle_fullscreen"),"fullscreen preference or toggle missing")
	_expect(hud._stamina_bar.size.x>=150.0 and hud._mana_bar.size.x>=150.0,"resource bars too narrow")
	_expect(hud._stamina_bar.value==_game.combat.resources.state.stamina and hud._mana_bar.value==_game.combat.resources.state.mana,"resource HUD does not match model")
	hud._dock_buttons[&"mount"].pressed.emit()
	await _ticks(2)
	_expect(_game.mount_panel.is_open() and not hud._chrome.visible, "horse icon failed to open transport")
	await _tap(KEY_ESCAPE)
	await _ticks(2)
	_expect(not _game.mount_panel.is_open() and hud._chrome.visible, "closing transport did not restore HUD")
	hud._dock_buttons[&"help"].pressed.emit()
	_expect(hud._help_card.visible, "control help not available")
	await _tap(KEY_ESCAPE)
	_expect(not hud._help_card.visible and not _game.session_menu.is_open(), "help Escape opened session menu")
	hud._dock_buttons[&"atlas"].pressed.emit()
	await _ticks(2)
	_expect(_game.atlas.is_open() and not hud._chrome.visible, "map did not hide gameplay chrome")
	await _tap(KEY_ESCAPE)
	await _ticks(2)
	_expect(hud._chrome.visible and not _game.atlas.is_open(), "closing map did not restore compact HUD")
	hud._dock_buttons[&"equipment"].pressed.emit()
	await _ticks(2)
	_expect(_game.equipment.is_open() and not hud._chrome.visible, "equipment icon failed to open a single window")
	await _tap(KEY_ESCAPE)
	await _ticks(2)
	_expect(hud._chrome.visible and not _game.equipment.is_open(), "closing bag did not restore HUD")
	hud._dock_buttons[&"progression"].pressed.emit()
	await _ticks(2)
	_expect(_game.progression_panel.is_open() and not hud._chrome.visible, "progression icon failed to open a single window")
	var point: Vector2 = _game.player.position
	await _hold(&"move_left", 4)
	_expect(_game.player.position.is_equal_approx(point), "progression modal leaked movement")
	await _tap(KEY_ESCAPE)
	await _ticks(2)
	_expect(hud._chrome.visible and not _game.progression_panel.is_open(), "closing progression did not restore HUD")
	await _tap(KEY_C)
	_expect(_game.progression_panel.is_open(), "C failed to open progression")
	await _tap(KEY_ESCAPE)

func _equipment_and_mouse() -> void:
	await _go(Vector2(585, 306))
	await _go(Vector2(354, 306))
	await _go(Vector2(354, 274))
	_expect(_game.armory.buy(&"oak_axe", &"oak"), "real axe purchase before equipping")
	await _tap(KEY_I)
	_expect(_game.equipment.is_open(), "I failed to open equipment")
	var point: Vector2 = _game.player.position
	await _hold(&"move_left", 4)
	_expect(_game.player.position.is_equal_approx(point), "equipment modal leaked movement")
	_game.equipment.select_item(&"oak_axe")
	_game.equipment._equip_button.pressed.emit()
	_expect(_game.combat.weapon_id == &"axe", "equipment button did not equip axe")
	# The existing route has earned13 copper. Resell the tested axe for3
	# before buying the8-copper bow; keep both the price and cash conservation.
	_game.equipment._sell_button.pressed.emit()
	_expect(_game.armory.state.owners[&"oak_axe"] == &"oak" and _game.armory.buy(&"oak_bow", &"oak"), "funded axe resale/bow purchase")
	await _tap(KEY_ESCAPE)
	_expect(not _game.equipment.is_open(), "equipment Escape close")
	await _tap(KEY_3)
	_expect(_game.combat.weapon_id == &"bow", "weapon shortcut 3")
	var motion := InputEventMouseMotion.new()
	motion.position = _game.player.get_global_transform_with_canvas().origin + Vector2(120, -12)
	motion.global_position = motion.position
	Input.parse_input_event(motion)
	Input.flush_buffered_events()
	var mouse := InputEventMouseButton.new()
	mouse.button_index = MOUSE_BUTTON_LEFT
	mouse.position = motion.position
	mouse.global_position = motion.position
	mouse.pressed = true
	Input.parse_input_event(mouse)
	Input.flush_buffered_events()
	_expect(_game._attack_pending and _game._attack_direction.x > 0.8, "left mouse pointer aim routing")
	await _ticks(2)
	_expect(not _game.combat.equip(&"sword"), "weapon switch reset a pending bow shot")
	mouse = InputEventMouseButton.new()
	mouse.button_index = MOUSE_BUTTON_LEFT
	Input.parse_input_event(mouse)
	Input.flush_buffered_events()
	await _ticks(50)
	await _tap(KEY_1)
	_expect(_game.combat.weapon_id == &"sword", "weapon shortcut 1")
	_expect(_game.armory.sell(&"oak_bow", &"oak"), "bow resale after recovery")
	_game.combat.attack(Vector2.RIGHT)
	var initial_pose: Dictionary=_game.player.combat_pose()
	_game.player.facing = Vector2.UP
	_expect(_game.combat.sword_combo.active() and _game.combat.sword_combo.state.aim==Vector2.RIGHT
		and initial_pose.action==&"sword_combo_1" and _game.player.combat_pose()==initial_pose, "moving facing rotated the aimed sword pose")
	# Exercise movement during contact; compare the actual body/weapon pose
	# with the same locked direction and authoritative elapsed clock.
	await _hold(&"move_down",5)
	var combo= _game.combat.sword_combo
	_expect(combo.active() and combo.state.aim==Vector2.RIGHT and combo.state.elapsed>=SwordCombo.contact_time(combo.state.move,combo.state.period)
		and _game.player.combat_pose()==SwordCombo.sample_pose(combo.state.move,Vector2.RIGHT,combo.progress()), "moving facing rotated the committed sword hit")
	await _ticks(15)

func _fight_nearby() -> void:
	for threat in _game.combat.threats:
		if is_instance_valid(threat.actor) and threat.actor.hp > 0 and _game.player.position.distance_to(threat.actor.position) < 39.0:
			_game.combat.attack((threat.actor.position - _game.player.position).normalized())
	if _game.combat.has_loot_nearby():
		_game._interact()
	if _game.player.hp <= _game.player.max_hp - 2:
		_game.trade.use_gel(_game.player)

func _movement() -> void:
	await _ticks(2)
	_expect(_game.stream.loaded.keys() == [&"oak"], "startup eagerly loaded remote regions")
	_expect(_game.residents.size() == 8, "resident roster")
	var names: Array = []
	for resident in _game.residents.values():
		_expect(resident.definition.title not in names, "duplicate resident name")
		names.append(resident.definition.title)
	_expect(not is_instance_valid(_game.residents[&"layla"].actor), "distant actor loaded at startup")
	var point: Vector2 = _game.player.position
	var before: float = _game.clock.hours
	await _ticks(60)
	var idle_hour: float = _game.clock.hours - before
	_expect(_game.player.position.is_equal_approx(point), "idle movement")
	await _hold(&"move_right", 15)
	var walk_distance: float = _game.player.position.x - point.x
	point = _game.player.position
	before = _game.clock.hours
	Input.action_press(&"run")
	await _hold(&"move_right", 22)
	Input.action_release(&"run")
	var run_distance: float = _game.player.position.x - point.x
	var run_hour: float = _game.clock.hours - before
	_expect(absf(walk_distance / 15.0 - 1.8) < 0.3, "walk speed regression")
	_expect(absf(run_distance / 22.0 - 3.0) < 0.3, "run speed regression")
	_expect(absf(run_hour / 22.0 - idle_hour / 60.0) < 0.002, "clock coupled to movement")
	point = _game.player.position
	await _ticks(1)
	_expect(_game.player.position.is_equal_approx(point) and _game.player.velocity.is_zero_approx(), "release did not stop")
	await _ticks(10)
	_expect(_game.player.position.is_equal_approx(point), "drift after release")
	Input.action_press(&"run")
	await _hold(&"move_left", 170)
	Input.action_release(&"run")
	var edge: float = _game.player.position.x
	_expect(edge >= 14.8 and edge <= 15.5, "outer boundary collision at %.2f" % edge)
	await _go(Vector2(354, 306))
	await _go(Vector2(354, 272))
	await _hold(&"move_up", 30)
	_expect(_game.player.position.y >= 261.8, "market collision")

func _oak_trade_and_gather() -> void:
	_expect(_game.residents[&"salma"].at_work, "Salma did not walk to market")
	await _tap(KEY_E)
	_expect(_game.hud.is_market_open(), "E failed to open market")
	var point: Vector2 = _game.player.position
	await _hold(&"move_right", 6)
	_expect(_game.player.position.is_equal_approx(point), "market modal leaked movement")
	var wallet: int = _game.trade.player[&"copper"]
	var price: int = _game.trade.villages[&"oak"].buy[&"iron_ore"]
	_game.hud.market_action.emit(&"buy")
	_expect(_game.trade.player[&"iron_ore"] == 1 and _game.trade.player[&"copper"] == wallet - price, "purchase transfer")
	_game.hud.market_action.emit(&"list")
	_game.hud.market_action.emit(&"list")
	_expect(_game.trade.player[&"iron_ore"] == 0, "escrow duplicated ore")
	_game.hud.market_action.emit(&"cancel")
	_game.hud.market_action.emit(&"cancel")
	_expect(_game.trade.player[&"iron_ore"] == 1, "cancel duplicated/lost ore")
	_game.hud.market_action.emit(&"list")
	await _tap(KEY_ESCAPE)
	_expect(not _game.hud.is_market_open(), "Escape failed to close market")
	await _wait_until(func() -> bool: return not _game.trade.villages[&"oak"].offers.has(&"iron_ore"), 2400)
	_expect(_game.trade.player[&"copper"] > wallet - price and _game.trade.villages[&"oak"].bought[&"iron_ore"] >= 1,
		"buyer transfer at market")
	wallet = _game.trade.player[&"copper"]
	_game.hud.market_action.emit(&"buy")
	_expect(_game.trade.player[&"copper"] == wallet, "accepted action outside market panel")
	await _news_checks()
	await _go(Vector2(354, 306))
	await _go(Vector2(585, 306))
	await _go(Vector2(585, 235))
	await _produce(&"mine", &"iron_ore", 2)
	await _tap(KEY_N)
	_expect(not _game.news_panel.is_open(), "remote local-news access accepted")

func _news_checks() -> void:
	var rows: Array = _game.news.rows(&"oak")
	_expect(not rows.is_empty(), "real local trade did not publish news")
	var kinds: Array = rows.map(func(row: Dictionary): return row.kind)
	_expect(&"player_buy" in kinds and &"player_sell" in kinds, "player purchases/sales missing from public local news")
	var old_size := rows.size()
	_game.news.accept_fact({"sequence": 999999, "village": &"oak", "kind": &"meal", "hour": _game.clock.hours,
		"details": {"worker": &"hazem", "quantity": 1}})
	_expect(_game.news.rows(&"oak").size() == old_size, "private needs leaked into local news")
	_game.news.accept_fact({"village": &"missing", "kind": &"caravan_buy", "details": {}})
	_expect(_game.news.rows(&"missing").is_empty(), "unknown-village news accepted")
	await _tap(KEY_N)
	_expect(_game.news_panel.is_open(), "N failed to open local news near market")
	var point: Vector2 = _game.player.position
	var hour: float = _game.clock.hours
	await _hold(&"move_right", 6)
	_expect(_game.player.position.is_equal_approx(point) and _game.clock.hours > hour, "news modal movement/world clock")
	_expect(Rect2(Vector2.ZERO, Vector2(640, 360)).encloses(_game.news_panel._records.get_parent().get_global_rect()), "news scroll escaped viewport")
	await _tap(KEY_ESCAPE)
	_expect(not _game.news_panel.is_open(), "news Escape close")

func _produce(profession: StringName, resource: StringName, amount: int) -> void:
	var before: int = _game.trade.player[resource]
	await _tap(KEY_E)
	_expect(_game.livelihood.is_open(), "worksite E did not open profession")
	_game.livelihood.work_requested.emit(profession, true)
	_expect(not _game.economy.player_job.is_empty() and _game.trade.player[resource] == before,
		"production must require real work duration")
	_game.livelihood.work_requested.emit(profession, true)
	await _wait_until(func() -> bool: return _game.economy.player_job.is_empty(), 2700)
	_expect(_game.trade.player[resource] == before + amount, "recipe output missing/duplicated")
	await _tap(KEY_ESCAPE)

func _atlas() -> void:
	await _tap(KEY_M)
	_expect(_game.atlas.is_open(), "M failed to open atlas")
	_expect(&"oak_market" in _game.discovered and &"iron_mine" in _game.discovered, "local discovery")
	_expect(&"willow_market" not in _game.discovered and &"spring" not in _game.discovered, "remote discovery leak")
	var point: Vector2 = _game.player.position
	await _hold(&"move_left", 4)
	_expect(_game.player.position.is_equal_approx(point), "atlas leaked movement")
	await _tap(KEY_ESCAPE)
	_expect(not _game.atlas.is_open(), "atlas close")

func _atlas_list_bounds() -> void:
	var atlas = preload("res://atlas.tscn").instantiate()
	add_child(atlas)
	var places: Array = []
	var known: Array[StringName] = [&"oak"]
	for index in range(40):
		var id := StringName("test_place_%d" % index)
		places.append({"id": id, "name": "موقع مكتشف %d" % index, "position": Vector2(50 + index, 306), "description": "وصف الموقع"})
		known.append(id)
	atlas.configure(_game.stream.atlas_regions(), places)
	atlas.update_player(_game.player.position, known)
	atlas.toggle()
	atlas._picker.select(39)
	atlas._picker.ensure_current_is_visible()
	await _ticks(2)
	_expect(atlas._picker.item_count == 40 and atlas._picker.clip_contents, "atlas list must clip long discovery lists")
	_expect(Rect2(Vector2.ZERO, Vector2(640, 360)).encloses(atlas._picker.get_global_rect()), "discovery list escaped atlas viewport")
	_expect(atlas._picker.get_v_scroll_bar().max_value > atlas._picker.size.y, "long discovery list lacks scrolling")
	var scale: Vector2 = atlas._map._scale()
	_expect(is_equal_approx(scale.x, scale.y), "atlas distorts the real 2D geography")
	atlas.close()
	atlas.queue_free()

func _region_journey() -> void:
	await _go(Vector2(585, 306))
	await _go(Vector2(1800, 306), true)
	_expect(_game.current_region == &"forest" and _game.stream.loaded.has(&"forest"), "forest entry")
	await _go(Vector2(2400, 306), true)
	_expect(&"bridge" in _game.discovered, "bridge was not discovered by walking")
	_expect(not _game.stream.loaded.has(&"oak"), "western scene not unloaded")
	_expect(not is_instance_valid(_game.residents[&"salma"].actor), "western resident actor not unloaded")
	var wolf: CharacterBody2D = _game.combat.threats[0].actor
	_expect(_game.player.position.distance_to(wolf.position)>_game.combat.weapon_profile(&"sword").range, "out-of-range fixture not outside reach")
	var energy: float=_game.combat.resources.state.stamina
	await _tap(KEY_SPACE)
	_expect(wolf.hp==6 and _game.combat.sword_combo.active() and _game.player.combat_pose().action==&"sword_combo_1"
		and is_equal_approx(_game.combat.resources.state.stamina,energy-Resources.ATTACK_COST), "out-of-range strike or preparation")
	await _ticks(21)
	_expect(wolf.hp==6 and not _game.combat.sword_combo.active() and _game.player.combat_pose().action==&"idle", "out-of-range contact dealt damage or animation did not settle")
	Input.action_press(&"move_right")
	await _wait_until(func() -> bool: return _game.player.position.distance_to(wolf.position) < 33.0, 110)
	Input.action_release(&"move_right")
	for hit in range(3):
		await _tap(KEY_SPACE)
		await _ticks(20)
	_expect(wolf.hp == 0 and wolf.collision_layer == 0, "live road combat")
	_expect(_game.player.hp < _game.player.max_hp, "wolf did not retaliate")
	var hide_before: int = _game.trade.player[&"hide"]
	await _tap(KEY_E)
	_expect(_game.trade.player[&"hide"] == hide_before + 1, "E did not collect live combat loot")
	await _tap(KEY_E)
	_expect(_game.trade.player[&"hide"] == hide_before + 1, "repeated E duplicated loot")
	await _go(Vector2(2666, 306))
	await _go(Vector2(2666, 195))
	_expect(&"spring" in _game.discovered, "spring trail discovery")
	await _go(Vector2(2666, 306))
	await _go(Vector2(2436, 306), true)
	await _go(Vector2(2436, -270), true)
	await _go(Vector2(1890, -270), true)
	await _go(Vector2(1890, -302))
	_expect(_game.current_region == &"willow" and &"willow_market" in _game.discovered, "second village")
	_expect(_game.residents[&"layla"].at_work and _game.residents[&"faris"].at_work, "offscreen daily routines did not continue")
	await _tap(KEY_E)
	_game.hud.resource_requested.emit(&"grain")
	var wallet: int = _game.trade.player[&"copper"]
	var grain_before: int = _game.trade.player[&"grain"]
	var price: int = _game.trade.villages[&"willow"].buy[&"grain"]
	var grain_stock: int = _game.trade.villages[&"willow"].stock[&"grain"]
	_game.hud.market_action.emit(&"buy")
	# Earlier autonomous purchases may exhaust this finite market. Never refill
	# it or require an impossible trade merely to keep the verification journey.
	if grain_stock > 0:
		_expect(_game.trade.player[&"grain"] == grain_before + 1 and _game.trade.player[&"copper"] == wallet - price, "funded willow grain purchase")
	else:
		_expect(_game.trade.player[&"grain"] == grain_before and _game.trade.player[&"copper"] == wallet
			and _game.trade.last_error == &"stock", "depleted willow market changed player assets")
	_game.hud.resource_requested.emit(&"iron_ore")
	_game.hud.market_action.emit(&"list")
	await _wait_until(func() -> bool: return not _game.trade.villages[&"willow"].offers.has(&"iron_ore"), 1800)
	_expect(_game.trade.villages[&"willow"].bought[&"iron_ore"] >= 1 and _game.trade.player[&"copper"] > wallet - price,
		"inter-village iron sale")
	await _tap(KEY_ESCAPE)
	await _go(Vector2(1890, -270))
	await _go(Vector2(2121, -270))
	await _go(Vector2(2121, -341))
	await _produce(&"chop", &"wood", 2)
	await _go(Vector2(2121, -270))
	await _go(Vector2(2436, -270))
	await _go(Vector2(2436, -186))
	await _produce(&"farm", &"grain", 4)
	await _go(Vector2(2436, -270))
	await _go(Vector2(2861, -270), true)
	await _go(Vector2(2861, -51))
	_expect(&"canal_bridge" in _game.discovered, "irrigation bridge discovery")
	await _go(Vector2(2861, -270))

func _return_and_routines() -> void:
	await _walk(Vector2(2436, -270), true)
	await _walk(Vector2(2436, 306), true)
	await _walk(Vector2(2036, 306), true)
	await _walk(Vector2(2036, 684), true)
	await _walk(Vector2(1990, 740), true)
	await _walk(Vector2(2074, 808), true)
	await _walk(Vector2(2150, 876), true)
	await _walk(Vector2(2312, 908), true)
	await _walk(Vector2(2466, 882), true)
	await _walk(Vector2(2656, 882), true)
	await _tap(KEY_E)
	if _game.current_region != &"rock_cave": await _tap(KEY_E)
	_expect(_game.current_region == &"rock_cave", "E-only cave entry")
	await _walk(_game.CaveInterior.ORIGIN+Vector2(480,600))
	await _walk(_game.CaveInterior.ORIGIN+Vector2(480,668))
	await _tap(KEY_E)
	_expect(_game.current_region == &"hollow", "E-only cave exit")
	await _walk(Vector2(2466, 882), true)
	await _walk(Vector2(2312, 908), true)
	await _walk(Vector2(2150, 876), true)
	await _walk(Vector2(2074, 808), true)
	await _walk(Vector2(1990, 740), true)
	await _walk(Vector2(2036, 684), true)
	await _walk(Vector2(2036, 306), true)
	await _walk(Vector2(354, 306), true)
	_expect(_game.current_region == &"oak" and _game.stream.loaded.has(&"oak"), "return to first village")
	_expect(_game.combat.threats[0].hp == 0, "unloaded road threat was regenerated")
	_expect(not _game.stream.loaded.has(&"willow"), "second village scene not unloaded")
	await _go(Vector2(354, 274))
	_game.clock.hours = floorf(_game.clock.hours / 24.0 + 1.0) * 24.0 + 10.0
	await _wait_until(func() -> bool: return _game.residents[&"adel"].at_work, 900)
	await _tap(KEY_E)
	_game.hud.resource_requested.emit(&"grain")
	_game.hud.market_action.emit(&"list")
	await _wait_until(func() -> bool: return not _game.trade.villages[&"oak"].offers.has(&"grain"), 1800)
	_expect(_game.trade.villages[&"oak"].bought[&"grain"] == 1, "return grain sale")
	await _tap(KEY_ESCAPE)
	await _go(Vector2(354, 306))
	await _go(Vector2(385, 306))
	await _go(Vector2(385, 274))
	await _produce(&"bake", &"bread", 4)
	await _tap(KEY_E)
	var hunger: float = _game.economy.player_hunger
	_game.livelihood.bread_requested.emit()
	_expect(_game.trade.player[&"bread"] == 3 and _game.economy.player_hunger < hunger, "player meal did not consume owned bread/relieve hunger")
	await _tap(KEY_ESCAPE)
	await _go(Vector2(385, 306))
	await _go(Vector2(900, 306))
	await _go(Vector2(900, 237))
	await _produce(&"smith", &"tools", 1)
	_game.clock.hours = floorf(_game.clock.hours / 24.0) * 24.0 + 22.0
	_expect(_game.clock.daylight().r < 0.7, "night lighting")
	await _wait_until(_all_home, 3600)
	_expect(_all_home(), "resident did not walk home after shift")
	for resident in _game.residents.values():
		_expect(resident.position.distance_to(resident.definition.route[0]) < 1.0, "home position persisted incorrectly")
	var morning: float = floorf(_game.clock.hours / 24.0) * 24.0 + 31.0
	_game.clock.hours = morning
	_expect(_game.clock.day >= 2 and _game.clock.daylight().is_equal_approx(Color.WHITE), "next day")
	_game.hud.market_action.emit(&"buy")
	_expect(not _game.hud.is_market_open(), "remote market action")

func _all_home() -> bool:
	for resident in _game.residents.values():
		if not resident.at_home:
			return false
	return true

func _economy() -> void:
	var willow := Economy.new()
	var willow_totals: Dictionary = willow.totals()
	var willow_cash: int = willow.player[&"copper"]
	_expect(willow.buy(&"willow",&"grain") and willow.player[&"grain"] == 1
		and willow.player[&"copper"] == willow_cash-willow.villages[&"willow"].buy[&"grain"]
		and willow.totals() == willow_totals, "funded stocked willow grain transfer")
	var ledger := Economy.new()
	var totals: Dictionary = ledger.totals()
	_expect(not ledger.buy(&"missing", &"wood") and not ledger.buy(&"oak", &"forged"), "invalid market/resource")
	_expect(not ledger.list_offer(&"oak", &"iron_ore", 10.0) and not ledger.cancel(&"oak", &"iron_ore"), "missing ore/offer")
	_expect(ledger.buy(&"oak", &"iron_ore") and ledger.list_offer(&"oak", &"iron_ore", 10.0), "fixture offer")
	_expect(not ledger.list_offer(&"willow", &"iron_ore", 10.0), "double-village escrow")
	_expect(ledger.settle(&"oak", 20.0, false).is_empty() and ledger.settle(&"oak", 20.0, true).is_empty(), "buyer absence/inspection")
	_expect(ledger.cancel(&"oak", &"iron_ore") and ledger.settle(&"oak", 21.1, true).is_empty(), "cancelled sale")
	_expect(ledger.list_offer(&"oak", &"iron_ore", 21.1) and ledger.settle(&"oak", 22.2, true) == [&"iron_ore"]
		and ledger.settle(&"oak", 22.2, true).is_empty(), "duplicate settlement")
	_expect(ledger.buy(&"oak", &"iron_ore") and ledger.list_offer(&"oak", &"iron_ore", 22.2)
		and ledger.settle(&"oak", 23.3, true) == [&"iron_ore"], "funded second sale")
	_expect(ledger.buy(&"oak", &"iron_ore") and ledger.list_offer(&"oak", &"iron_ore", 23.3)
		and ledger.settle(&"oak", 24.4, true).is_empty() and not ledger.buy(&"oak", &"iron_ore"), "unfunded buyer/depleted market")
	for attempt in range(4):
		ledger.gather(&"wood")
	_expect(ledger.sources[&"wood"] == 0 and ledger.player[&"wood"] == 3, "finite source overdraw")
	_expect(ledger.totals() == totals, "unit conservation")
	var loot_trade := Economy.new()
	loot_trade.player[&"hide"] = 1
	var owned: Dictionary = loot_trade.totals()
	_expect(loot_trade.list_offer(&"oak", &"hide", 10.0), "owned loot listing")
	_expect(loot_trade.settle(&"oak", 10.0, true).is_empty(), "loot buyer inspection")
	_expect(loot_trade.settle(&"oak", 11.1, true) == [&"hide"]
		and loot_trade.settle(&"oak", 11.1, true).is_empty(), "loot paid more than once")
	_expect(loot_trade.player[&"copper"] == 17 and loot_trade.totals() == owned, "loot sale conserved payment and item")
	var medicine := Economy.new()
	medicine.player[&"gel"] = 2
	var patient = preload("res://actor.gd").new()
	add_child(patient)
	patient.max_hp = 8
	patient.hp = 5
	_expect(medicine.use_gel(patient) and patient.hp == 7, "gel healing effect")
	_expect(medicine.use_gel(patient) and patient.hp == 8, "gel healing cap")
	_expect(not medicine.use_gel(patient) and medicine.player[&"gel"] == 0
		and medicine.totals()[&"gel"] == 2, "gel consumption sink or double-use")
	patient.queue_free()

func _go(point: Vector2, running := false) -> void:
	if running:
		Input.action_press(&"run")
	await _axis(point.x, true)
	await _axis(point.y, false)
	# A moving actor or collision slide can shift the perpendicular axis.
	# Re-align via real movement, never teleport or relax the arrival bound.
	if _game.player.position.distance_to(point)>5.0:
		await _axis(point.x,true)
		await _axis(point.y,false)
	Input.action_release(&"run")
	_expect(_game.player.position.distance_to(point) <= 5.0, "blocked route to %s at %s" % [point, _game.player.position])

func _walk(point: Vector2, running := true) -> void:
	if running:
		Input.action_press(&"run")
	for step in range(2000):
		var offset: Vector2 = point - _game.player.position
		if offset.length() <= 3.0:
			break
		for action in [&"move_left", &"move_right", &"move_up", &"move_down"]:
			Input.action_release(action)
		if absf(offset.x) > 1.7:
			Input.action_press(&"move_right" if offset.x > 0.0 else &"move_left")
		if absf(offset.y) > 1.7:
			Input.action_press(&"move_down" if offset.y > 0.0 else &"move_up")
		_fight_nearby()
		await _ticks(1)
	for action in [&"move_left", &"move_right", &"move_up", &"move_down", &"run"]:
		Input.action_release(action)
	await _ticks(1)
	_expect(_game.player.position.distance_to(point) <= 5.0, "blocked trail to %s at %s" % [point, _game.player.position])

func _axis(target: float, horizontal: bool) -> void:
	var coordinate := func() -> float: return _game.player.position.x if horizontal else _game.player.position.y
	var forward: StringName = &"move_right" if horizontal else &"move_down"
	var backward: StringName = &"move_left" if horizontal else &"move_up"
	var distance: float = target - coordinate.call()
	if absf(distance) <= 2.8:
		return
	var action := forward if distance > 0.0 else backward
	var sign_of_travel := signf(distance)
	Input.action_press(action)
	for attempt in range(4000):
		if (target - coordinate.call()) * sign_of_travel <= 2.8:
			break
		_fight_nearby()
		await _ticks(1)
	Input.action_release(action)
	await _ticks(1)

func _hold(action: StringName, steps: int) -> void:
	Input.action_press(action)
	await _ticks(steps)
	Input.action_release(action)

func _tap(key: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.pressed = true
	Input.parse_input_event(event)
	Input.flush_buffered_events()
	await _ticks(2)
	event = InputEventKey.new()
	event.physical_keycode = key
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func _wait_until(condition: Callable, steps: int) -> void:
	for attempt in range(steps):
		if condition.call():
			return
		await _ticks(1)

func _ticks(steps: int) -> void:
	for step in range(steps):
		await get_tree().physics_frame

func _expect(condition: bool, message: String) -> void:
	if not condition:
		_errors.append(message)
		printerr(message)
