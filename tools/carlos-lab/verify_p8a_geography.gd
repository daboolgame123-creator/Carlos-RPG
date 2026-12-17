extends "res://verify_cave_guardian.gd"
## P8A: real PackedScenes, swept player bodies, atlas/discovery and both portals.
## Terrain-only mask isolates route design before the P8C encounter pass.
const Routes = preload("res://horse_routes.gd")
const Mount = preload("res://mount.gd")
const Trail = preload("res://world/hollow_waytrail.gd")
const STAND = Vector2(2036, 306)
const SPRING = Vector2(2666, 190)
const POOL = Vector2(2357, 950)
const VILLAGE = Vector2(306, 306)
const TO_FOREST = [
	VILLAGE, Vector2(340,305), Vector2(560,306), Vector2(715,302),
	Vector2(994,312), Vector2(1216,302), Vector2(1472,306),
	Vector2(1536,306), Vector2(1600,306), Vector2(1732,300),
	Vector2(1876,305), STAND
]
const TO_SPRING = [
	STAND, Vector2(2096,306), Vector2(2251,302), Vector2(2530,312),
	Vector2(2666,306), SPRING
]
const TO_HOLLOW = [
	STAND, Vector2(2036,430), Vector2(2036,576), Vector2(2036,684), Vector2(1990,740)
]
const PUBLIC_FROM_FORK = [
	Vector2(1990,740), Vector2(2074,808), Vector2(2150,876),
	Vector2(2312,908), Vector2(2466,882), Cave.OUTSIDE_PORTAL
]
const WATCH_SPUR = [Vector2(1990,740), Vector2(1865,753), Vector2(1775,823)]
const REJOIN = [
	Vector2(1879,930), Vector2(1945,922), Vector2(2030,893), Vector2(2074,808)
]
const BOSS_APPROACH = [
	Cave.ARRIVAL, Cave.ORIGIN + Vector2(480,400), Cave.ORIGIN + Vector2(352,400),
	Cave.ORIGIN + Vector2(352,176), Cave.ORIGIN + Vector2(224,176),
	Cave.ORIGIN + Vector2(180,176)
]
var rows: Array[Dictionary] = []
var results: Dictionary = {}
var rendered := false
var out := ""


func setup(n: Node) -> void:
	n.player.collision_mask = 1
	n._activate_player_camera()
	n._update_context()
	await physics_frame
	await physics_frame


func load_surroundings(n: Node) -> bool:
	for attempt in 240:
		n.stream.update_position(n.player.position)
		var ready := true
		for id in n.stream._wanted:
			if not n.stream.loaded.has(id): ready = false
		if ready:
			await physics_frame
			return true
		OS.delay_msec(2)
		await physics_frame
	return false


func camera(n: Node, tag: String) -> void:
	n._sync_camera_frame()
	n._camera.reset_smoothing()
	n._camera.force_update_scroll()
	if rendered:
		await RenderingServer.frame_post_draw
	else:
		await process_frame
	var tr: Transform2D = n.get_canvas_transform()
	var view: Rect2 = n.get_viewport_rect()
	var reference: Vector2 = n.player.global_position
	var position_ok := view.has_point(tr * reference) and view.has_point(tr * (reference + Vector2(0,-44)))
	expect(position_ok and n._camera.is_current() and n._camera.zoom == Vector2.ONE, tag + " camera foot and head visible")
	if rendered and not out.is_empty():
		var image := root.get_texture().get_image()
		expect(image != null and image.save_png(out.path_join(tag + ".png")) == OK, tag + " real game screenshot")


func route_length(path: Array) -> float:
	var distance := 0.0
	for leg in range(1, path.size()):
		distance += path[leg - 1].distance_to(path[leg])
	return distance


