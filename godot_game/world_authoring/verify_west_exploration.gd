extends SceneTree

const Game := preload("res://game.tscn")
const West := preload("res://world/central_west_layout.gd")
const Routes := preload("res://horse_routes.gd")
const Journey := preload("res://journey_state.gd")
const Store := preload("res://save_store.gd")
var checks := 0
var errors: Array[String] = []

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, detail: String) -> bool:
	checks += 1
	if not ok: errors.append(detail)
	return ok

func world(saved := {}) -> Node:
	var game := Game.instantiate()
	game.boot_mode = &"fresh" if saved.is_empty() else &"resume"
	game.character_id = "west-production-contract"
	game.persistence_enabled = false
	game.incoming_snapshot = saved
	root.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	game.clock.set_process(false)
	return game

func run() -> void:
	var game := world()
	var walkable := [West.MEADOW_PATH, West.FIELD_PATH, West.GLADE_PATH]
	for path: Array in walkable:
		for index in range(1, path.size()):
			check(Routes.segment_clear(West.ORIGIN + path[index - 1], West.ORIGIN + path[index], 7.0),
				"walkable leg %d at %s" % [index, path[index]])
	game.stream.ensure_region(West.REGION)
	await physics_frame
	await physics_frame
	var patch: Node2D = game._authored_patches[West.REGION]
	var house := patch.get_node("Props/ReedFieldHouse")
	var sill: Vector2 = house.get_node("Door").global_position
	var foundation: Vector2 = house.get_node("Solid/Footprint").global_position
	check(Routes.segment_clear(sill, sill, 7.0) and not Routes.segment_clear(foundation, foundation, 0.0),
		"Reed doorway stays accessible and its footprint blocks navigation")
	check(house.get_node("CastShadow").visible and house.get_node("ContactShadow").visible
		and patch.y_sort_enabled and patch.get_node("Props").y_sort_enabled, "house shadows and actor y-sort")
	var morning: float = game.clock.hours
	game._west_life.present(sill, game.clock.daylight(), 1.0 / 60.0)
	check(not house.get_node("Windows").visible, "unlit house at day")
	game.clock.advance_step((21.0 - morning) * 20.0)
	game._west_life.present(sill, game.clock.daylight(), 1.0 / 60.0)
	check(house.get_node("Windows").visible, "the advancing world clock lights the house")
	game.clock.hours = morning # Resume the save fixture with its unchanged economy clock.

	var home: Vector2 = patch.get_node("Encounters/MeadowWolf").global_position
	var wolf: Dictionary = game.combat.extra_threats.back()
	check(wolf.id == West.WOLF and wolf.home == home and Routes.segment_clear(home, home, 12.0),
		"editor encounter position is the valid live home")
	check(home.distance_to(Vector2(-560, 295)) > 180.0 and home.distance_to(game._west_tally.position) > 160.0,
		"normal road and spring lie outside wolf detection")
	game.lifecycle.advance(game.clock.hours, Vector2(500, 300))
	check(wolf.hp > 0 and is_instance_valid(wolf.actor), "existing lifecycle populates west")

	var tally: Vector2 = game._west_tally.position
	game.player.position = Vector2(-370, 300)
	check(not game._discover_west_tally() and West.TALLY not in game.discovered, "the road cannot claim the spring relic")
	game.player.position = tally + Vector2(15, 6)
	check(not game._modal_open() and game._west_tally_reachable(), "optional site reachable outside combat")
	game._interact()
	check(game.adventure_bag.state.finds.get(West.TALLY, 0) == 1 and West.TALLY in game.discovered,
		"inspection grants exactly one collectible and records the discovery")
	check(not game._discover_west_tally(), "a repeat interaction cannot duplicate the collectible")
	game.hud._toast_card.hide()
	game.hud.update_discovery(0.1, false)
	check(not game.hud._discovery_card.visible, "discovery deferred during combat or menu")
	game.hud.update_discovery(0.1, true)
	check(game.hud._discovery_card.visible and game.hud._discovery.text.contains(West.TALLY_NAME),
		"quiet gameplay shows the short discovery receipt")
	game.hud.update_discovery(0.1, false)
	check(not game.hud._discovery_card.visible, "entering combat or menu immediately hides the receipt")

	# Defeat and collection exercise the normal soul settlement and ground custody.
	var before: int = game.journey.state.essence
	game.player.position = home + Vector2(26, 0)
	check(game.combat.damage_threat(wolf, wolf.actor, 100, &"sword") and wolf.hp == 0, "west wolf can be defeated")
	check(game.journey.state.essence > before and wolf.loot, "souls settle immediately while physical loot remains on ground")
	var awarded: int = game.journey.state.essence
	game._interact()
	check(not wolf.loot and game.journey.state.essence == awarded, "native interaction collects material without awarding souls again")

	var camp: Vector2 = Journey.POINTS.oak.position
	game.player.position = camp
	game.rest_panel.open()
	game.stream.ensure_region(&"forest")
	var bear: Dictionary = game.combat.threats[1]
	check(is_instance_valid(bear.actor) and game.combat.damage_threat(bear, bear.actor, 100, &"sword"),
		"additional legitimate settlement funds the first level")
	check(game.buy_soul_level(1, game.journey.level_cost()), "a valid purchase creates two points")
	game.rest_panel.close()
	for tier in 3:
		game._set_slice_quality(tier)
		game.player.position = Vector2(-166, 306)
		game.progression_panel.toggle()
		game.progression_panel._body.get_child(1).pressed.emit()
		check(game.progression_panel._confirm.disabled and not game.progression_panel._preview.text.is_empty()
			and not game.progression.spend_attribute(&"strength") and game.progression.attribute_points() == 2,
			"tier %d keeps remote previews and rejects mutations" % tier)
		game.progression_panel.close()
	game.player.position = camp
	check(game.progression.spend_attribute(&"strength") and game.progression.attribute_points() == 1,
		"near a safe flame exactly one point is spent")
	game.player.position = Vector2(-166, 306)
	check(not game.respec_attributes() and game.progression.attribute_rank(&"strength") == 1,
		"remote reset cannot change ranks")

	game._update_context()
	var save := Store.new(game._snapshot.validate, "user://saves/tests/west-exploration")
	var state: Dictionary = game._snapshot.capture(game)
	var invalid := state.duplicate(true)
	invalid.world.discovered.erase(West.TALLY)
	check(not game._snapshot.validate(invalid).ok, "reward without corresponding discovery rejected")
	var written: Dictionary = save.write(state)
	if check(written.ok, "save writes: " + written.error):
		var loaded: Dictionary = save.read()
		if check(loaded.ok, "read written save"):
			var resumed := world(loaded.state)
			check(resumed.load_result.ok and resumed.player.position == game.player.position
				and resumed.progression.attribute_points() == 1 and West.TALLY in resumed.discovered
				and resumed.adventure_bag.state.finds.get(West.TALLY, 0) == 1,
				"load restores west position, discovery, unique custody and unused point")
			resumed.free()
	game.free()
	await process_frame
	print("CARLOS_P9_WEST_EXPLORATION ", JSON.stringify({"checks": checks, "errors": errors}))
	quit(0 if errors.is_empty() else 1)
