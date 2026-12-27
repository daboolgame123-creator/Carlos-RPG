extends SceneTree
## Exercise the production game scene and the same packed props shipped to the editor.
const Terrain = preload("res://world/art_identity/terrain.gd")
const Prop = preload("res://world/art_identity/prop.gd")
const World = preload("res://game.gd")
const Combat = preload("res://combat.gd")
const Projectile = preload("res://projectile.gd")
const Patch = preload("res://world_authoring/authored_patch.gd")
const Resume = preload("res://terrain_resume.gd")

var checks := 0
var errors: Array[String] = []
var measurements := {}
var game: World
var scratch := "user://saves/tests/art-identity-01c/%d" % OS.get_process_id()
var authoring_scratch := "user://authoring-tests/01b/%d" % OS.get_process_id()


func _initialize() -> void:
	run.call_deferred()


func verify(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		errors.append(label)
		push_error(label)


func frames(count: int) -> void:
	for _index in range(count):
		await physics_frame
		await process_frame


func go(action: StringName, count: int, sprint := false) -> float:
	var before := game.player.position
	Input.action_press(action)
	if sprint:
		Input.action_press(&"run")
	await frames(count)
	Input.action_release(action)
	Input.action_release(&"run")
	return before.distance_to(game.player.position)


func place(source_xy: Vector2) -> void:
	game.player.position = Terrain.world_from_source(source_xy)
	game.player.velocity = Vector2.ZERO
	game.player.reset_physics_interpolation()


func wolf(index: int) -> Dictionary:
	return game.combat.threats[game.combat.threats.size() - 3 + index]


func place_wolf(index: int, point: Vector2) -> void:
	var threat := wolf(index)
	threat.actor.global_position = point
	threat.actor.velocity = Vector2.ZERO
	threat.actor.reset_physics_interpolation()
	threat.position = point


func run() -> void:
	game = load(Terrain.ROOT + "play.tscn").instantiate()
	game.save_directory = scratch
	game.test_persistence_override = true
	root.add_child(game)
	current_scene = game
	await frames(4)
	verify(game.session_started and game.current_region == Terrain.ID, "production game starts in terrace region")
	verify(game.stream.loaded.keys() == [Terrain.ID], "only the active world's terrain is mounted")
	verify(game.stream.atlas_regions().size() == 1 and game.stream.atlas_regions()[0].id == Terrain.ID and game.atlas._places.size() == 1 and game.atlas._places[0].id == Terrain.ID, "atlas and discovery use only the active world")
	var journal: Array = game._journal_rows()
	verify(journal[0].is_empty() and journal[1].is_empty() and journal[2].is_empty() and journal[3].size() == 1 and not game.atlas.legacy_cave_enabled, "only the active discovery appears in the journal")
	verify(game.combat.all_threats().size() == 3, "world owns only its three wolves")
	verify(not game.stream.ensure_region(&"oak") and not game.stream.request_crossing(&"rock_cave"), "stream rejects old destinations by ID")
	verify(not game._begin_cave_loading(true) and not game._cross_cave(true) and not game._travel_to_rest(&"oak"), "ordinary travel rejects old destinations")
	var entry := game.player.position
	game._open_developer_panel()
	for action in [&"village", &"entrance", &"goblin", &"archer", &"guardian"]:
		game._developer_action(action)
	await frames(3)
	verify(not game.developer_panel.legacy_destinations and game.player.position == entry and game.stream.loaded.keys() == [Terrain.ID], "developer shortcuts cannot leave this world")
	game.developer_panel.close()
	verify(game._near_rest() == &"terrace_entry" and game._other_rest() == &"", "rest and return belong to the world's entry")
	verify(game._rest_here(), "central rest works at the world entry (hp=%d combat=%s weapon_ready=%s)" %
		[game.player.hp, game._player_in_combat(), game.combat.can_switch_weapon()])
	game._return_to_village()
	verify(game.player.position == entry and game.stream.loaded.keys() == [Terrain.ID], "return stays in the active world")
	if not game.stream.loaded.has(Terrain.ID):
		finish()
		return
	var patch: Patch = game._authored_patches.get(Terrain.ID)
	verify(patch != null, "production scene accepts the authored footprints")
	if patch == null:
		finish()
		return
	verify(game.art_terrain.authored_shapes.size() == 62, "all six rectangular and 56 circular footprints")
	verify(game.player.get_node_or_null("AuthoredFigure") != null, "player uses the original 40 degree atlas")
	for index in range(3):
		verify(is_instance_valid(wolf(index).actor), "central lifecycle spawns wolf %d" % index)
		if not is_instance_valid(wolf(index).actor):
			finish()
			return
		verify(wolf(index).actor.get_node_or_null("AuthoredFigure") != null, "wolf %d uses the original atlas" % index)
	await verify_interface()
	var terrain := game.art_terrain
	for light in Terrain.PROFILES:
		verify(ResourceLoader.exists(Terrain.ROOT + "rendered/ground_%s.png" % light), "ground light profile " + light)
		verify(ResourceLoader.exists(Terrain.ROOT + "rendered/props_0_%s.png" % light), "editable prop light profile " + light)
	var step0 := Terrain.world_from_source(Vector2(5.15, 2.74))
	var step1 := Terrain.world_from_source(Vector2(5.15, 2.76))
	verify(terrain.clear_walk(step0, step1), "first source stair remains traversable")
	verify(terrain.project(step0).distance_to(terrain.project(step1)) > 3.0 and step0.distance_to(step1) < 0.41, "presentation does not change ground distance")
	for source in [Vector2(-4.4, -4.0), Vector2(5.15, 3.25), Vector2(2.8, 5.1)]:
		var point := Terrain.world_from_source(source)
		verify(terrain.unproject(terrain.project(point, 0.62), 0.62).distance_to(point) < 0.1, "cursor projects back at %s" % source)
	game.combat.test_enemy_motion = true
	game.combat.test_enemy_attacks = true
	for index in range(3):
		place_wolf(index, Terrain.world_from_source(Vector2(10 + index, -8.0)))
	place(Vector2(-2.75, -5.22))
	var walked := await go(&"move_right", 12)
	place(Vector2(-2.75, -5.22))
	var ran := await go(&"move_right", 12, true)
	verify(walked > 8.0 and ran > walked * 1.25, "production controller walks and sprints")
	measurements.walk = walked
	measurements.sprint = ran
	place(Vector2(-2.75, -5.22))
	game.player.facing = Vector2.RIGHT
	game._dodge_pending = true
	await frames(20)
	var rolled := game.player.position.distance_to(Terrain.START)
	verify(rolled > walked, "production dodge travels and consumes stamina")
	measurements.dodge = rolled
	place(Vector2(5.15, 2.48))
	var start_height := terrain.height_at(game.player.position)
	await go(&"move_up", 43)
	var stair_rise := terrain.height_at(game.player.position) - start_height
	verify(stair_rise > 1.70, "normal input climbs the eight-step stair")
	measurements.stair_rise_m = stair_rise
	place(Vector2(2.82, 4.85))
	var ramp_start := terrain.height_at(game.player.position)
	await go(&"move_up", 22)
	var ramp_rise := terrain.height_at(game.player.position) - ramp_start
	verify(ramp_rise > 0.18, "normal input traverses the ramp")
	measurements.ramp_rise_m = ramp_rise
	place(Vector2(-8.48, -3.18))
	await go(&"move_up", 30)
	verify(Terrain.source_from_world(game.player.position).y < -1.5, "house solid blocks central movement")
	place(Vector2(-8.48, -3.18))
	game.player.facing = Vector2.UP
	game._dodge_pending = true
	await frames(20)
	verify(Terrain.source_from_world(game.player.position).y < -1.5, "house solid blocks a committed dodge")
	var cliff_from := Terrain.world_from_source(Vector2(3.0, 4.5))
	var cliff_to := Terrain.world_from_source(Vector2(3.0, 5.0))
	verify(not terrain.clear_reach(cliff_from, cliff_to) and game.combat._blocked(cliff_from, cliff_to), "terrace prevents false close-range contact")

	place(Vector2(-2.50, -5.22))
	var profile := game.combat.weapon_profile(&"sword")
	place_wolf(0, game.player.position + Vector2.RIGHT * (float(profile.range) + 12.0))
	var target := wolf(0)
	var hp: int = target.hp
	game.combat._resolve_sword_sweep(Vector2.RIGHT, profile)
	verify(target.hp == hp, "out-of-range strike leaves the wolf healthy")
	place_wolf(0, game.player.position + Vector2.RIGHT * 0.73 * float(profile.range))
	await frames(2)
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = game.get_canvas_transform() * terrain.project(target.actor.global_position, 0.62)
	game._unhandled_input(click)
	verify(game._attack_direction.dot(Vector2.RIGHT) > 0.995, "real pointer event maps to the central ground heading")
	await frames(45)
	verify(target.hp < hp, "central sword input damages the in-range wolf")
	measurements.sword_damage = hp - int(target.hp)
	var projectile := Projectile.new()
	game.combat.add_child(projectile)
	projectile.global_position = game.player.global_position + Combat.AIM_OFFSET
	game.combat._configure_arrow(projectile)
	verify(projectile.art_terrain == terrain and is_equal_approx(projectile.launch_height, terrain.height_at(game.player.position) + 0.72), "central arrows use the same terrain sampler")
	verify(projectile.advance(0.14) == target.actor, "central arrow ray contacts the wolf at comparable height")
	projectile.free()
	game.player.position = cliff_from
	place_wolf(0, cliff_to)
	await frames(2)
	var cliff_shot := Projectile.new()
	game.combat.add_child(cliff_shot)
	cliff_shot.direction = cliff_from.direction_to(cliff_to)
	cliff_shot.global_position = cliff_from + Combat.AIM_OFFSET
	game.combat._configure_arrow(cliff_shot)
	verify(cliff_shot.advance(0.09) != target.actor, "central arrow rejects a mismatched height")
	cliff_shot.free()
	game.combat.test_enemy_motion = false
	game.combat.test_enemy_attacks = false
	game.player.position = wolf(1).home - Vector2(55, 0)
	place_wolf(1, wolf(1).home)
	var initial: Vector2 = wolf(1).actor.global_position
	await frames(19)
	verify(wolf(1).actor.global_position.distance_to(initial) > 2.0 or wolf(1).windup > 0.0, "existing wolf AI pursues in the region")
	game.combat.test_enemy_motion = true
	game.combat.test_enemy_attacks = true
	place(Vector2(5.15, 5.35))
	await frames(2)
	var saved_position := game.player.position
	var saved_hp := game.player.hp
	var written: Dictionary = game.save_now()
	verify(written.ok, "central SaveStore writes the isolated session " + written.get("error", ""))
	var record: Dictionary = game._save_store.read()
	verify(record.ok, "central SaveStore reads the isolated session " + record.get("error", ""))
	if record.ok:
		verify(record.state.world.id == game.world_definition.id, "published save carries the world ID")
		var changed_world: Dictionary = record.state.duplicate(true)
		changed_world.world.id = &"some_other_world"
		verify(game._snapshot.validate(changed_world).error == "SNAPSHOT_WORLD_ID_INVALID", "foreign world ID is rejected")
		changed_world.world.erase("id")
		verify(game._snapshot.validate(changed_world).error == "SNAPSHOT_WORLD_ID_INVALID", "untagged save is rejected by the new world")
		var legacy_snapshot = preload("res://snapshot.gd").new()
		verify(legacy_snapshot.validate(record.state).error == "SNAPSHOT_WORLD_ID_INVALID", "legacy validator rejects the independent world save")
		changed_world = record.state.duplicate(true)
		changed_world.world.current_region = &"oak"
		verify(not game._snapshot.validate(changed_world).ok, "old region is rejected inside a tagged save")
		await authoring_round_trip(record.state)
		var continued := game._replace_session(&"resume", record.state) as World
		verify(continued != null and continued.load_result.ok, "central snapshot restores the region")
		if continued != null:
			game = continued
			verify(game.player.position.distance_to(saved_position) < 0.001 and game.player.hp == saved_hp, "player progress and ground position restore")
			verify(game.progression.state == record.state.extensions[&"progression"], "central progression ledger survives the replacement")
			verify(absf(terrain.height_at(game.player.position) - terrain.height_at(saved_position)) < 0.001, "height restores from the authored terrain")
			verify(wolf(0).hp == record.state.combat.threats[-3].hp, "wolf encounter progress restores")
			verify(game.save_directory == scratch, "resume stays in the isolated test directory")
			verify(game.world_definition.id == &"carlos_surface" and game.stream.loaded.keys() == [Terrain.ID], "session replacement retains the active world")
	await verify_loot_and_progression()
	if DisplayServer.get_name() != "headless":
		await capture()
	finish()


func key_tap(key: Key) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = key
		event.physical_keycode = key
		event.pressed = pressed
		Input.parse_input_event(event)
		await frames(1)


func pad_tap(button: JoyButton) -> void:
	game._pad_focus = true
	for pressed in [true, false]:
		var event := InputEventJoypadButton.new()
		event.button_index = button
		event.pressed = pressed
		event.device = 0
		game._input(event)
		await frames(1)


func verify_interface() -> void:
	var hud := game.hud
	verify(hud.appearance.theme == game.world_definition.interface_theme and game.atlas.appearance == hud.appearance, "presentation is supplied by the active world")
	verify(hud._market == null and not hud._dock_buttons.has(&"guild") and not hud._dock_buttons.has(&"mount"), "legacy world controls are absent")
	for button in hud._dock_buttons.values():
		verify(button.icon == null and not button.text.is_empty(), "the review dock is text only")
	verify(hud._health.value == game.player.hp and hud._stamina_bar.value == game.combat.resources.state.stamina and hud._mana_bar.value == game.combat.resources.state.mana, "HUD retains the three authoritative resources")
	await key_tap(KEY_I)
	verify(game.equipment.is_open() and game.equipment._items.item_count > 0 and game.equipment._buy_button == null, "keyboard opens player inventory without vendor stock")
	await key_tap(KEY_ESCAPE)
	await key_tap(KEY_M)
	verify(game.atlas.is_open() and game.atlas._heading.text == "خريطة " + game.world_definition.display_name, "keyboard opens the active world atlas")
	await key_tap(KEY_ENTER)
	verify(game._pad_menu.root == game.atlas._overlay and game.atlas._picker.item_count == 1, "keyboard navigates the scoped atlas")
	game.atlas._journal_button.pressed.emit()
	verify(game.atlas._heading.text.ends_with("الاكتشافات") and game.atlas._picker.item_count == 1, "the journal skips empty sections and shows the active discovery")
	game.atlas._journal_button.pressed.emit()
	verify(game.atlas._heading.text == "خريطة " + game.world_definition.display_name, "the journal returns to the active map")
	await key_tap(KEY_ESCAPE)
	await key_tap(KEY_C)
	verify(game.progression_panel.is_open(), "keyboard opens character progression")
	await key_tap(KEY_ESCAPE)
	await key_tap(KEY_ESCAPE)
	verify(game.session_menu.is_open() and game.session_menu._title.text == game.world_definition.display_name, "keyboard pause title comes from the world")
	await key_tap(KEY_ENTER)
	verify(not game.session_menu.is_open(), "keyboard can confirm resume")

	await pad_tap(JOY_BUTTON_BACK)
	verify(game.atlas.is_open() and game._pad_menu.root == game.atlas._overlay, "Xbox View opens the active atlas")
	var atlas_focus := game._pad_menu.current
	await pad_tap(JOY_BUTTON_DPAD_UP)
	verify(is_instance_valid(game._pad_menu.current) and atlas_focus != game._pad_menu.current, "Xbox D-pad moves focus within the atlas")
	await pad_tap(JOY_BUTTON_B)
	verify(not game.atlas.is_open(), "Xbox B dismisses the atlas")
	await pad_tap(JOY_BUTTON_Y)
	verify(game.equipment.is_open() and game._pad_menu.root == game.equipment._overlay, "Xbox Y opens the equipment list")
	await pad_tap(JOY_BUTTON_B)
	await pad_tap(JOY_BUTTON_DPAD_UP)
	verify(game.progression_panel.is_open(), "Xbox D-pad opens progression during play")
	await pad_tap(JOY_BUTTON_B)
	await pad_tap(JOY_BUTTON_START)
	verify(game.session_menu.is_open() and game._pad_menu.current == game.session_menu._resume, "Xbox Menu opens pause with safe focus")
	game.session_menu._settings.pressed.emit()
	await frames(1)
	verify(game.controller_settings.is_open() and not game.controller_settings._rows.has(&"mount") and not game.controller_settings._rows.has(&"talk"), "settings omit commands for absent content")
	await pad_tap(JOY_BUTTON_B)
	verify(not game.controller_settings.is_open() and game.session_menu.is_open(), "Xbox B returns from settings to pause")
	await pad_tap(JOY_BUTTON_A)
	verify(not game.session_menu.is_open(), "Xbox A confirms resume without leaking an attack")
	game._leave_controller()


func verify_loot_and_progression() -> void:
	var checkpoint: Dictionary = game._snapshot.capture(game)
	game.player.position = game.authoring_start
	game.player.velocity = Vector2.ZERO
	game.combat.test_enemy_motion = true
	game.combat.test_enemy_attacks = true
	var hide_before: int = game.trade.player[&"hide"]
	for index in range(3):
		var threat := wolf(index)
		place_wolf(index, game.player.position + Vector2(16 + index, 0))
		game.combat._damage(threat, threat.actor, int(threat.hp), &"sword", game.player.position)
		game.combat.collect_loot()
	verify(game.trade.player[&"hide"] > hide_before and game.hud._pickup_receipt, "wolf loot is credited and the pickup notice remains visible")
	await key_tap(KEY_I)
	for index in range(3):
		game.equipment._category_button.pressed.emit()
	verify(game.equipment._listed.has(&"hide"), "the inventory exposes collected loot in its materials category")
	await key_tap(KEY_ESCAPE)
	await frames(60)
	await key_tap(KEY_E)
	var quote := game.journey.level()
	var price := game.journey.level_cost()
	var blocker := game.soul_level_blocker()
	verify(game.buy_soul_level(quote, price), "existing progression spends earned souls at the active rest point: " + String(blocker))
	await key_tap(KEY_ESCAPE)
	verify(game.progression.spend_attribute(&"vitality"), "existing progression allocates a real attribute point")
	var copper: int = game.trade.player[&"copper"]
	verify(game.respec_attributes() and game.trade.player[&"copper"] == copper - 2, "respec preserves the established copper cost")
	var written: Dictionary = game.save_now()
	verify(written.ok, "world-specific progression and respec can be saved: " + written.get("error", ""))
	var saved: Dictionary = game._save_store.read()
	verify(saved.ok and saved.state.world.get("rest_fees", 0) == 2, "the saved world accounts for paid respec fees")
	if saved.ok:
		var progressed := game._replace_session(&"resume", saved.state) as World
		verify(progressed != null and progressed.journey.level() == quote + 1 and progressed.trade.player[&"copper"] == copper - 2, "reload restores the purchased level and paid respec")
		if progressed != null: game = progressed
	var reset := game._replace_session(&"resume", checkpoint) as World
	verify(reset != null, "the prior save without rest fees still loads")
	if reset != null: game = reset


func authoring_round_trip(source: Dictionary) -> void:
	var world := game.world_definition
	var region := world.region(world.entry_region)
	var original: PackedScene = region.authored_scene
	var catalog := world.asset_catalog
	var before_bytes := FileAccess.get_file_as_bytes(game.save_directory.path_join("world.carlos"))
	verify(not before_bytes.is_empty(), "player save is a separate existing file")
	verify(world.authored_region_for(original.resource_path) == region, "editor finds the region by its registered scene")
	verify(world.authored_region_for("res://world_blockout/authoring/oak_patch.tscn") == null, "unregistered legacy patch is outside the active world")
	var assets := catalog.entries()
	verify(assets.size() == 118 and not catalog.allows_yaw("H01"), "world catalog includes existing assets with directional yaw policy")
	var rock_path := ""
	for row in assets:
		if row.id == "Limestone_01" and row.yaw: rock_path = row.scene
	verify(not rock_path.is_empty(), "world catalog exposes a rotatable solid")
	if rock_path.is_empty(): return
	var authored := original.instantiate() as Patch
	var editor_terrain := Terrain.new(region)
	authored.configure_projection(editor_terrain, catalog, region)
	verify(authored.authoring_area() == region.authoring_bounds, "edit bounds belong to the registered region")
	var displaced := region.duplicate()
	var translation := Vector2(1400, -760)
	displaced.bounds = Rect2(region.bounds.position + translation, region.bounds.size)
	displaced.authoring_bounds = Rect2(0, 0, 210, 170)
	var translated := Terrain.new(displaced)
	var probe: Vector2 = region.bounds.get_center()
	verify(not translated.contains(probe) and translated.contains(probe + translation), "projection takes bounds from an independent definition")
	verify(translated.project(probe + translation).is_equal_approx(editor_terrain.project(probe) + translation), "40 degree projection follows the region origin without refitting")
	authored.configure_projection(translated, catalog, displaced)
	verify(authored.authoring_area() == displaced.authoring_bounds, "authoring uses the supplied region extent")
	authored.configure_projection(editor_terrain, catalog, region)
	var props := authored.get_node("Props")
	var baseline := props.get_child_count()
	var oak := props.get_node("Oak_01") as Node2D
	var house := props.get_node("H01") as Node2D
	oak.position = source.player.position - region.bounds.position
	house.position += Vector2(10, 10)
	house.rotation = deg_to_rad(15.0)
	verify(not authored.is_valid(), "an unsupported yaw on an upright single-view house is flagged")
	house.rotation = 0.0
	var grass := props.get_node("Grass_01")
	props.remove_child(grass)
	grass.free()
	var addition := load(rock_path).instantiate() as Node2D
	props.add_child(addition, true)
	addition.position = Vector2(440, 360)
	addition.rotation = deg_to_rad(35.0)
	addition.owner = authored
	var placed_name := addition.name
	var packed := PackedScene.new()
	verify(packed.pack(authored) == OK, "pack moved props, removed grass and added a rotated rock")
	verify(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(authoring_scratch)) == OK, "designer scenes use a separate fixture directory")
	var path := authoring_scratch.path_join("edited_placements.tscn")
	verify(ResourceSaver.save(packed, path) == OK, "Godot saves the edited placement scene outside player saves")
	authored.free()
	var loaded: PackedScene = load(path)
	var restored := loaded.instantiate() as Patch
	var restored_props := restored.get_node("Props")
	var edited_terrain := Terrain.new(region)
	restored.configure_projection(edited_terrain, catalog, region)
	verify(restored.is_valid() and restored_props.get_child_count() == baseline, "edited placement scene reloads with its geometry")
	verify(not restored_props.has_node("Grass_01") and restored.solid_shapes(region.bounds.position).size() == 63, "removed scatter and added solid survive reopening")
	verify(restored_props.get_node("Oak_01").position == source.player.position - region.bounds.position, "moved circular footprint persists")
	edited_terrain.authored_shapes = restored.solid_shapes(region.bounds.position)
	var rock := restored_props.get_node(NodePath(placed_name)) as Prop
	verify(is_equal_approx(rock.rotation, deg_to_rad(35.0)), "authored yaw persists")
	var world_foot: Vector2 = region.bounds.position + rock.position
	var used_shape: Dictionary = edited_terrain.authored_shapes[-1]
	var collision_pose: Transform2D = used_shape.transform
	verify(collision_pose.origin.is_equal_approx(world_foot) and is_equal_approx(collision_pose.get_rotation(), rock.rotation), "rotated collision remains registered to the ground")
	verify(not edited_terrain.clear_placement(world_foot, 0.0), "placement uses the saved solid")
	root.add_child(restored)
	rock.set_profile(2)
	var body: Sprite2D = rock.get("_body")
	var shadow: Sprite2D = rock.get("_shadow")
	var ground_axis := Vector2(cos(rock.rotation), sin(rock.rotation) * Terrain.SIN_PITCH)
	var body_axis := rock.transform.basis_xform(body.transform.x) / catalog.pixel_scale
	var shadow_axis := rock.transform.basis_xform(shadow.transform.x) / (2.0 * catalog.pixel_scale)
	verify(body_axis.is_equal_approx(ground_axis) and shadow_axis.is_equal_approx(ground_axis), "body and night shadow use the 40 degree ground transform")
	var image_rect: Rect2 = rock.get("image_rect")
	var layer_offset := Terrain.projected_yaw(rock.rotation) * (image_rect.position * catalog.pixel_scale)
	var expected_body: Vector2 = edited_terrain.project(world_foot) - region.bounds.position + layer_offset
	verify(body.global_position.is_equal_approx(expected_body), "body and collision share the sampled terrain anchor")
	var shadow_offsets: PackedVector2Array = rock.get("shadow_offsets")
	var expected_shadow: Vector2 = edited_terrain.project(world_foot) - region.bounds.position + Terrain.projected_yaw(rock.rotation) * (shadow_offsets[2] * catalog.pixel_scale)
	verify(shadow.global_position.is_equal_approx(expected_shadow) and shadow.texture != null, "night shadow follows the same sampled terrain anchor")
	await frames(2)
	var query := PhysicsPointQueryParameters2D.new()
	query.position = rock.position
	query.collision_mask = 1
	verify(not restored.get_world_2d().direct_space_state.intersect_point(query, 1).is_empty(), "Godot physics sees the restored solid")
	verify(FileAccess.get_file_as_bytes(game.save_directory.path_join("world.carlos")) == before_bytes, "editing and reopening placements does not change the player save")
	verify(not edited_terrain.clear_placement(source.player.position, 7.0), "moved tree covers the saved point")
	var recovered := Resume.recover(source, game.stream.definitions, edited_terrain)
	verify(recovered.ok and recovered.moves > 0 and edited_terrain.clear_placement(recovered.state.player.position, 7.0), "central restore relocates a save affected by an authored circle")
	restored.free()


func capture() -> void:
	var destination := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):
			destination = arg.trim_prefix("--output=")
	if destination.is_empty():
		return
	game.combat.test_enemy_motion = true
	game.combat.test_enemy_attacks = true
	game.player.position = Terrain.START
	for index in range(3):
		place_wolf(index, wolf(index).home)
	await frames(190)
	for profile in [0, 1, 2]:
		game.clock.hours = [10.0, 18.0, 22.0][profile]
		await frames(3)
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		verify(image.save_png(destination + "/" + Terrain.PROFILES[profile] + ".png") == OK, "capture %s" % Terrain.PROFILES[profile])


func finish() -> void:
	print("CARLOS_ART_IDENTITY_01C " + JSON.stringify({"checks":checks, "errors":errors, "measurements":measurements}))
	quit(0 if errors.is_empty() else 1)
