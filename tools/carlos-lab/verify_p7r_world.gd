extends "res://verify_cave_guardian.gd"
const Journey = preload("res://journey_state.gd")
var rendered := false

func key(n: Node, code: int) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = true
	n._unhandled_input(event)

func pad(n: Node, button: int) -> void:
	for pressed in [true, false]:
		var event := InputEventJoypadButton.new()
		event.button_index = button
		event.pressed = pressed
		n._input(event)

func run() -> void:
	if OS.get_environment("CARLOS_P7R_TEST") != "1" or DirAccess.dir_exists_absolute(ProjectSettings.globalize_path("user://saves")):
		expect(false, "fresh isolated Godot user root required")
		finish()
		return
	rendered = "--render-proof" in OS.get_cmdline_user_args()
	if rendered and DisplayServer.get_name() == "headless":
		expect(false, "render proof requires a display")
		finish()
		return
	var menu := Scene.instantiate()
	menu.force_boot_menu = true
	menu.test_persistence_override = true
	root.add_child(menu)
	current_scene = menu
	menu.session_menu._request_new()
	menu.session_menu._name.text = "رحّال الواجهة"
	menu.session_menu._request_new()
	var n: Node = current_scene
	if n == menu:
		expect(false, "production create")
		finish()
		return
	n.set_physics_process(false)
	n.set_process(false)
	var fire: Node2D = n._rest_fires.get(&"oak")
	expect(is_instance_valid(fire) and fire.position == Journey.POINTS[&"oak"].position and fire._light.enabled and not fire._light.shadow_enabled, "Oak visual at canonical point with bounded light")
	expect(n.stream.ensure_region(&"willow") and n._rest_fires[&"willow"].position == Journey.POINTS[&"willow"].position, "Willow visual at canonical point")
	n.stream._unmount(&"willow")
	expect(not n._rest_fires.has(&"willow") and n.stream.ensure_region(&"willow") and is_instance_valid(n._rest_fires[&"willow"]), "no stale campfire after remount")
	expect(n.stream.ensure_region(&"oak"), "return to Oak remounts its fire")
	fire = n._rest_fires[&"oak"]
	n.player.position = Journey.POINTS[&"oak"].position + Vector2(0, 22)
	n._activate_player_camera()
	await step(n, 2)
	var first: int = fire.frame
	if rendered:
		await create_timer(0.16).timeout
	else:
		fire._process(0.16)
	expect(first != fire.frame and fire._light.energy > 0.0, "fire changes frame and glow")
	if rendered:
		await RenderingServer.frame_post_draw
		await save_image("p7r-campfire.png")
	n._pad_focus = true
	pad(n, JOY_BUTTON_A)
	await step(n, 1)
	expect(n.rest_panel.is_open(), "default Xbox A enters actual camp interaction")
	n._update_context()
	expect(n._hint.begins_with("A ") and not n._hint.begins_with("E "), "rest proximity uses current controller binding")
	pad(n, JOY_BUTTON_B)
	expect(not n.rest_panel.is_open(), "Xbox back closes rest")

	var smith = n.residents[&"rashid"]
	n.clock.hours = maxf(float(smith.definition.start_hour) + 0.1, n.clock.hours)
	smith.position = smith.definition.route[-1]
	smith._waypoint = smith.definition.route.size() - 1
	n.player.position = smith.position
	n._update_context()
	expect(n._hint.contains("شراء وترقية"), "smith proximity advertises services")
	key(n, KEY_E)
	await step(n, 1)
	var services = n.livelihood._smith
	expect(n.livelihood.is_open() and services.is_visible_in_tree(), "normal keyboard interaction opens smith services")
	if not services.is_visible_in_tree():
		finish()
		return
	expect(services._items.has_focus(), "keyboard focus available in services list")
	var buys := 0
	var upgrades := 0
	var buckler := -1
	var sword := -1
	for i in services._rows.size():
		var row: Dictionary = services._rows[i]
		expect(row.id not in [&"ring", &"pendant"], "retired jewelry absent from copper service")
		if row.buy:
			buys += 1
			if row.id == &"buckler": buckler = i
		else:
			upgrades += 1
			if row.id == n.armory.state.equipped: sword = i
	expect(buys == 5 and upgrades > 0 and buckler >= 0 and sword >= 0, "service lists sale stock and upgrades to owned weapons")
	if rendered:
		await RenderingServer.frame_post_draw
		await save_image("p7r-smith.png")
	var before: int = n.trade.player[&"copper"]
	var till: int = n.economy.sites[&"smith"].copper
	services._items.select(buckler)
	services._items.item_selected.emit(buckler)
	services._confirm.pressed.emit()
	expect(n.hero_kit.state.owned.has(&"buckler") and n.trade.player[&"copper"] == before - 3 and n.economy.sites[&"smith"].copper == till + 3, "shop button transfers current price to original smith ledger once")
	sword = -1
	for i in services._rows.size():
		if services._rows[i].id == n.armory.state.equipped: sword = i
	expect(sword >= 0, "owned weapon still offered for upgrade")
	if sword >= 0:
		services._items.select(sword)
		services._items.item_selected.emit(sword)
		services._confirm.pressed.emit()
		expect(n.hero_kit.state.weapon_ranks.has(n.armory.state.equipped) and n.trade.player[&"copper"] == before - 6 and n.economy.sites[&"smith"].copper == till + 6, "upgrade preserves weapon identity and transfers existing price")
		expect(not n.upgrade_gear(n.armory.state.equipped) and n.trade.player[&"copper"] == before - 6, "repeat upgrade rejected")
		expect(n.world_audit().valid, "services preserve authoritative copper audit")
	var original: Dictionary = n._pad.bindings.duplicate()
	pad(n, JOY_BUTTON_DPAD_DOWN)
	for _i in 14:
		if n._pad_menu.current == services._work: break
		if n._pad_menu.current is ItemList: pad(n, JOY_BUTTON_DPAD_DOWN)
		else: pad(n, JOY_BUTTON_DPAD_LEFT)
	expect(n._pad_menu.current == services._work, "Xbox can navigate to work from smith list")
	pad(n, JOY_BUTTON_A)
	expect(n.livelihood._work_panel.is_visible_in_tree() and not services.is_visible_in_tree() and n._pad.bindings == original, "Xbox A enters same paid-work panel without a remap")
	n.livelihood._paid.pressed.emit()
	expect(n.economy.player_job.get("profession") == &"smith", "wages still start the original job")
	n._cancel_work()
	n.livelihood.close()
	smith.position = smith.definition.route[0]
	smith._waypoint = 0
	key(n, KEY_E)
	await step(n, 1)
	expect(n.livelihood.is_open() and not services.is_visible_in_tree(), "absent smith does not open default shop")
	expect(not n.buy_gear(&"linen") and not n.upgrade_gear(&"sword"), "no transaction absent")
	n.livelihood.close()

	n.player.position = Journey.POINTS[&"oak"].position
	n.discovered.assign([&"oak", &"forest", &"willow", &"hollow", &"wind"])
	key(n, KEY_M)
	await step(n, 1)
	expect(n.atlas.is_open(), "keyboard opens existing atlas")
	var map = n.atlas._map
	map.show_cells({})
	var markers: Array[Rect2] = []
	for place: Dictionary in map._places:
		if map._known.has(place.id):
			var marker: Vector2=map._from_world(place.position)
			var radius:=12.0 if place.id==map._selected else 9.0
			markers.append(Rect2(marker-Vector2.ONE*radius,Vector2.ONE*radius*2.0))
	var player_mark: Vector2=map._from_world(map._player)
	markers.append(Rect2(player_mark-Vector2(8,8),Vector2(16,16)))
	for index in map._regions.size():
		var region: Dictionary=map._regions[index]
		var box: Rect2=map._choose_region_label(index,markers).box
		expect(box.has_area() and Rect2(Vector2.ZERO, map.size).encloses(box), "complete %s label under full fog with actual markers" % region.id)
		expect(not markers.any(func(mark: Rect2) -> bool: return mark.intersects(box)), "label avoids visible markers")
	map.zoom_by(2.2)
	var count := 0
	var no_markers: Array[Rect2] = []
	for index in map._regions.size():
		var box: Rect2 = map._region_label_rect(map._regions[index].bounds, map._label_lines[index].get_size(), no_markers)
		if box.has_area():
			count += 1
			expect(Rect2(Vector2.ZERO, map.size).encloses(box), "zoomed label stays in viewport")
	expect(count > 0, "visible clipped regions retain labels at zoom")
	if rendered:
		map.fit_world()
		await RenderingServer.frame_post_draw
		await save_image("p7r-atlas.png")
	finish()

func save_image(name: String) -> void:
	if name in ["p7r-smith.png","p7r-atlas.png"]:
		var n: Node=current_scene
		n.hud.set_modal_active(true)
		var box: Rect2=n.hud._toast_card.get_global_rect()
		var panel: Control=n.atlas._map if name=="p7r-atlas.png" else n.livelihood._smith
		expect(not box.intersects(panel.get_global_rect()),"notification does not cover "+name)
		await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	var host:=OS.get_environment("CARLOS_P7R_CAPTURE")
	var path: String="user://" + name if host.is_empty() else host.path_join(name)
	expect(img != null and not img.is_empty() and img.save_png(path) == OK, "capture " + name)

func finish() -> void:
	print("CARLOS_P7R_WORLD ", JSON.stringify({"checks": checks, "errors": errors, "rendered": rendered}))
	quit(0 if errors.is_empty() else 1)
