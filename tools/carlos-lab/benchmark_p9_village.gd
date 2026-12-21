extends SceneTree
## Repeatable, graphical-only Godot benchmark. All visual probes apply to temporary instances.
const REVIEW = preload("res://world_blockout/village_review/review.tscn")
const ROUTES := {"north": Vector2(-235,43), "edge": Vector2(-400,340), "square": Vector2(15,281)}
const PROBES := ["normal", "lights_off", "shadows_off", "terrain_flat", "ground_unlit", "no_y_sort", "no_visual_updates", "ground_hidden"]

var world: Node2D
var oak: Vector2
var output: String
var extended := false
var metric_names := ["frame_ms", "step_ms", "render_cpu_ms", "render_gpu_ms", "draws", "objects", "primitives", "bytes"]

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 2 or DisplayServer.get_name() == "headless":
		quit(2)
		return
	if args[0] not in ["matrix","diag","lights","extra","draw"]:
		quit(2)
		return
	output = args[1]
	extended = args[0] in ["extra","draw"]
	if extended:
		metric_names.append_array(["global_draws","monitor_draws","monitor_process_ms","monitor_physics_ms"])
	root.size = Vector2i(1280,720)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	world = REVIEW.instantiate()
	root.add_child(world)
	world.set_physics_process(false)
	world.clock.process_mode = Node.PROCESS_MODE_DISABLED
	oak = world.stream.plan.site_position("oak")
	var rows := []
	var cycles := []
	if args[0] == "matrix":
		for repeat in 2:
			for zoom in [0.68, 0.35]:
				for q in 3:
					for night in [false,true]:
						for route in ROUTES:
							rows.append(await measure(route,q,night,zoom,"normal",repeat))
		cycles = await stream_cycles()
		await position_at(oak+Vector2(122,114),0.68)
		for q in 3:
			for night in [false,true]:
				prepare(q,night)
				for settle in 6:
					await RenderingServer.frame_post_draw
				var filename := "%s-%d-%s.png" % [output.get_basename(),q,"night" if night else "day"]
				root.get_texture().get_image().save_png(filename)
	elif extended:
		for route in ["north","square"]:
			for night in [false,true]:
				if args[0] == "draw":
					for tier in [0,2]:
						rows.append(await measure(route,tier,night,0.68,"normal",0))
				else:
					for probe in ["normal","lights_off","grass_shader_off","far_props_off"]:
						rows.append(await measure(route,2,night,0.68,probe,0))
	elif args[0] == "lights":
		for repeat in 2:
			for night in [false,true]:
				for probe in ["normal","hearth_off","lanterns_off"]:
					rows.append(await measure("north",0,night,0.68,probe,repeat))
	else:
		for repeat in 2:
			for route in ["north","square"]:
				for probe in PROBES:
					rows.append(await measure(route,0,true,0.68,probe,repeat))
	var report := FileAccess.open(output, FileAccess.WRITE)
	if report == null:
		quit(1)
		return
	report.store_string(JSON.stringify({
		"adapter": RenderingServer.get_video_adapter_name(), "driver": RenderingServer.get_current_rendering_driver_name(),
		"resolution": [root.size.x,root.size.y], "metrics": metric_names, "routes": {"north":[-235,43],"edge":[-400,340],"square":[15,281]},
		"rows":rows,"cycles":cycles
	}))
	report.close()
	print("VILLAGE_PERF PASS ",rows.size())
	world.free()
	await process_frame
	quit()

func position_at(point: Vector2, zoom: float) -> void:
	world.camera.target_zoom = zoom
	world.camera.zoom = Vector2.ONE*zoom
	world._preview_pending = false
	world._set_position(point)
	for i in 12:
		world.stream.update_position(point)
		await physics_frame

func prepare(q: int, night: bool) -> void:
	world.quality = q
	world.clock.hours = 22.0 if night else 11.0

func probe_mode(mode: String) -> Array[Callable]:
	var undo: Array[Callable] = []
	var ground := world.get_node_or_null("VillageGround") as Node2D
	if ground == null:
		for node in world.get_children():
			if node.get_script() != null and node.get_script().resource_path.ends_with("/village_review/ground.gd"):
				ground = node
	var grass := ground.get_child(0) as Polygon2D
	var patch: Node2D = world.stream._oak_patch
	match mode:
		"lights_off", "hearth_off", "lanterns_off":
			for item in world.find_children("*","PointLight2D",true,false):
				var fixture := item.get_parent()
				var hearth := fixture.name == &"HearthFire"
				var lantern := fixture.is_in_group("lab04c_lamp")
				if (mode == "lanterns_off" and not lantern) or (mode == "hearth_off" and not hearth):
					continue
				var old: Texture2D = item.texture
				item.texture = null
				undo.append(func(): item.texture = old)
				var glow := fixture.get_node_or_null("LocalGlow") as Sprite2D
				if glow != null:
					var sprite_texture := glow.texture
					glow.texture = null
					undo.append(func(): glow.texture = sprite_texture)
		"shadows_off":
			for shadow: CanvasItem in patch.find_children("*","Sprite2D",true,false):
				if String(shadow.name).to_lower() in ["shadow","cast","contact","castshadow","contactshadow"] and shadow.visible:
					shadow.hide()
					undo.append(shadow.show)
		"ground_unlit":
			for child: CanvasItem in ground.get_children():
				child.light_mask = 0
				undo.append(func(): child.light_mask = 1)
		"terrain_flat":
			var material := grass.material
			grass.material = null
			grass.color = Color("#8c925c")
			undo.append(func():
				grass.material = material
				grass.color = Color.WHITE)
		"ground_hidden":
			ground.hide()
			undo.append(ground.show)
		"grass_shader_off":
			for foliage in patch.find_children("*","Sprite2D",true,false):
				if foliage.material is ShaderMaterial:
					var old: Material = foliage.material
					foliage.material = null
					undo.append(func(): foliage.material = old)
		"far_props_off":
			for prop: Node2D in patch.get_node("Props").get_children():
				var at: Vector2 = prop.global_position
				var proximity := Rect2(world.player.position-Vector2(450,315),Vector2(900,630))
				var expanded := proximity.grow(230)
				if not expanded.has_point(at) and prop.visible:
					prop.hide()
					undo.append(prop.show)
		"no_y_sort":
			var props := patch.get_node("Props") as Node2D
			var old := props.y_sort_enabled
			props.y_sort_enabled = false
			undo.append(func(): props.y_sort_enabled = old)
		"no_visual_updates":
			world.set_process(false)
			undo.append(func(): world.set_process(true))
	return undo

