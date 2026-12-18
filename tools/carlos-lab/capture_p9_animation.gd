extends SceneTree
const Lab = preload("res://world_authoring/character_animation/lab.tscn")
const OUT := "res://../docs/evidence/p9-character-animation/"
var lab
var failure := false

func _initialize() -> void:
	run.call_deferred()

func key(code: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = true
	root.push_input(event)

func snap(id: String, size: Vector2i) -> void:
	root.size = size
	await process_frame
	lab.update_view(0.0)
	for n in 5: await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	if image.get_size() != size or image.save_png(OUT+id+".png") != OK:
		push_error("Capture failed " + id)
		failure = true
	print("CAPTURE ", id, " ", image.get_size())

func photos() -> void:
	await snap("c-day",Vector2i(1280,720))
	key(KEY_TAB)
	await snap("current-day",Vector2i(1280,720))
	key(KEY_TAB)
	key(KEY_N)
	await snap("c-night",Vector2i(1280,720))
	await snap("c-small-night",Vector2i(640,360))
	key(KEY_N)
	await snap("c-small-day",Vector2i(640,360))
	key(KEY_Z)
	key(KEY_Z)
	key(KEY_C)
	await snap("c-idle-detail",Vector2i(1280,720))
	key(KEY_R)

func movie() -> void:
	# 12 seconds at fixed 60 fps. Use actual stage movement at game zoom.
	# The final held preview cycles in place, at half speed and 2x zoom.
	for i in 720:
		await physics_frame
		var heading := Vector2.ZERO
		if i == 0:
			lab.reset()
		elif i == 270:
			key(KEY_N)
		elif i == 450:
			key(KEY_TAB)
		elif i == 540:
			key(KEY_TAB)
			key(KEY_Z)
			key(KEY_C)
			key(KEY_C)
			key(KEY_F)
			key(KEY_X)
		elif i == 630:
			key(KEY_F)
		if i in range(42,88): heading = Vector2.LEFT
		if i in range(98,128): heading = Vector2.UP
		if i in range(144,192): heading = Vector2.RIGHT
		if i in range(208,232): heading = Vector2.DOWN
		if i in range(300,346): heading = Vector2.LEFT
		if i in range(382,429): heading = Vector2.RIGHT
		if i in range(470,507): heading = Vector2.LEFT
		lab.step(heading, (0.5 if lab.slow else 1.0)/60.0)

func benchmark() -> void:
	Engine.max_fps = 0
	var report := {}
	for tier in 3:
		for candidate in [true,false,false,true]:
			lab.reset()
			lab.stage.set_quality(tier)
			lab.set_art(candidate)
			var id := "%d_%s" % [tier, "c" if candidate else "current"]
			if not report.has(id): report[id] = {"times":[],"calls":[]}
			var last := Time.get_ticks_usec()
			for index in 156:
				await physics_frame
				var direction := Vector2.LEFT if (index / 39) % 2 == 0 else Vector2.RIGHT
				lab.step(direction, 1.0/60.0)
				await RenderingServer.frame_post_draw
				var now := Time.get_ticks_usec()
				if index >= 36:
					report[id].times.append(now-last)
					report[id].calls.append(root.get_render_info(Viewport.RENDER_INFO_TYPE_CANVAS,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME))
				last = now
	for id in report:
		var samples: Array = report[id].times
		var calls: Array = report[id].calls
		samples.sort()
		calls.sort()
		report[id] = {"frames":samples.size(),"median_ms":samples[samples.size()/2]/1000.0,
			"p95_ms":samples[floori(samples.size()*0.95)]/1000.0,"median_canvas_calls":calls[calls.size()/2]}
	var file := FileAccess.open(OUT+"benchmark.json",FileAccess.WRITE)
	if file == null:
		failure = true
		return
	file.store_line(JSON.stringify({"gpu":RenderingServer.get_video_adapter_name(),"engine":Engine.get_version_info().string,"samples":report},"  "))
	print("BENCH ", JSON.stringify(report))

func run() -> void:
	if DisplayServer.get_name() == "headless":
		quit(2)
		return
	root.mode = Window.MODE_WINDOWED
	await process_frame
	root.size = Vector2i(1280,720)
	await process_frame
	lab = Lab.instantiate()
	root.add_child(lab)
	lab.set_physics_process(false)
	await physics_frame
	if "--movie" in OS.get_cmdline_user_args():
		await movie()
	else:
		await photos()
		await benchmark()
	quit(1 if failure else 0)
