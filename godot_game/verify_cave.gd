extends SceneTree
const Scene = preload("res://game.tscn")
const Cave = preload("res://cave_environment.gd")
const Codec = preload("res://save_codec.gd")
const Store = preload("res://save_store.gd")
var checks := 0
var errors: Array[String] = []
var evidence := {"saves":[],"screenshots":[],"performance":{}}
var output := ""
var frames := PackedFloat64Array()
var measuring := false
var previous_draw := 0
var environment_max_usec := 0

func _initialize() -> void: call_deferred("run")
func expect(ok: bool, message: String) -> void:
	checks += 1
	if not ok: errors.append(message)

func game(data := {}) -> Node:
	var n = Scene.instantiate()
	n.boot_mode = &"fresh" if data.is_empty() else &"resume"
	n.incoming_snapshot = data
	n.persistence_enabled = false
	root.add_child(n)
	n.set_physics_process(false); n.set_process(false); n.clock.set_process(false)
	return n

func appearance() -> void:
	var n = game()
	var before: Dictionary = n._snapshot.capture(n)
	for hour in [0.0,6.0,12.0,18.0,22.0]:
		n.clock.hours = hour
		for point in [Vector2(306,306),Vector2(2656,910),Vector2(2656,866),
			Vector2(2696,649),Vector2(2511,766),Vector2(2976,741)]:
			n.player.position = point; n._update_environment()
			expect(n._light.color == n.clock.daylight() and not n._cave_veil.visible,"exterior/wall darkened %s/%f" % [point,hour])
		for point in [Vector2(2656,816),Vector2(2696,711),Vector2(2820,750),Vector2(2884,748)]:
			n.player.position = point; n._update_environment()
			expect(n._light.color == Cave.INTERIOR_LIGHT and n._cave_veil.visible,"interior retained daylight %s/%f" % [point,hour])
		var previous := 0.0
		for y in range(865,816,-1):
			var weight := Cave.interior_weight(Vector2(2656,y))
			expect(weight >= previous and weight-previous < 0.04,"non-smooth threshold")
			previous = weight
	# Presentation updates must not mutate the save, world clock or inventories.
	n.clock.hours = before.clock.hours; n.player.position = before.player.position
	n._update_environment()
	expect(n._snapshot.capture(n) == before,"lighting mutated authoritative state")
	expect(n._cave_canvas.layer < n.hud.layer and n._cave_veil.mouse_filter == Control.MOUSE_FILTER_IGNORE,"veil obscures HUD/input")
	n.free()

func saves() -> void:
	var n = game()
	n.stream.ensure_region(&"hollow")
	for point in [Vector2(2696,711),Vector2(2656,845),Vector2(2656,882)]:
		n.player.position = point; n._update_context(false); n._update_environment()
		var state: Dictionary = n._snapshot.capture(n)
		var color: Color = n._light.color
		var store = Store.new(n._snapshot.validate,"user://saves/tests/07a/"+str(int(point.y)))
		var written: Dictionary = store.write(state)
		expect(written.ok,"cave save write %s: %s" % [point,written.get("error","")])
		var readback: Dictionary = store.read()
		expect(readback.ok and readback.state == state,"cave disk read parity")
		if not readback.ok: continue
		var restored = game(readback.state)
		expect(restored.load_result.ok and restored._snapshot.capture(restored) == state,"cave resume changed state")
		expect(restored._light.color == color and is_equal_approx(restored._cave_veil.modulate.a,Cave.interior_weight(point)),"wrong light on first resume frame")
		expect(restored.world_audit().valid,"resume resource accounting")
		# Exiting by relocation (including death recovery) cannot retain darkness.
		restored._return_to_village(); restored._update_environment()
		expect(restored._light.color == restored.clock.daylight() and not restored._cave_veil.visible,"relocation retained cave atmosphere")
		evidence.saves.append({"position":str(point),"disk_parity":readback.state == state,"first_frame_color":str(color),"restored":restored.load_result.ok})
		restored.free()
	var old := Codec.decode(FileAccess.get_file_as_bytes("res://../engineering/evidence/godot06ff3/legacy-f2-day7.carlos"))
	expect(old.ok,"authentic legacy save decode")
	if old.ok:
		var legacy = game(old.state)
		expect(legacy.load_result.ok and legacy._snapshot.capture(legacy) == old.state,"legacy state changed by cave presentation")
		legacy.free()
	n.free()

func clear_guard(n: Node) -> void:
	# Existing cave goblin is removed via actual damage in this isolated fixture;
	# the movement proof tests terrain without silently disabling collisions.
	for threat in n.combat.threats:
		if threat.id == &"goblin_cave": n.combat.damage_threat(threat,threat.actor,threat.actor.hp)

func walk(n: Node, target: Vector2, live := false) -> void:
	for tick in 240:
		var offset: Vector2 = target-n.player.position
		if offset.length() < 2.5: break
		var before: Vector2 = n.player.position
		if live:
			for action in [&"move_up",&"move_down",&"move_left",&"move_right"]: Input.action_release(action)
			if absf(offset.x) > 1: Input.action_press(&"move_right" if offset.x > 0 else &"move_left")
			if absf(offset.y) > 1: Input.action_press(&"move_down" if offset.y > 0 else &"move_up")
		else:
			n.player.drive(offset.normalized(),minf(n.progression.walk_speed(),offset.length()*60),1.0/60.0)
		var started := Time.get_ticks_usec()
		n._update_environment()
		environment_max_usec = maxi(environment_max_usec,Time.get_ticks_usec()-started)
		if not live: expect(n.player.position.distance_to(before) <= n.progression.walk_speed()/60.0+0.01,"cave movement teleported/accelerated")
		await physics_frame
	for action in [&"move_up",&"move_down",&"move_left",&"move_right"]: Input.action_release(action)
	expect(n.player.position.distance_to(target) < 3.0,"walk blocked: %s -> %s" % [n.player.position,target])

