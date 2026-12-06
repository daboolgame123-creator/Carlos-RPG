extends SceneTree
const Scene = preload("res://game.tscn")
const Cave = preload("res://cave_interior.gd")
const Store = preload("res://save_store.gd")
const Codec = preload("res://save_codec.gd")
var checks := 0
var errors: Array[String] = []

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
	n.set_process(false); n.set_physics_process(false); n.clock.set_process(false)
	return n

func walk(n: Node, target: Vector2) -> void:
	for tick in range(480):
		var offset: Vector2 = target-n.player.position
		if offset.length() < 2.5: break
		n.player.drive(offset.normalized(),minf(n.progression.walk_speed(),offset.length()*60),1.0/60.0)
		await physics_frame
	expect(n.player.position.distance_to(target)<3.0,"physical route blocked: "+str(target))

func atlas_marker(n: Node, known: bool) -> void:
	n.atlas.update_player(n.player.position,n.discovered)
	expect(n.atlas._map._interior,"atlas not interior")
	expect(n.atlas._listed.size() == (2 if known else 1),"incorrect cave landmark list")
	var marker: Vector2 = n.atlas._map._from_world(Cave.INSCRIPTION_POINT)
	expect(n.atlas._map._near_place(marker) == (Cave.INSCRIPTION_ID if known else &""),"discovery marker visibility")
	if known:
		n.atlas._map._choose_near(marker)
		expect(n.atlas._selected == Cave.INSCRIPTION_ID and n.atlas._detail.text == Cave.INSCRIPTION_TEXT,"inscription details missing")
		n.atlas._map.zoom_by(1.25,marker)
		expect(n.atlas._map._near_place(n.atlas._map._from_world(Cave.INSCRIPTION_POINT)) == Cave.INSCRIPTION_ID,"zoom lost inscription")
	expect(n.atlas._map._near_place(n.atlas._map._from_world(Cave.EXIT_POINT)) == Cave.REGION_ID,"exit marker lost")

func run() -> void:
	var n = game()
	expect(Cave.contains_floor(Cave.INSCRIPTION_POINT),"landmark is not on floor")
	expect(not n._read_cave_inscription() and Cave.INSCRIPTION_ID not in n.discovered,"surface read accepted")
	n.stream.ensure_region(&"hollow")
	n.player.position = Cave.OUTSIDE_PORTAL
	n._interact()
	await physics_frame; await physics_frame
	expect(n.player.position == Cave.ARRIVAL,"failed to enter cave")
	expect(not n._read_cave_inscription(),"remote reading accepted")
	atlas_marker(n,false)
	# Physical route in the existing cave; the fixture pauses ordinary combat
	# so movement and discovery can be tested separately from 07B1 combat.
	await walk(n,Cave.ORIGIN+Vector2(480,400))
	await walk(n,Cave.ORIGIN+Vector2(480,350))
	await walk(n,Cave.ORIGIN+Vector2(240,350))
	await walk(n,Cave.ORIGIN+Vector2(180,350))
	n._update_context()
	expect(Cave.INSCRIPTION_ID not in n.discovered,"discovery granted without interaction")
	expect(n._can_read_cave_inscription() and n._hint.contains("نقش الرحّال"),"landmark hint missing")
	var before: Dictionary = n._snapshot.capture(n)
	n._interact()
	expect(Cave.INSCRIPTION_ID in n.discovered,"E did not record discovery")
	var expected: Dictionary = before.duplicate(true)
	expected.world.discovered.append(Cave.INSCRIPTION_ID)
	var after: Dictionary = n._snapshot.capture(n)
	expect(after == expected,"reading changed state beyond discovery")
	n._interact()
	expect(n._snapshot.capture(n)==after and n.discovered.count(Cave.INSCRIPTION_ID)==1,"repeat reading duplicated discovery or resources")
	expect(n.world_audit().valid,"world audit invalid")
	atlas_marker(n,true)
	expect(n._snapshot.validate(after).ok,"new discovery not save-valid")
	var invalid: Dictionary = after.duplicate(true)
	invalid.world.discovered.append(Cave.INSCRIPTION_ID)
	expect(not n._snapshot.validate(invalid).ok,"duplicate discovery accepted")
	invalid = after.duplicate(true)
	invalid.world.discovered.append(&"fabricated_landmark")
	expect(not n._snapshot.validate(invalid).ok,"unknown landmark accepted")
	var store = Store.new(n._snapshot.validate,"user://saves/tests/07b2")
	var written: Dictionary = store.write(after)
	expect(written.ok,"disk save failed")
	var readback: Dictionary = store.read()
	expect(readback.ok and readback.state == after,"disk parity")
	n.free(); await process_frame
	if readback.ok:
		var restored = game(readback.state)
		expect(restored.load_result.ok and restored._snapshot.capture(restored)==after,"discovery resume parity")
		atlas_marker(restored,true)
		restored.player.position = Cave.ORIGIN+Vector2(480,668)
		restored._interact()
		expect(restored.player.position==Cave.RETURN_POINT,"exit failed")
		restored.atlas.update_player(restored.player.position,restored.discovered)
		expect(not restored.atlas._map._interior and restored.atlas._map._world.end.x<Cave.ORIGIN.x,"interior contaminated exterior atlas")
		for place in restored.atlas._listed:
			expect(place.id != Cave.INSCRIPTION_ID,"interior landmark listed outside")
		expect(Cave.INSCRIPTION_ID in restored.discovered and restored.world_audit().valid,"exit lost discovery or resources")
		restored.free(); await process_frame
	# A save with no new ID must not acquire it automatically on resume.
	var old = game(before)
	expect(old.load_result.ok and Cave.INSCRIPTION_ID not in old.discovered,"unread save received discovery")
	old.free()
	var legacy := Codec.decode(FileAccess.get_file_as_bytes("res://../engineering/evidence/godot07b1/legacy/alive.carlos"))
	expect(legacy.ok,"legacy fixture unreadable")
	if legacy.ok:
		var previous = game(legacy.state)
		expect(previous.load_result.ok and Cave.INSCRIPTION_ID not in previous.discovered and previous.world_audit().valid,"legacy migration/discovery changed")
		previous.free()
	var evidence := {"checks":checks,"errors":errors,"godot":Engine.get_version_info().string}
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):
			var folder := arg.trim_prefix("--output=")
			DirAccess.make_dir_recursive_absolute(folder)
			var file := FileAccess.open(folder.path_join("discovery.json"),FileAccess.WRITE)
			if file != null: file.store_string(JSON.stringify(evidence,"\t"))
	print("CARLOS_CAVE_DISCOVERY ",JSON.stringify(evidence))
	quit(0 if errors.is_empty() else 1)
