extends SceneTree
## Run with a real display; recordings are optional and outside the source tree.
const Base = preload("res://world_blockout/surface.tscn")
const Pixel = preload("res://world_blockout/pixel_editor/play.tscn")
const Design = preload("res://world_blockout/pixel_editor/design.gd")
const Nature = preload("res://world_blockout/pixel_editor/nature.gd")
var errors: Array[String] = []
var output := ""

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	if OS.get_cmdline_user_args().size():
		output = OS.get_cmdline_user_args()[0]
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1280,720)
	await _measure(Base, "before")
	await _measure(Pixel, "after")
	print("PIXEL_WALK ", "PASS" if errors.is_empty() else "FAIL", errors)
	quit(0 if errors.is_empty() else 1)

func _check(value: bool, label: String) -> void:
	if not value:
		errors.append(label)

func _settle() -> void:
	for i in 22:
		await physics_frame

func _measure(scene: PackedScene, label: String) -> void:
	var game = scene.instantiate()
	var at := Vector2(28096,37313)
	game.preview_spawn = at
	root.add_child(game)
	await _settle()
	var bridge: PackedVector2Array = game.stream.plan.bridges["west_east/central"]
	var direction := bridge[0].direction_to(bridge[1])
	var center := (bridge[0]+bridge[1])*0.5
	game._set_position(center - direction*160.0)
	await _settle()
	game.set_physics_process(false)
	game.set_developer_mode(true)
	game.developer_speed_index = 1
	var previous := Time.get_ticks_usec()
	var samples: Array[float] = []
	var origin: Vector2 = game.player.position
	for i in 240:
		await physics_frame
		game.step(direction, false, 1.0/60)
		game._refresh_ui()
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		samples.append((now - previous)/1000.0)
		previous = now
	samples.sort()
	var travel := origin.distance_to(game.player.position)
	_check(travel > 2000 and game.player.position.x > 28672, label+" seam walk")
	print("PIXEL_BENCH ",label, " ", JSON.stringify({"size":str(root.size),"travel":travel,
		"frames":samples.size(),"p50":samples[120],"p95":samples[227],"max":samples[-1],
		"mean":samples.reduce(func(a,b): return a+b)/samples.size(),
		"memory_mib":OS.get_static_memory_usage()/1048576.0,"peak_tiles":game.stream.max_loaded,
		"max_activation_ms":game.stream.activation_max_ms}))
	game.set_developer_mode(false)
	game.set_physics_process(true)
	game._set_position(center)
	await _settle()
	if label == "after":
		_check(game.mounted.size()==2,"two authored tiles mounted")
		var solids := 0
		var missed := 0
		for item in game.design.data.items:
			if Nature.footprint(item.id) != Vector2.ZERO:
				solids += 1
				if not game._landing_is_blocked(Design.position(item)):
					missed += 1
		print("PIXEL_COLLISION ",solids," missed=",missed)
		_check(solids > 0 and missed==0,"solid colliders")
	if not output.is_empty():
		for site in [["bridge",center],["meadow",Vector2(28670,37382)]]:
			game._set_position(site[1])
			await _settle()
			await RenderingServer.frame_post_draw
			var frame := root.get_texture().get_image()
			_check(frame.save_png(output.path_join(label+"-"+site[0]+".png"))==OK,"write PNG")
	game._set_position(Vector2(33553,36513))
	await _settle()
	if label == "after":
		_check(game.mounted.is_empty(),"unload distant environment")
		game._set_position(center)
		await _settle()
		_check(game.mounted.size()==2,"restore streamed environment")
	game.queue_free()
	await process_frame
	await process_frame
