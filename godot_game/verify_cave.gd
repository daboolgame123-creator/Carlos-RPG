extends SceneTree
const Scene = preload("res://game.tscn")
const Cave = preload("res://cave_interior.gd")
const Store = preload("res://save_store.gd")
const Codec = preload("res://save_codec.gd")
const Routes = preload("res://horse_routes.gd")
const Recovery = preload("res://recovery.gd")
var checks := 0
var errors: Array[String] = []
var evidence := {}
func _initialize() -> void: call_deferred("run")
func expect(ok: bool, label: String) -> void:
	checks += 1
	if not ok: errors.append(label)

func game(state := {}) -> Node:
	var n = Scene.instantiate()
	n.boot_mode = &"fresh" if state.is_empty() else &"resume"
	n.incoming_snapshot = state
	n.persistence_enabled = false
	root.add_child(n)
	n.set_process(false)
	n.set_physics_process(false)
	n.clock.set_process(false)
	return n

func walk(n: Node, target: Vector2) -> void:
	for i in range(480):
		var offset: Vector2 = target-n.player.position
		if offset.length() < 2.5: break
		n.player.drive(offset.normalized(),minf(n.progression.walk_speed(),offset.length()*60),1.0/60.0)
		await physics_frame
	expect(n.player.position.distance_to(target)<3.0,"physical path blocked: "+str(target))

func push(n: Node, direction: Vector2, speed := 180.0) -> void:
	for tick in 50:
		n.player.drive(direction,speed,1.0/60.0)
		await physics_frame

func atlas_check(n: Node, inside: bool) -> void:
	n._toggle_atlas()
	expect(n.atlas.is_open() and n.atlas._map._interior == inside,"atlas context")
	expect(n.atlas._map._player == n.player.position,"atlas shows false player location")
	if inside:
		expect(n.atlas._map._world == Cave.BOUNDS and n.atlas._listed.size() == 1,"interior plan missing")
		var marker: Vector2 = n.atlas._map._from_world(Cave.EXIT_POINT)
		expect(n.atlas._map._near_place(marker) == Cave.REGION_ID,"exit map marker not selectable")
		n.atlas._map._choose_near(marker)
		expect(n.atlas._selected == Cave.REGION_ID and n.atlas._detail.text.contains("E"),"exit details missing")
		n.atlas._map.zoom_by(1.25)
		expect(n.atlas._map._near_place(n.atlas._map._from_world(Cave.EXIT_POINT)) == Cave.REGION_ID,"zoom lost exit marker")
	else:
		expect(n.atlas._map._world.end.x < Cave.ORIGIN.x,"surface atlas expanded to detached coordinates")
	n.atlas.close()

