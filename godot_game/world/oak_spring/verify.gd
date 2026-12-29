extends SceneTree

const Game = preload("res://game.gd")
const Terrain = preload("res://world/oak_spring/terrain.gd")
const PLAY = preload("res://world/oak_spring/play.tscn")
const SCRATCH := "user://saves/tests/oak-spring"
const ORIGIN := Vector2(3000, 3000)
const ACTIONS := [&"move_left", &"move_right", &"move_up", &"move_down"]

var game: Game
var results := {}
var failures: Array[String] = []
var checks := 0
var output := ""


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):
			output = arg.trim_prefix("--output=")
	run.call_deferred()


func expect(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures.append(label)
		push_error(label)


func frames(count: int) -> void:
	for i in count:
		await physics_frame
		await process_frame


func place(local: Vector2) -> void:
	game.player.position = ORIGIN + local
	game.player.velocity = Vector2.ZERO
	game.player.reset_physics_interpolation()


func walk(action: StringName, ticks: int) -> float:
	var before := game.player.position
	Input.action_press(action)
	await frames(ticks)
	Input.action_release(action)
	return before.distance_to(game.player.position)


func tap(key: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.pressed = true
	game._input(event)
	game._unhandled_input(event)
	await frames(3)


func walk_route(route: PackedVector2Array) -> int:
	var ticks := 0
	for destination in route:
		var elapsed := 0
		while game.player.position.distance_to(ORIGIN + destination) > 10.0 and elapsed < 480:
			var heading := game.player.position.direction_to(ORIGIN + destination)
			var strengths := [-heading.x, heading.x, -heading.y, heading.y]
			for i in ACTIONS.size():
				if strengths[i] > 0.0: Input.action_press(ACTIONS[i], strengths[i])
				else: Input.action_release(ACTIONS[i])
			await frames(1)
			elapsed += 1
		ticks += elapsed
		expect(elapsed < 480, "walking route reaches %s (stopped at %s)" % [destination, game.player.position - ORIGIN])
	for action in ACTIONS:
		Input.action_release(action)
	return ticks


func run() -> void:
	game = PLAY.instantiate()
	game.save_directory = SCRATCH.path_join(str(OS.get_process_id()))
	game.test_persistence_override = true
	game.boot_mode = &"fresh"
	root.add_child(game)
	current_scene = game
	await frames(8)
	expect(game.session_started and game.current_region == &"oak_spring" and game.stream.loaded.size() == 1, "production starts inside the independent region")
	if not game.session_started:
		finish()
		return
	await verify_hud()
	var terrain: Terrain = game.art_terrain
	var region := game.world_definition.region(&"oak_spring")
	var patch = game._authored_patches.get(region.id)
	expect(terrain.bounds.size == Vector2(4800, 3600) and patch != null and patch.authoring_area().size == terrain.bounds.size, "authoring and world dimensions agree")
	expect(game.world_definition.authored_region_for(region.authored_scene.resource_path) == region, "editor can identify the active placement scene")
	expect(game.world_definition.asset_catalog.entries().size() == 124, "approved production assets and blockout landmarks are available in the same authoring catalog")
	verify_placement_edit(region)
	var house := patch.get_node("Props/Home01") as Node2D
	var house_foot := house.position
	expect(terrain.authored_shapes.size() > 200 and not terrain.clear_placement(ORIGIN + house_foot - Vector2(0, 10), 7.0), "the house footprint is taken from Godot's authored scene")
	await verify_cover(patch)
	place(Vector2(1110, 1098))
	await frames(2)
	expect(game._near_rest() == &"oak_square" and is_instance_valid(game._rest_fires.get(region.id)), "the starting flame has a visual and is reachable")
	expect(game._rest_here() and game.journey.state.visited.has(&"oak_square"), "resting at the starting flame registers the checkpoint")
	expect(not game.stream.ensure_region(&"oak") and not game._cross_cave(true) and not game._travel_to_rest(&"oak"), "older landmarks and travel stay outside the active world")
	expect(game.atlas._places.size() == region.places.size() + 1 and not game.atlas.legacy_cave_enabled, "the atlas presents only the new area")
	expect(game.combat.threats.size() == 3 and game.combat.threats.all(func(threat: Dictionary) -> bool: return is_instance_valid(threat.actor)), "central combat spawned three authored wolves")
	results.static_memory_mib = OS.get_static_memory_usage() / 1048576.0
	results.placements = patch.get_node("Props").get_child_count()
	results.footprints = terrain.authored_shapes.size()
	results.activation_ms = game.stream.activation_max_ms
	var entry := game.player.position
	results.walk_1s = await walk(&"move_right", 60)
	expect(results.walk_1s > 65.0, "unmodified walking input moves the hero")
	place(Vector2(1135, 1080))
	await frames(2)
	var route := PackedVector2Array([Vector2(1290, 1020), Vector2(1460, 950), Vector2(1580, 755),
		Vector2(1650, 710), Vector2(1760, 710), Vector2(1920, 710), Vector2(2180, 790)])
	results.village_to_east_meadow_seconds = await walk_route(route) / 60.0
	place(house_foot + Vector2(0, 76))
	await frames(2)
	await walk(&"move_up", 65)
	expect(game.player.position.y > ORIGIN.y + house_foot.y + 30.0 and game.player.position.y < ORIGIN.y + house_foot.y + 68.0, "normal movement stops against the clay house footprint")
	place(Vector2(1589, 935))
	await frames(2)
	await walk(&"move_right", 125)
	expect(game.player.position.x < ORIGIN.x + terrain.river_x(935.0) - 35.0, "normal movement stops at the river bank")
	for bridge in [Vector2(1545, 710), Vector2(1500, 1550), Vector2(1490, 2880)]:
		expect(terrain.clear_walk(ORIGIN + bridge, ORIGIN + bridge + Vector2(240, 0)),
			"navigation sees the same dry bridge at %s" % bridge.y)
		place(bridge)
		await frames(2)
		var crossed := await walk(&"move_right", 160)
		expect(crossed > 205.0 and game.player.position.x > ORIGIN.x + terrain.river_x(bridge.y) + 53.0, "normal movement crosses the bridge at %s" % bridge.y)
	await verify_expansion(terrain)
	place(Vector2(2224, 637))
	await frames(2)
	var climb_from := terrain.height_at(game.player.position)
	var ticks := await walk_route(PackedVector2Array([Vector2(2326, 580), Vector2(2450, 500), Vector2(2537, 401), Vector2(2550, 442)]))
	results.ridge_walk_seconds = ticks / 60.0
	results.ridge_rise_m = terrain.height_at(game.player.position) - climb_from
	expect(results.ridge_rise_m > 2.0, "normal movement climbs the eastern ridge")
	expect(terrain.unproject(terrain.project(game.player.position, 0.62), 0.62).distance_to(game.player.position) < 0.08, "camera and aim use inverse projection on the ridge")
	expect(game._rest_here() and game.journey.state.visited.has(&"oak_ridge_rest"), "the ridge rest uses the same checkpoint service")
	expect(game._travel_to_rest(&"oak_square") and game.player.position.distance_to(entry) < 20.0, "visited rest points use central fast travel")
	for point in [Vector2(2735, 304), Vector2(2700, 636), Vector2(437, 2030)]:
		place(point)
		await frames(3)
		var before := game.discovered.size()
		expect(game._inspect_world_place() and game.discovered.size() == before + 1, "inspect-only landmark can be discovered at %s" % point)
	var threat: Dictionary = game.combat.threats[0]
	place(Vector2(2396, 1270))
	await frames(2)
	var home: Vector2 = threat.actor.global_position
	await frames(32)
	expect(threat.actor.global_position.distance_to(home) > 2.0 or threat.windup > 0.0, "wolf AI pursues or winds up in the authored clearing")
	await verify_pursuit_detour(threat)
	game.combat.test_enemy_motion = true
	game.combat.test_enemy_attacks = true
	var point: Vector2 = threat.actor.global_position
	game.player.position = point - Vector2(19, 0)
	game.player.reset_physics_interpolation()
	await frames(2)
	if DisplayServer.get_name() != "headless" and not output.is_empty():
		await shot("09-wolf-encounter")
	var hp: int = threat.hp
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = game.get_canvas_transform() * terrain.project(point, 0.62)
	game._unhandled_input(click)
	await frames(47)
	expect(threat.hp < hp, "ordinary projected mouse input deals sword damage")
	var hide: int = game.trade.player[&"hide"]
	for encounter: Dictionary in game.combat.threats:
		game.player.position = encounter.actor.global_position - Vector2(14, 0)
		game.combat._damage(encounter, encounter.actor, int(encounter.hp), &"sword", game.player.position)
		game._interact()
	expect(game.trade.player[&"hide"] > hide and game.journey.state.essence > 0, "central combat grants collectable loot and souls")
	expect(game.hud._pickup_receipt and game.hud._toast_card.visible and game.hud._carried_souls > 0, "minimal HUD still shows pickup notices and updates the soul counter")
	place(Vector2(1110, 1098))
	await frames(60)
	game._interact()
	var level := game.journey.level()
	expect(game.rest_panel.is_open() and game.buy_soul_level(level, game.journey.level_cost()), "earned souls purchase a level through the rest panel")
	game.rest_panel.close()
	expect(game.progression.spend_attribute(&"vitality"), "the progression ledger spends the earned attribute point")
	place(Vector2(4245, 1085))
	await frames(3)
	var saved_position := game.player.position
	var written: Dictionary = game.save_now()
	expect(written.ok, "central SaveStore writes the current world: " + written.get("error", ""))
	var loaded: Dictionary = game._save_store.read()
	expect(loaded.ok, "central SaveStore reads the current world: " + loaded.get("error", ""))
	if loaded.ok:
		var state: Dictionary = loaded.state
		expect(state.world.id == &"carlos_oak_spring_01a" and state.world.discovered.has(&"oak_hidden_niche"), "save tags the independent world and records inspect-only discoveries")
		expect(not preload("res://snapshot.gd").new().validate(state).ok, "legacy snapshot rejects the independent save")
		var resumed := game._replace_session(&"resume", state) as Game
		expect(resumed != null and resumed.load_result.ok, "production session restore succeeds")
		if resumed != null:
			game = resumed
			expect(game.player.position.is_equal_approx(saved_position) and game.journey.level() == level + 1 and game.combat.threats[0].hp == 0, "resume preserves position, souls progression and encounter outcomes")
	if DisplayServer.get_name() != "headless" and not output.is_empty():
		await capture()
	finish()


func verify_cover(patch: Node2D) -> void:
	var props := patch.get_node("Props") as Node2D
	var house = props.get_node("Home01")
	expect(game._actors.y_sort_enabled and patch.y_sort_enabled and props.y_sort_enabled,
		"actors and authored props share the logical foot sort")
	var foot: Vector2 = house.position
	place(foot - Vector2(0, 54))
	await frames(20)
	var cover = house._depth_cover
	var behind: bool = game.player.position.y < house.global_position.y
	var head := game.art_terrain.project(game.player.position) - Vector2(0, 16)
	expect(behind and cover != null and cover.alpha_at(house._body.to_local(head)) < 0.65,
		"the existing depth-cover mask fades the house above the hero behind it")
	place(foot + Vector2(0, 76))
	await frames(20)
	expect(cover != null and cover.slots.is_empty() and house._body.material == null,
		"front foot order settles the fade and restores the ordinary material")


func verify_pursuit_detour(threat: Dictionary) -> void:
	var actor: CharacterBody2D = threat.actor
	var start := ORIGIN + Vector2(3500, 808)
	var probe := threat.duplicate()
	probe.home = start
	var goal := start + Vector2(140, 0)
	var wall := StaticBody2D.new()
	wall.position = start + Vector2(70, 0)
	var collider := CollisionShape2D.new()
	var box := RectangleShape2D.new()
	box.size = Vector2(36, 66)
	collider.shape = box
	wall.add_child(collider)
	game.add_child(wall)
	place(Vector2(1110, 1098))
	await frames(3)
	var original := actor.position
	actor.position = start + Vector2(43, 0)
	var initial := actor.global_position
	var detour: Vector2 = game.combat._ordinary_pursuit_heading(probe, actor, Vector2.RIGHT, 90.0, 0.1, goal)
	expect(actor.test_move(actor.global_transform, Vector2(9, 0)), "fixture directly blocks the wolf step")
	expect(absf(detour.y) > 0.3 and not actor.test_move(actor.global_transform, detour * 9.0),
		"projected pursuit selects a swept legal path around the wide blocker, heading %s" % detour)
	var leash: float = game.combat.movement_leash(probe)
	expect(initial.distance_to(start) < leash and actor.global_position == initial,
		"choosing a detour keeps the actor in its region and does not teleport")
	wall.free()
	actor.position = original


func verify_expansion(terrain: Terrain) -> void:
	place(Vector2(2950, 697))
	await frames(2)
	var east := PackedVector2Array([Vector2(3230, 740), Vector2(3460, 800),
		Vector2(3700, 900), Vector2(3940, 960), Vector2(4150, 1000),
		Vector2(4245, 1020), Vector2(4245, 1085)])
	results.east_highway_seconds = await walk_route(east) / 60.0
	expect(game._near_rest() == &"oak_east_rest" and game._rest_here(), "east hamlet links to the existing checkpoint service")
	place(Vector2(1430, 2424))
	await frames(2)
	var valley := PackedVector2Array([Vector2(1460, 2660), Vector2(1500, 2800),
		Vector2(1540, 2880), Vector2(1700, 2880), Vector2(1850, 2880),
		Vector2(1990, 2855)])
	results.valley_road_seconds = await walk_route(valley) / 60.0
	expect(game._near_rest() == &"oak_valley_rest" and game._rest_here(), "valley checkpoint is reachable beyond the third bridge")
	expect(game.stream.loaded.size() == 1 and game.current_region == &"oak_spring",
		"both expansion routes remain resident inside the existing region")
	var watch := ORIGIN + Vector2(4150, 2225)
	results.east_watch_m = terrain.height_at(watch)
	expect(results.east_watch_m > 7.0 and terrain.unproject(terrain.project(watch)).distance_to(watch) < 0.08,
		"the new high ground uses the original height projection and inverse")
	expect(not terrain.clear_walk(ORIGIN + Vector2(4790, 1440), ORIGIN + Vector2(4804, 1440)),
		"expanded boundaries still reject movement outside the world")


func shot(name: String) -> void:
	await frames(10)
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	results.capture_pixels = str(image.get_size())
	expect(image.save_png(output.path_join(name + ".png")) == OK, "captures " + name)


func capture() -> void:
	game.clock.hours = 10.0
	place(Vector2(1090, 1115))
	await shot("01-village")
	place(Vector2(1550, 795))
	await shot("02-mill-and-bridge")
	place(Vector2(1450, 1300))
	await shot("03-fields")
	place(Vector2(2580, 455))
	await shot("04-ridge-path")
	place(Vector2(2700, 669))
	await shot("10-tutorial-entrance")
	game.clock.hours = 22.0
	place(Vector2(1090, 1115))
	await shot("05-village-night")
	await tap(KEY_M)
	await shot("06-atlas")
	game.atlas.close()
	game.clock.hours = 10.0
	place(Vector2(4245, 1065))
	await shot("07-east-hamlet")
	place(Vector2(1550, 2880))
	await shot("08-valley-bridge")
	for site in [{"name": "village_day", "point": Vector2(970, 1110), "hour": 10.0},
			{"name": "mill_river", "point": Vector2(1505, 742), "hour": 10.0},
			{"name": "village_night", "point": Vector2(970, 1110), "hour": 22.0},
			{"name": "ridge_forest", "point": Vector2(2260, 620), "hour": 10.0},
			{"name": "east_hamlet", "point": Vector2(4120, 1030), "hour": 10.0},
			{"name": "valley_bridge", "point": Vector2(1530, 2880), "hour": 10.0}]:
		await measure_frames(site)
	results.renderer = RenderingServer.get_video_adapter_name()
	results.logical_viewport = str(root.get_visible_rect().size)


func measure_frames(site: Dictionary) -> void:
	game.clock.hours = site.hour
	place(site.point)
	await frames(30)
	var samples := PackedFloat32Array()
	Input.action_press(&"move_right")
	for i in 180:
		var start := Time.get_ticks_usec()
		await process_frame
		samples.append(float(Time.get_ticks_usec() - start) / 1000.0)
	Input.action_release(&"move_right")
	samples.sort()
	results[site.name] = {"samples": samples.size(), "median_ms": samples[90], "p95_ms": samples[170]}
	await process_frame


func verify_hud() -> void:
	var hud := game.hud
	expect(hud.compact_gameplay and hud._health.get_parent() == hud._chrome and hud._health.visible \
		and hud._stamina_bar.visible and hud._mana_bar.visible, "resource bars render directly without a player panel")
	expect(not hud._player_name.is_visible_in_tree() and not hud._balance.is_visible_in_tree() \
		and not hud._weapon.is_visible_in_tree() and not hud._place.is_visible_in_tree() \
		and not hud._clock.is_visible_in_tree() and not hud._speed_button.is_visible_in_tree(), "player and location cards are hidden")
	hud.show_dodge(true)
	hud.show_sword_guard(true, true, false)
	expect(not hud._dodge_card.visible and not hud._guard_card.visible, "dodge and guard feedback cannot restore their HUD cards")
	expect(hud._soul_card.visible and hud._soul_card.get_theme_stylebox("panel") is StyleBoxEmpty, "the soul counter stays visible without a panel")
	hud.notify_discovery("اختبار الاكتشاف")
	hud.update_discovery(0.1, true)
	expect(hud._discovery_card.visible, "discovery notices remain visible")
	for rate in [2, 4, 1]:
		await tap(KEY_F6)
		expect(game.clock.rate == rate, "the existing speed cycle remains accessible by shortcut")


func verify_placement_edit(region: Resource) -> void:
	var patch = region.authored_scene.instantiate()
	var terrain := Terrain.new(region)
	var catalog := game.world_definition.asset_catalog
	patch.configure_projection(terrain, catalog, region)
	expect(patch.is_valid(), "the editor validates unmounted authored footprints")
	var well := patch.get_node("Props/OakWell") as Node2D
	well.position += Vector2(12, 8)
	var edited := PackedScene.new()
	var folder := game.save_directory.path_join("editor-fixture")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
	var path := folder.path_join("placement.tscn")
	expect(edited.pack(patch) == OK and ResourceSaver.save(edited, path) == OK, "an edited placement can be saved separately from the player state")
	var reopened = load(path).instantiate()
	reopened.configure_projection(terrain, catalog, region)
	expect(reopened.is_valid() and reopened.get_node("Props/OakWell").position == well.position, "an edited landmark and its collider survive reopening")
	patch.free()
	reopened.free()


func finish() -> void:
	print("OAK_SPRING_METRICS " + JSON.stringify(results))
	print("CARLOS_P9_OAK_SPRING %s %d/%d" % ["PASS" if failures.is_empty() else "FAIL", checks - failures.size(), checks])
	quit(0 if failures.is_empty() else 1)