func traversal() -> void:
	var n = game()
	n.stream.ensure_region(&"hollow"); clear_guard(n)
	n.player.position = Vector2(2656,910)
	await physics_frame
	var path := [Vector2(2656,882),Vector2(2656,845),Vector2(2656,796),Vector2(2696,711),
		Vector2(2766,737),Vector2(2835,752),Vector2(2884,748)]
	for point in path: await walk(n,point)
	expect(n._light.color == Cave.INTERIOR_LIGHT,"walking into chamber did not change lighting")
	path.reverse()
	for point in path: await walk(n,point)
	await walk(n,Vector2(2656,910))
	expect(n._light.color == n.clock.daylight() and not n._cave_veil.visible,"walking out retained cave lighting")
	# Unloading/reloading the region does not create an authoritative cave flag.
	n.stream.ensure_region(&"oak"); n.stream.ensure_region(&"hollow")
	expect(n.stream.loaded[&"hollow"].has_node("CaveEnvironment"),"stream reload lost cave dressing")
	expect(n.world_audit().valid,"traversal changed resource accounting")
	n.free()

func frame_drawn() -> void:
	var now := Time.get_ticks_usec()
	if measuring and previous_draw > 0: frames.append((now-previous_draw)/1000.0)
	previous_draw = now if measuring else 0

func capture(n: Node, label: String) -> void:
	measuring = false; previous_draw = 0
	n._camera.reset_smoothing(); n._camera.force_update_scroll()
	await create_timer(0.25).timeout
	await RenderingServer.frame_post_draw
	var path := output.path_join(label+".png")
	expect(root.get_texture().get_image().save_png(path) == OK,"screenshot failed")
	evidence.screenshots.append({"name":label,"position":str(n.player.position),"hour":n.clock.hours,"light":str(n._light.color)})
	previous_draw = 0; measuring = true

func preview() -> void:
	var n = game()
	n._cycle_world_speed(); n._cycle_world_speed()
	n.stream.ensure_region(&"hollow"); clear_guard(n)
	n.player.position = Vector2(2656,910)
	n._update_context(); n._update_environment(); n._activate_player_camera()
	n.set_process(true); n.set_physics_process(true)
	RenderingServer.frame_post_draw.connect(frame_drawn)
	await create_timer(1.0).timeout
	await capture(n,"outside-day")
	await walk(n,Vector2(2656,882),true); await capture(n,"entrance-day")
	await walk(n,Vector2(2656,845),true); await capture(n,"threshold-day")
	await walk(n,Vector2(2656,796),true)
	await walk(n,Vector2(2696,711),true); await capture(n,"inside-day")
	for point in [Vector2(2766,737),Vector2(2835,752),Vector2(2884,748)]: await walk(n,point,true)
	await capture(n,"east-chamber")
	for point in [Vector2(2835,752),Vector2(2766,737),Vector2(2696,711),Vector2(2656,796),Vector2(2656,882),Vector2(2656,910)]: await walk(n,point,true)
	await capture(n,"exit-day")
	# A later hour, never a time rollback, confirms reduced daylight inside.
	n.clock.hours = 22
	for point in [Vector2(2656,796),Vector2(2696,711)]: await walk(n,point,true)
	await capture(n,"inside-night")
	for point in [Vector2(2656,796),Vector2(2656,910)]: await walk(n,point,true)
	await capture(n,"exit-night")
	measuring = false
	var sorted := frames.duplicate(); sorted.sort()
	if not sorted.is_empty():
		var total := 0.0; var stalls := 0
		for ms in frames:
			total += ms
			if ms > 33.4: stalls += 1
		evidence.performance = {"frames":frames.size(),"fps":1000*frames.size()/total,
			"p95_ms":sorted[ceili(sorted.size()*0.95)-1],"max_ms":sorted[-1],"stalls_over_33_4":stalls,
			"world_rate":4,"adapter":RenderingServer.get_video_adapter_name(),"capture_io_excluded":true}
	expect(n.world_audit().valid,"live preview resource accounting")
	RenderingServer.frame_post_draw.disconnect(frame_drawn)
	n.free()

func run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="): output = arg.trim_prefix("--output=")
	if not output.is_empty(): DirAccess.make_dir_recursive_absolute(output)
	appearance(); saves(); await traversal()
	if "--preview" in OS.get_cmdline_user_args() and DisplayServer.get_name() != "headless": await preview()
	evidence.checks = checks; evidence.errors = errors
	evidence.environment_max_usec = environment_max_usec
	evidence.godot = Engine.get_version_info().string
	if not output.is_empty():
		var file := FileAccess.open(output.path_join("cave.json"),FileAccess.WRITE)
		file.store_string(JSON.stringify(evidence,"\t"))
	print("CARLOS_CAVE ",JSON.stringify(evidence))
	quit(0 if errors.is_empty() else 1)