func measure(route: String, q: int, night: bool, zoom: float, mode: String, repeat: int) -> Dictionary:
	prepare(q,night)
	await position_at(oak+ROUTES[route],zoom)
	var actions := probe_mode(mode)
	var previous := Time.get_ticks_usec()
	var samples := []
	var distance := 0.0
	var count := 0
	var stream_before: Vector2i = Vector2i(world.stream.mounted_count,world.stream.evicted_count)
	var view := root.get_viewport_rid()
	var opaque := RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE
	for frame in 85:
		await physics_frame
		var start: Vector2 = world.player.position
		var began := Time.get_ticks_usec()
		world.step(Vector2.RIGHT if frame < 54 else Vector2.LEFT,false,1.0/60.0)
		var step_ms := (Time.get_ticks_usec()-began)/1000.0
		distance += start.distance_to(world.player.position)
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		if frame >= 25:
			var sample := [
				(now-previous)/1000.0, step_ms,
				RenderingServer.viewport_get_measured_render_time_cpu(view),
				RenderingServer.viewport_get_measured_render_time_gpu(view),
				RenderingServer.viewport_get_render_info(view,opaque,RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME),
				RenderingServer.viewport_get_render_info(view,opaque,RenderingServer.VIEWPORT_RENDER_INFO_OBJECTS_IN_FRAME),
				RenderingServer.viewport_get_render_info(view,opaque,RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME),
				OS.get_static_memory_usage()]
			if extended:
				sample.append_array([
					RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
					Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
					Performance.get_monitor(Performance.TIME_PROCESS)*1000.0,
					Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)*1000.0])
			samples.append(sample)
			if frame % 15 == 0:
				var close := 0
				for prop in world.stream._oak_patch.get_node("Props").get_children():
					if prop.global_position.distance_to(world.player.position) < 190.0:
						close += 1
				count = maxi(close,count)
		previous = now
	var visible := screen_counters() if extended else {}
	for undo in actions:
		if undo.is_valid():
			undo.call()
	var stream_change := Vector2i(world.stream.mounted_count,world.stream.evicted_count) - stream_before
	var avg := 0.0
	for sample in samples:
		avg += sample[0]/samples.size()
	print(mode," ",route," ",q," ",night," ",zoom," ",repeat," ",snappedf(avg,.01)," ms / ",count," props / ",snappedf(distance,.01)," units")
	return {"route":route,"quality":q,"night":night,"zoom":zoom,"mode":mode,"repeat":repeat,
		"samples":samples,"screen_bounds":visible,"distance":distance,"density":count,"mounts":stream_change.x,"evicts":stream_change.y}

func stream_cycles() -> Array:
	var rows := []
	for cycle in 8:
		for offset in [Vector2(5700,0),Vector2(0,83)]:
			var started := Time.get_ticks_usec()
			var before := Vector2i(world.stream.mounted_count,world.stream.evicted_count)
			await position_at(oak+offset,0.68)
			var change := Vector2i(world.stream.mounted_count,world.stream.evicted_count)-before
			rows.append({"cycle":cycle,"oak":is_instance_valid(world.stream._oak_patch),
				"settle_ms":(Time.get_ticks_usec()-started)/1000.0,"mounts":change.x,"evicts":change.y,
				"max_update_ms":world.stream.update_max_ms,"bytes":OS.get_static_memory_usage(),"nodes":get_node_count()})
	return rows

func screen_counters() -> Dictionary:
	var view := root.get_visible_rect()
	var count := {"sprite_on":0,"sprite_off":0,"light_on":0,"light_off":0,"light_view_pixels":0.0}
	var patch: Node2D = world.stream._oak_patch
	for prop in patch.find_children("*","Sprite2D",true,false):
		var box: Rect2 = prop.get_global_transform_with_canvas() * prop.get_rect()
		var key := "sprite_on" if view.intersects(box) else "sprite_off"
		count[key] += 1
	for fixture in patch.find_children("*","PointLight2D",true,false):
		if fixture.texture == null or not fixture.enabled or not fixture.is_visible_in_tree():
			continue
		var size: Vector2 = fixture.texture.get_size()*fixture.texture_scale
		var local := Rect2(fixture.offset-size*0.5,size)
		var box: Rect2 = fixture.get_global_transform_with_canvas() * local
		var overlap := view.intersection(box)
		count["light_on" if overlap.has_area() else "light_off"] += 1
		count["light_view_pixels"] += overlap.get_area()
	return count
