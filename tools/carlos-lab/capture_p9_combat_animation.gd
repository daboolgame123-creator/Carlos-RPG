extends SceneTree
const Lab = preload("res://world_authoring/combat_animation/lab.tscn")
const OUT := "res://../docs/evidence/p9-combat-animation/"
const DT := 1.0/60.0
var lab
var errors: Array[String] = []

func _initialize() -> void:
	run.call_deferred()

func key(code: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode=code
	event.pressed=true
	root.push_input(event,true)

func frames(n: int) -> void:
	for i in n:
		await physics_frame
		lab.step(DT * Engine.time_scale)

func snap(id: String) -> void:
	await RenderingServer.frame_post_draw
	var im := root.get_texture().get_image()
	if im.get_size()!=Vector2i(1280,720) or im.save_png(OUT+id+".png") != OK:
		errors.append(id)
	print("PHOTO ",id)

func images() -> void:
	await snap("c-ready")
	key(KEY_F6)
	await frames(2)
	await snap("classic-ready")
	key(KEY_F6)
	key(KEY_B)
	key(KEY_Q)
	await frames(10)
	await snap("sword-windup")
	for i in 40:
		await frames(1)
		if lab.impact.get("tick",-1)==lab.tick:
			await snap("sword-contact")
			break
	await frames(7)
	await snap("sword-recovery")
	await frames(40)
	lab.reset()
	key(KEY_B)
	Input.action_press(&"guard")
	await frames(2)
	await snap("guard")
	Input.action_release(&"guard")
	await frames(1)
	key(KEY_V)
	await frames(5)
	await snap("roll")
	await frames(29)

func movie() -> void:
	# All outgoing strikes and defense commands traverse the real input routes.
	await frames(30)
	key(KEY_SPACE)
	for stroke in 3:
		for i in 120:
			await frames(1)
			if lab.world.combat.sword_combo.buffer_open():
				key(KEY_SPACE)
				break
			if not lab.world.combat.sword_combo.active():
				break
	await frames(34)
	key(KEY_F6)
	key(KEY_SPACE)
	await frames(31)
	key(KEY_F6)
	key(KEY_B)
	key(KEY_F10)
	key(KEY_Q)
	await frames(174)
	key(KEY_F10)
	key(KEY_B)
	await frames(26)
	# Physical wolf encounter. Only starting positions for the demonstration
	# are set directly; the AI decides, winds up and executes its own strikes.
	lab.reset()
	key(KEY_F4)
	lab.world.player.position = lab.wolf.actor.position+Vector2(0,25)
	lab.world.player.facing = Vector2.UP
	lab.world.player.reset_physics_interpolation()
	Input.action_press(&"guard")
	await frames(54)
	Input.action_release(&"guard")
	var hp: int = lab.world.player.hp
	var hurt := false
	for i in 110:
		await frames(1)
		if lab.world.player.hp<hp:
			hurt = true
			break
	if not hurt: errors.append("wolf hurt")
	key(KEY_V)
	await frames(31)
	# Return to bite range and start a last-hit fixture at one HP.
	lab.world.player.position = lab.wolf.actor.position+Vector2(0,24)
	lab.world.player.reset_physics_interpolation()
	lab.world.player.hp = 1
	for i in 120:
		await frames(1)
		if lab.death_tick >= 0:
			break
	if lab.death_tick < 0: errors.append("wolf lethal hit")
	# Hold the proof of the normal return, with the presentation inset.
	await frames(57)
	print("MOVIE ", JSON.stringify({"errors":errors,"last_hp":lab.world.player.hp,"death_tick":lab.death_tick}))

func bench(full_only := false) -> void:
	Engine.max_fps = 0
	var runs := {}
	for tier in ([2] if full_only else [0, 1, 2]):
		for candidate in [true,false,false,true]:
			lab.reset()
			lab.world._set_slice_quality(tier)
			lab.set_candidate(candidate)
			lab.show_hud = false
			lab.get_node("Overlay/Panel").hide()
			var id := "%d_%s" % [tier,"c" if candidate else "current"]
			if not runs.has(id): runs[id] = {"samples":[],"calls":[]}
			var last := Time.get_ticks_usec()
			for i in 150:
				if i % 38 == 0: key(KEY_SPACE)
				await frames(1)
				await RenderingServer.frame_post_draw
				var now := Time.get_ticks_usec()
				if i >= 30:
					runs[id].samples.append(now-last)
					runs[id].calls.append(root.get_render_info(Viewport.RENDER_INFO_TYPE_CANVAS,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME))
				last = now
	for id in runs:
		var times: Array = runs[id].samples
		var calls: Array = runs[id].calls
		times.sort()
		calls.sort()
		runs[id] = {"frames":times.size(),"median_ms":times[times.size()/2]/1000.0,
			"p95_ms":times[floori(times.size()*0.95)]/1000.0,"median_calls":calls[calls.size()/2]}
	var data := {"engine":Engine.get_version_info().string,"gpu":RenderingServer.get_video_adapter_name(),"runs":runs}
	var file := FileAccess.open(OUT+("benchmark-full-repeat.json" if full_only else "benchmark.json"),FileAccess.WRITE)
	if file == null:
		errors.append("benchmark.json")
	else:
		file.store_line(JSON.stringify(data,"  "))
	print("BENCH ",JSON.stringify(runs))

func run() -> void:
	if DisplayServer.get_name()=="headless":
		quit(2)
		return
	root.mode = Window.MODE_WINDOWED
	await process_frame
	root.size = Vector2i(1280,720)
	await process_frame
	lab = Lab.instantiate()
	root.add_child(lab)
	lab.set_physics_process(false)
	await frames(3)
	if "--movie" in OS.get_cmdline_user_args():
		await movie()
	elif "--bench-full" in OS.get_cmdline_user_args():
		await bench(true)
	else:
		await images()
		if "--images-only" not in OS.get_cmdline_user_args():
			await bench()
	lab.world.set_process(false)
	lab.world._slice_audio.suspend()
	for voice in lab.world.find_children("*", "AudioStreamPlayer", true, false):
		voice.stop()
		voice.stream = null
	for i in 6:
		await RenderingServer.frame_post_draw
	lab.free()
	await process_frame
	quit(0 if errors.is_empty() else 1)