func traverse(n: Node, path: Array, tag: String, clear_from_scene := true) -> bool:
	if n.player.position.distance_to(path[0]) > 0.09:
		expect(false, tag + " bad start " + str(n.player.position))
		return false
	var radius: float = n.player.get_child(0).shape.radius
	var tested := 0
	for leg in range(1, path.size()):
		var start: Vector2 = path[leg-1]
		var end: Vector2 = path[leg]
		if clear_from_scene:
			# P5D4 production start: diameter of largest traveler plus 2.
			expect(Routes.segment_clear(start, end, radius + 1.0), tag + " clearance " + str(end))
		var steps := maxi(1, ceili(start.distance_to(end) / (4.0 if n.player.mounted else 1.8)))
		for i in range(1, steps + 1):
			n.stream.update_position(n.player.position)
			var loaded := true
			for id in n.stream._wanted:
				if not n.stream.loaded.has(id): loaded = false
			if not loaded and not await load_surroundings(n):
				expect(false, tag + " terrain did not stream")
				return false
			var point := start.lerp(end, float(i) / steps)
			var hit: KinematicCollision2D = n.player.move_and_collide(point - n.player.position)
			if hit != null or n.player.position.distance_to(point) > 0.09 or not n.stream.contains_loaded_point(n.player.position):
				expect(false, "%s blocked/unloaded at %s (actual %s)" % [tag, point, n.player.position])
				return false
			n.mount.sync()
			n._update_context()
			tested += 1
			# This sweep is against static terrain; the viewport snapshots
			# are at landmarks, not a recording of every synthetic substep.
			# The real keyboard/cave cases still advance their normal frames.
			if not rendered or i % 12 == 0 or i == steps:
				await physics_frame
	rows.append({"name":tag, "distance":route_length(path), "sweeps":tested, "diameter":radius*2.0, "mounted":n.player.mounted})
	expect(true, tag + " complete")
	return true


func blocks(n: Node, from: Vector2, delta: Vector2, tag: String) -> void:
	n.player.position = from
	await physics_frame
	var hit: KinematicCollision2D = n.player.move_and_collide(delta)
	expect(hit != null and n.player.position.distance_to(from) < delta.length()-2.0, tag + " physically blocked")
	n.player.position = from


func keyboard(n: Node, tag: String, expected: float) -> void:
	n.player.position = Vector2(986,310)
	n.mount.sync()
	await setup(n)
	var origin: Vector2 = n.player.position
	Input.action_press(&"move_right")
	await step(n,30)
	Input.action_release(&"move_right")
	var travelled: float = n.player.position.distance_to(origin)
	expect(absf(travelled - expected * 0.5) < 0.7 and absf(n.player.position.y-origin.y) < 0.4, tag + " expected native half-second input displacement " + str(travelled))
	expect(n.stream.contains_loaded_point(n.player.position), tag + " input remained on live terrain")
	results[tag] = travelled


func enter(n: Node, cave: bool) -> void:
	# Exercise the public interaction action, without setting a teleport or
	# changing the loading rules. The rendered variant also runs native fades.
	var event := InputEventKey.new()
	event.physical_keycode = KEY_E
	event.pressed = true
	n._unhandled_input(event)
	await step(n,1)
	for i in range(360):
		if n._cave_loading_phase == 0: break
		n._poll_cave_loading()
		if rendered:
			await RenderingServer.frame_post_draw
		await process_frame
	var id: StringName = Cave.REGION_ID if cave else &"hollow"
	expect(n.player.position == (Cave.ARRIVAL if cave else Cave.RETURN_POINT) and n.current_region == id and n.stream.loaded.has(id), "E arrives at native " + str(id))


func finish() -> void:
	var proof := {"checks":checks,"errors":errors,"routes":rows,"metrics":results,"rendered":rendered}
	var summary := JSON.stringify(proof)
	if not out.is_empty():
		var output := FileAccess.open(out.path_join("geography.json"), FileAccess.WRITE)
		if output != null: output.store_line(summary)
	print("CARLOS_P8A_GEOGRAPHY ", summary)
	quit(0 if errors.is_empty() else 1)