func run() -> void:
	var n = game()
	var surface := Image.load_from_file(ProjectSettings.globalize_path("res://assets/regions/hollow.png"))
	var previous := Image.load_from_file(ProjectSettings.globalize_path("res://../engineering/evidence/godot07a4/baseline-hollow.png"))
	expect(surface.get_size() == previous.get_size(),"surface facade changed map dimensions")
	# Former exposed floor/corridor/crystals now have opaque mountain material.
	for point in [Vector2i(1064,168),Vector2i(1200,180),Vector2i(1307,146),Vector2i(1355,191),Vector2i(1120,220)]:
		expect(surface.get_pixelv(point) != previous.get_pixelv(point) and surface.get_pixelv(point).a == 1.0,"old recess/crystal sample survived: "+str(point))
	# The facade must not disturb the RNG-generated grove or neighboring content.
	for rect in [Rect2i(0,0,1536,48),Rect2i(0,48,885,246),Rect2i(1486,48,50,246),Rect2i(0,294,1536,282)]:
		expect(surface.get_region(rect).get_data() == previous.get_region(rect).get_data(),"facade altered exterior terrain outside its bounds")
	expect(n.stream.INTERIOR.bounds == Cave.BOUNDS,"interior definition mismatch")
	expect(n.stream.definitions.map(func(r): return r.id) == [&"oak",&"forest",&"willow",&"hollow",&"wind"],"exterior region roster or cave isolation changed")
	expect(Cave.contains_floor(Cave.ARRIVAL) and Cave.contains_floor(Cave.EXIT_POINT),"portal floor")
	expect(not Cave.contains_floor(Cave.ORIGIN+Vector2(16,16)),"solid area classified as floor")
	expect(not Routes.segment_clear(Vector2(2656,882),Vector2(2656,845)),"horse route crosses closed surface gate")
	n.stream.ensure_region(&"hollow")
	n.player.position = Cave.OUTSIDE_PORTAL
	n._update_context()
	n.mount.state.owner = &"player"
	n.mount.state.position = Cave.OUTSIDE_PORTAL+Vector2(24,0)
	n.mount.state.mode = &"follow"
	var horse_position: Vector2 = n.mount.state.position
	await physics_frame
	await push(n,Vector2.UP,240.0)
	expect(n.player.position.y >= 876 and n.current_region != Cave.REGION_ID,"surface gate crossed without E")
	n._interact()
	expect(n.player.position == Cave.ARRIVAL,"E at arch did not enter")
	expect(n.stream.loaded.size() == 1 and n.stream.loaded.has(Cave.REGION_ID),"surface terrain not unloaded")
	expect(n.current_region == Cave.REGION_ID and n._camera.limit_left == int(Cave.BOUNDS.position.x),"interior context/camera")
	expect(n.mount.state.position == horse_position and n.mount.state.mode == &"wait" and not n.mount.state.mounted,"horse did not remain outside")
	expect(not n.mount.set_following(true),"horse could follow into cave")
	expect(not n.mount.toggle(),"horse could mount in cave")
	await physics_frame
	for x in [394.0,480.0,566.0]:
		n.player.position = Cave.ORIGIN+Vector2(x,650)
		await push(n,Vector2.DOWN)
		expect(n.player.position.y <= Cave.ORIGIN.y+675.1,"walked through/around inner gate")
		expect(n.current_region == Cave.REGION_ID,"walking caused a transition")
	n.player.position = Cave.ARRIVAL
	atlas_check(n,true)
	n.player.position = Cave.ORIGIN+Vector2(480,400)
	n._interact()
	expect(Cave.contains(n.player.position),"E away from inner gate exited")
	var old_hour: float = n.clock.hours
	for hour in [8.0,12.0,22.0]:
		n.clock.hours = hour
		n._update_environment()
		expect(n._light.color == Cave.AMBIENT and n._cave_veil.visible and n._cave_player_light.enabled,"light depends on exterior hour")
	n.clock.hours = old_hour
	n._update_environment()
	await physics_frame
	await physics_frame
	await walk(n,Cave.ORIGIN+Vector2(480,400))
	# Drive sideways through a hall wall; the real character body must stop.
	for i in range(180):
		n.player.drive(Vector2.LEFT,n.progression.walk_speed(),1.0/60.0)
		await physics_frame
	expect(n.player.position.x >= Cave.ORIGIN.x+224 and Cave.contains_floor(n.player.position),"wall failed")
	await walk(n,Cave.ORIGIN+Vector2(480,400))
	var time_before: float = n.clock.hours
	for i in range(180):
		n._world_step(1.0/60.0,0.0)
	expect(n.clock.hours>time_before and n.world_audit().valid,"outside world did not advance or audit failed")
	n.player.velocity = Vector2.ZERO
	var state: Dictionary = n._snapshot.capture(n)
	var valid: Dictionary = n._snapshot.validate(state)
	expect(valid.ok,"interior save validation: "+str(valid.get("error","")))
	if valid.ok:
		var store = Store.new(n._snapshot.validate,"user://saves/tests/07a2")
		var written: Dictionary = store.write(state)
		expect(written.ok,"interior disk save failed")
		var readback: Dictionary = store.read()
		expect(readback.ok and readback.state == state,"interior disk parity")
		if readback.ok:
			var restored = game(readback.state)
			expect(restored.load_result.ok and restored._snapshot.capture(restored)==state,"interior resume parity")
			expect(restored._light.color==Cave.AMBIENT and restored.stream.loaded.has(Cave.REGION_ID),"interior resume presentation")
			restored._return_to_village()
			expect(restored.player.position==restored.SPAWN and restored._light.color==restored.clock.daylight() and not restored._cave_veil.visible,"defeat return")
			expect(restored.mount.state.position==horse_position,"defeat moved outside horse")
			restored.free()
		#07A2 could save directly on the drawn gate. Keep the exact state readable;
		# normal collision depenetration lets its owner step back toward the room.
		var old_gate := state.duplicate(true)
		old_gate.player.position = Cave.EXIT_POINT
		var on_gate = game(old_gate)
		expect(on_gate.load_result.ok and on_gate._snapshot.capture(on_gate) == old_gate,"07A2 gate-position save changed/refused")
		await physics_frame
		await push(on_gate,Vector2.UP)
		expect(Cave.contains_floor(on_gate.player.position) and on_gate.player.position.y < Cave.EXIT_POINT.y,"old gate save trapped player")
		on_gate.free()
	await walk(n,Cave.ORIGIN+Vector2(480,644))
	await walk(n,Cave.ORIGIN+Vector2(480,668))
	n._interact()
	expect(n.player.position == Cave.RETURN_POINT and not n.stream.loaded.has(Cave.REGION_ID),"exit did not restore surface")
	expect(n._light.color==n.clock.daylight() and not n._cave_veil.visible and not n._cave_player_light.enabled,"cave lighting leaked")
	expect(n.mount.state.position==horse_position and n.world_audit().valid,"exit changed horse or resources")
	atlas_check(n,false)
	n.player.position = Cave.RETURN_POINT+Vector2(120,0)
	n._interact()
	expect(not Cave.contains(n.player.position),"E far from surface gate entered")
	n.free()
	var legacy := Codec.decode(FileAccess.get_file_as_bytes("res://../engineering/evidence/godot06ff3/legacy-f2-day7.carlos"))
	expect(legacy.ok,"legacy fixture decode")
	if legacy.ok:
		var old = game(legacy.state)
		var expected: Dictionary = old._snapshot._upgrade_cave_rewards(old._snapshot._expand_cave_roster(old._snapshot._relocate_cave_goblin(legacy.state)))
		if expected.extensions.has(&"recovery"):
			expected.extensions[&"recovery"]=Recovery.upgrade_save(expected.extensions[&"recovery"])
		expect(old.load_result.ok and old._snapshot.capture(old)==expected,"legacy exterior relocation changed unrelated state")
		old.free()
	var baseline := Codec.decode(FileAccess.get_file_as_bytes("res://../engineering/evidence/godot07a3/baseline/interior.carlos"))
	expect(baseline.ok,"authentic35aac2a9 interior decode")
	if baseline.ok:
		var original = game(baseline.state)
		var actual: Dictionary = original._snapshot.capture(original)
		# A newly visible actor has a derived pose; all immutable progress/assets
		# stay equal while the authorized relocation changes the goblin alone.
		var expected: Dictionary = original._snapshot._upgrade_cave_rewards(original._snapshot._expand_cave_roster(original._snapshot._relocate_cave_goblin(baseline.state)))
		if expected.extensions.has(&"recovery"):
			expected.extensions[&"recovery"]=Recovery.upgrade_save(expected.extensions[&"recovery"])
		expected.combat.threats[4].pose = actual.combat.threats[4].pose
		expect(original.load_result.ok and actual == expected,"authentic07A2 relocation changed unrelated state")
		atlas_check(original,true)
		original.free()
	evidence={"checks":checks,"errors":errors,"godot":Engine.get_version_info().string}
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):
			var folder := arg.trim_prefix("--output=")
			DirAccess.make_dir_recursive_absolute(folder)
			var file := FileAccess.open(folder.path_join("cave.json"),FileAccess.WRITE)
			if file != null: file.store_string(JSON.stringify(evidence,"\t"))
	print("CARLOS_CAVE_INTERIOR ",JSON.stringify(evidence))
	quit(0 if errors.is_empty() else 1)
