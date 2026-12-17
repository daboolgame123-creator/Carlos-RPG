extends SceneTree
## Windowed GPU pass. Capture exactly the scene camera's canvas at 2x.
const Review = preload("res://world_authoring/houses/review.tscn")
const Miller = preload("res://world_authoring/templates/miller_home.tscn")
const OUT := "res://../docs/evidence/p9-houses/"
var scene
var samples := {}
var candidates: Array[Node] = []
var current: Array[Node] = []

func _initialize() -> void:
	run.call_deferred()

func photo(label: String, foot: Vector2, dark: bool) -> void:
	scene.player.position = foot
	scene.player.reset_physics_interpolation()
	scene.set_night(dark)
	scene.camera.force_update_scroll()
	for i in 18:
		scene.present(1.0 / 60)
	for i in 4: await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	if image.get_size() != Vector2i(1280,720) or image.save_png(OUT + label + ".png") != OK:
		push_error("Capture failed: " + label)
		quit(1)
	print("PHOTO ",label," ",image.get_size())

func run() -> void:
	if DisplayServer.get_name() == "headless":
		quit(2)
		return
	root.mode = Window.MODE_WINDOWED
	await process_frame
	root.size = Vector2i(1280,720)
	await process_frame
	Engine.max_fps = 0
	scene = Review.instantiate()
	root.add_child(scene)
	scene.set_physics_process(false)
	await process_frame
	var start: Vector2 = scene.player.position
	await photo("day",start,false)
	await photo("night",start,true)
	for key in ["Slate","Gallery","Reed"]:
		var house: Node2D = scene.get_node("Props/" + key)
		candidates.append(house)
		var old := Miller.instantiate()
		old.position = house.position - Vector2(0,8)
		current.append(old)
	for house in candidates:
		var rect: Rect2 = house.get_node("Art").get_rect()
		var card := Image.create(256,150,false,Image.FORMAT_RGBA8)
		var art := Image.new()
		var source := FileAccess.get_file_as_bytes(house.get_node("Art").texture.resource_path)
		if art.load_png_from_buffer(source) != OK:
			push_error("Invalid PNG")
			quit(1)
			return
		card.blit_rect(art,Rect2i(Vector2i.ZERO,art.get_size()),Vector2i(128+int(rect.position.x),138+int(rect.position.y)))
		card.resize(1024,600,Image.INTERPOLATE_NEAREST)
		if card.save_png(OUT+str(house.name)+".png") != OK:
			push_error("Card export failed")
			quit(1)
			return
	await photo("behind",candidates[1].position - Vector2(0,56),false)
	await photo("front",candidates[1].get_node("Door").global_position,false)
	scene.player.position = start
	scene.player.reset_physics_interpolation()
	scene.camera.force_update_scroll()
	if "--bench" in OS.get_cmdline_user_args():
		for house in candidates: scene.get_node("Props").remove_child(house)
		for tier in 3:
			scene.set_quality(tier)
			for dark in [false,true]:
				for suite in [current,candidates,candidates,current]:
					for house in suite: scene.get_node("Props").add_child(house)
					scene.set_night(dark)
					var key := "%d_%s_%s" % [tier, "night" if dark else "day", "new" if suite == candidates else "old"]
					await measure(key)
					for house in suite: scene.get_node("Props").remove_child(house)
		for house in candidates: house.free()
		for key in samples:
			var times: Array = samples[key].times
			times.sort()
			samples[key].erase("times")
			samples[key].frames = times.size()
			samples[key].median_ms = times[times.size() >> 1] / 1000.0
			samples[key].p95_ms = times[floori(times.size()*0.95)] / 1000.0
		var report := {"gpu":RenderingServer.get_video_adapter_name(),"engine":Engine.get_version_info().string,"runs":samples}
		var file := FileAccess.open(OUT+"benchmark.json",FileAccess.WRITE)
		file.store_line(JSON.stringify(report,"  "))
		file.close()
		print("BENCH ",JSON.stringify(report))
	for house in current: house.free()
	quit()

func measure(key: String) -> void:
	if not samples.has(key): samples[key] = {"times":[]}
	var previous := Time.get_ticks_usec()
	for i in 120:
		scene.present(1.0 / 60)
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		if i >= 20: samples[key].times.append(now-previous)
		previous = now
	samples[key].calls = root.get_render_info(Viewport.RENDER_INFO_TYPE_CANVAS,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)