func run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="): out = arg.trim_prefix("--output=")
	rendered = "--render-proof" in OS.get_cmdline_user_args()
	if OS.get_environment("CARLOS_P8A_TEST") != "1" or DirAccess.dir_exists_absolute(ProjectSettings.globalize_path("user://saves")):
		expect(false, "fresh isolated Godot user root required")
		finish()
		return
	if rendered and (DisplayServer.get_name() == "headless" or out.is_empty()):
		expect(false, "render proof requires a real renderer and output directory")
		finish()
		return
	if not out.is_empty(): DirAccess.make_dir_recursive_absolute(out)
	var n := game()
	expect(ProjectSettings.get_setting("display/window/size/viewport_width") == 640 and ProjectSettings.get_setting("display/window/size/viewport_height") == 360 and ProjectSettings.get_setting("physics/common/physics_ticks_per_second") == 60, "P5 reference viewport and physics rate")
	var ids := PackedStringArray()
	for region in n.stream.atlas_regions(): ids.append(str(region.id))
	expect(n.stream.definitions.size() == 6 and ids == PackedStringArray(["oak", "forest", "willow", "hollow", "wind", "central_west"]),
		"keep all P8 surface regions and atlas order, and register the western extension")
	expect(n._snapshot.validate(n._snapshot.capture(n)).ok, "fresh snapshot valid")
	await keyboard(n,"native_walk",n.progression.walk_speed() * n.Weapons.ground_speed_factor(n.armory.equipped_load()))
	n.player.position = VILLAGE
	await setup(n)
	await camera(n,"village")
	if not await traverse(n,TO_FOREST,"foot-village-forest"): finish(); return
	expect(n.current_region == &"forest" and &"forest" in n.discovered, "foot crossed into forest")
	if not await traverse(n,TO_SPRING,"foot-bridge-spring"): finish(); return
	expect(&"spring" in n.discovered and &"bridge" in n.discovered, "bridge and spring discover naturally")
	await camera(n,"spring")
	await blocks(n,Vector2(2296,306),Vector2(0,-52),"bridge rail and river")
	n.player.position = SPRING
	var spring_back := TO_SPRING.duplicate()
	spring_back.reverse()
	if not await traverse(n,spring_back,"foot-bridge-return"): finish(); return
	if not await traverse(n,TO_HOLLOW,"foot-ruins-hollow"): finish(); return
	expect(&"ruins" in n.discovered and n.current_region == &"hollow", "ruins approach and hollow seam")
	var chapter: Node2D = n.stream.loaded[&"hollow"].get_node_or_null("Waytrail")
	expect(chapter != null and chapter.get_script() == Trail and chapter.get_child_count() == 0, "shortcut is presentation-only, no obstacle")
	if chapter == null: finish(); return
	if not await traverse(n,WATCH_SPUR,"foot-watch-spur"): finish(); return
	var shortcut: Array[Vector2] = []
	for point: Vector2 in Trail.CENTERLINE:
		shortcut.append(chapter.to_global(point))
	var old_spur := WATCH_SPUR.duplicate()
	old_spur.reverse()
	old_spur.append(PUBLIC_FROM_FORK[1])
	var reverse_rejoin := REJOIN.duplicate()
	reverse_rejoin.reverse()
	old_spur.append_array(reverse_rejoin.slice(1))
	results["old_backtrack"] = route_length(old_spur)
	results["new_waytrail"] = route_length(shortcut)
	expect(results.new_waytrail < results.old_backtrack * 0.5, "waytrail gives meaningful shorter choice")
	var before: Dictionary = n._snapshot.capture(n)
	if not await traverse(n,shortcut,"foot-new-waytrail"): finish(); return
	await camera(n,"waytrail")
	expect(n.discovered.has(&"hollow_lookout") and n.discovered.has(&"hollow_ruins"), "both linked landmarks remain discoverable")
	expect(n._snapshot.validate(before).ok and n.world_audit().valid, "discovery preserves valid snapshot and audit")
	if not await traverse(n,REJOIN,"foot-rejoin"): finish(); return
	if not await traverse(n,PUBLIC_FROM_FORK.slice(1,4),"foot-pool-fork"): finish(); return
	var pool_fork: Vector2 = PUBLIC_FROM_FORK[3]
	if not await traverse(n,[pool_fork, POOL],"foot-quiet-pool"): finish(); return
	expect(&"hollow_pool" in n.discovered, "quiet Hollow side branch discovered by travel")
	await camera(n,"hollow-pool")
	await blocks(n,POOL,Vector2(0,80),"hollow water remains solid")
	if not await traverse(n,[POOL, pool_fork],"foot-pool-return"): finish(); return
	if not await traverse(n,PUBLIC_FROM_FORK.slice(3),"foot-cave-surface"): finish(); return
	await blocks(n,Cave.OUTSIDE_PORTAL,Vector2(0,-45),"closed cave gate")
	await camera(n,"cave-portal")
	await enter(n,true)
	if n.current_region != Cave.REGION_ID: finish(); return
	if not await traverse(n,BOSS_APPROACH,"foot-guardian-chamber",false): finish(); return
	expect(not guardian(n).is_empty() and n.player.position.distance_to(Cave.GUARDIAN_HOME)<75.0, "existing guardian approach, no encounter modification")
	await camera(n,"cave-chamber")
	var interior_back := BOSS_APPROACH.duplicate()
	interior_back.reverse()
	if not await traverse(n,interior_back,"foot-entrance-return",false): finish(); return
	if not await traverse(n,[Cave.ARRIVAL, Cave.EXIT_POINT - Vector2(0,16)],"foot-exit-reach",false): finish(); return
	await enter(n,false)
	expect(n._camera.limit_left == -960 and n._camera.limit_right == 3072 and n.world_audit().valid,
		"surface camera and audit restored after cave, including the new western bound")
	n.free()
	await process_frame
	n = game()
	await setup(n)
	expect(n.mount.grant_test_horse(), "fixture transfers existing horse only")
	n.player.position = Mount.HOME + Vector2(-28,0)
	await physics_frame
	expect(n.mount.toggle() and n.player.mounted, "real mount contract acquires 20 unit body")
	await keyboard(n,"native_horse",Mount.SPEED)
	n.player.position = VILLAGE
	n.mount.sync()
	await setup(n)
	if not await traverse(n,TO_FOREST,"horse-village-forest"): finish(); return
	if not await traverse(n,TO_HOLLOW,"horse-ruins-hollow"): finish(); return
	if not await traverse(n,WATCH_SPUR,"horse-watch-spur"): finish(); return
	if not await traverse(n,shortcut,"horse-new-waytrail"): finish(); return
	if not await traverse(n,REJOIN,"horse-rejoin"): finish(); return
	if not await traverse(n,PUBLIC_FROM_FORK.slice(1),"horse-cave-surface"): finish(); return
	await enter(n,true)
	expect(n.current_region == Cave.REGION_ID and not n.player.mounted and not n.mount.toggle() and n.mount.last_error == &"cave_horse", "portal leaves horse outside and rejects mount inside")
	var old_horse_position: Vector2 = n.mount.state.position
	expect(old_horse_position != n.player.position and not Cave.contains(old_horse_position), "horse is not teleported into cave")
	var state: Dictionary = n._snapshot.capture(n)
	expect(n._snapshot.validate(state).ok and n.world_audit().valid, "mounted trip preserves world and save integrity")
	var store := Store.new(n._snapshot.validate, "user://saves/tests/p8a-geography")
	var written: Dictionary = store.write(state)
	var readback: Dictionary = store.read()
	expect(written.ok and readback.ok and readback.get("state",{}) == state, "synthetic disk snapshot parity")
	n.free()
	await process_frame
	if readback.ok:
		n = game(readback.state)
		expect(n.load_result.ok and n.player.position == Cave.ARRIVAL and n.mount.state.position == old_horse_position, "resume keeps exact cave point and horse outside")
		expect(n._snapshot.capture(n) == state, "resume retains snapshot unchanged")
		n.free()
	await process_frame
	finish()
