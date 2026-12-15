extends SceneTree
const Game := preload("res://game.tscn")
const Routes := preload("res://horse_routes.gd")
const Store := preload("res://save_store.gd")
const Fixture := "res://world/owner/p8_gate_oak_test.tscn"
const Start := Vector2(1178, 335)
const End := Vector2(1342, 335)
var checks := 0
var issues: Array[String] = []

func _initialize() -> void:
	call_deferred("_run")

func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		issues.append(label)

func _new_game(state := {}) -> Node:
	var game := Game.instantiate()
	game.boot_mode = &"fresh" if state.is_empty() else &"resume"
	game.character_id = "p8-gate-production"
	game.persistence_enabled = false
	game.incoming_snapshot = state
	root.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	game.clock.set_process(false)
	return game

func _run() -> void:
	var arguments := OS.get_cmdline_user_args()
	if arguments.size() != 1 or not arguments[0] in ["validate-rejected", "play"]:
		quit(2)
		return
	var resource := load(Fixture) as PackedScene
	var patch := resource.instantiate()
	if arguments[0] == "validate-rejected":
		var warnings: PackedStringArray = patch._get_configuration_warnings()
		check(not patch.is_valid() and warnings.size() > 0, "the misplaced fence must be rejected")
		check(Array(warnings).any(func(warning: String) -> bool: return warning.contains("GateFence")), "warning must name GateFence")
		patch.free()
		_finish({"warnings":warnings})
		return
	check(patch.is_valid() and patch.footprints().size() == 3, "all three templates validate")
	patch.free()
	var game := _new_game()
	check(game.stream.ensure_region(&"oak") and game._authored_patches.has(&"oak"), "registered Oak patch mounts")
	if not game._authored_patches.has(&"oak"):
		_finish({})
		return
	await physics_frame
	await physics_frame
	var live: Node2D = game._authored_patches[&"oak"]
	check(not live.get_node("EditorReference").visible, "editor ground is hidden on the live scene")
	var placements := {}
	for prop in live.get_node("Props").get_children():
		var collision: CollisionShape2D = prop.get_node("Solid/Footprint")
		var art: Sprite2D = prop.get_node("Art")
		placements[prop.name] = [prop.global_position.x,prop.global_position.y]
		check(art.is_visible_in_tree() and art.texture != null, "%s art visible" % prop.name)
		check(not Routes.segment_clear(collision.global_position,collision.global_position,0.0), "%s blocks offline navigation" % prop.name)
		var point := PhysicsPointQueryParameters2D.new()
		point.position = collision.global_position
		point.collision_mask = 1
		var hits := live.get_world_2d().direct_space_state.intersect_point(point)
		check(hits.any(func(hit: Dictionary) -> bool: return hit.collider == collision.get_parent()), "%s is a live collision body" % prop.name)
		check(hits.size() == 1, "%s has no overlapping legacy collider at its center" % prop.name)
	var route := Routes.new().path(Start,End)
	check(route.size() >= 2 and route[0] == Start and route[-1] == End, "navigation joins marked endpoints")
	check(Routes.segment_clear(Start,End,10.0), "straight horse clearance")
	var pose: Transform2D = game.player.global_transform
	pose.origin = Start
	game.player.collision_mask = 1
	check(not game.player.test_move(pose,End-Start), "walking body sweeps clear")
	game.player.position = End
	game._update_context(false)
	var store := Store.new(game._snapshot.validate, "user://saves/tests/p8-gate-production")
	check(store.write(game._snapshot.capture(game)).ok, "SaveStore wrote the crossed position")
	var read := store.read()
	check(read.ok, "SaveStore read the crossed position")
	if read.ok:
		game.free()
		await process_frame
		game = _new_game(read.state)
		check(game.load_result.ok and game.player.position == End, "world resumes at the crossed position")
		game.free()
	else:
		game.free()
	_finish({"placements":placements, "route_points":route.size(), "corridor_px":Start.distance_to(End)})

func _finish(details: Dictionary) -> void:
	print("P8_GATE_CLOSE_PATCH ", JSON.stringify({"checks":checks,"errors":issues,"details":details}))
	quit(0 if issues.is_empty() else 1)
