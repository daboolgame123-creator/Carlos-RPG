extends SceneTree
## Opt-in renderer diagnostic. Frozen simulation for like-for-like scene cost;
## not a real-play FPS guarantee. No changes to lights, materials or resolution.
const Scene=preload("res://game.tscn")
const Cave=preload("res://cave_interior.gd")
var world: Node
var samples: Array[Dictionary]=[]
var folder: String=""
var failures: Array[String]=[]
var comparisons: Array[Dictionary]=[]
var capture: Image
const SAMPLES:=60
const WARMUP:=15

func _initialize() -> void: call_deferred("run")

func inspect_scene(label: String) -> void:
	world._update_environment()
	world._update_context()
	world._activate_player_camera()
	world.hud._toast_card.hide()
	for i in WARMUP: await RenderingServer.frame_post_draw
	var times:=PackedFloat64Array()
	var draws:=PackedFloat64Array()
	var primitives:=PackedFloat64Array()
	var previous:=Time.get_ticks_usec()
	for i in SAMPLES:
		await RenderingServer.frame_post_draw
		var now:=Time.get_ticks_usec()
		times.append(float(now-previous)/1000.0)
		previous=now
		draws.append(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		primitives.append(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	var row: Dictionary=world.probe._summary(times)
	row["scene"]=label
	row["draw_calls_mean"]=draws_sum(draws)/draws.size()
	row["primitives_mean"]=draws_sum(primitives)/primitives.size()
	row["texture_size"]=str(root.get_texture().get_size())
	row["player_position"]=str(world.player.position)
	row["loaded_regions"]=str(world.stream.loaded.keys())
	row["lights"]=count_lights(world.stream)
	samples.append(row)
	var path:=folder.path_join(label+".png")
	capture=root.get_texture().get_image()
	if capture.save_png(path)!=OK: failures.append("capture "+label)
	print("CARLOS_CAVE_RENDER_SAMPLE ",JSON.stringify(row))

func draws_sum(values: PackedFloat64Array) -> float:
	var total:=0.0
	for value in values: total+=value
	return total

func count_lights(node: Node) -> int:
	var count:=1 if node is PointLight2D else 0
	for child in node.get_children(): count+=count_lights(child)
	return count

func compare_images(label: String,before: Image,after: Image) -> void:
	if before.get_size()!=after.get_size():
		failures.append(label+" size mismatch")
		return
	before.convert(Image.FORMAT_RGBA8)
	after.convert(Image.FORMAT_RGBA8)
	var a:=before.get_data()
	var b:=after.get_data()
	var maximum:=0
	var difference:=0
	var changed:=0
	for offset in range(0,a.size(),4):
		var d:=maxi(absi(int(a[offset])-int(b[offset])),maxi(absi(int(a[offset+1])-int(b[offset+1])),absi(int(a[offset+2])-int(b[offset+2]))))
		maximum=maxi(maximum,d)
		difference+=d
		if d>2: changed+=1
	var pixels:=before.get_width()*before.get_height()
	var record: Dictionary={"view":label,"pixels":pixels,"max_channel_delta":maximum,"mean_max_rgb_delta":float(difference)/pixels,"pixels_above_2":changed,"ratio_above_2":float(changed)/pixels}
	comparisons.append(record)
	print("CARLOS_CAVE_VISUAL_PARITY ",JSON.stringify(record))
	# Permit only very small edge rasterization/rounding differences.
	# No wholesale lighting, color or detail differences are acceptable.
	if record.ratio_above_2>0.001 or record.mean_max_rgb_delta>0.1:
		failures.append(label+" render changed beyond tolerance")

func compare_view(cave: Node,label: String,point: Vector2,measure:=true) -> void:
	world.player.position=point
	world.player.reset_physics_interpolation()
	world._activate_player_camera()
	if measure:
		cave.set_terrain_batched(false)
		await inspect_scene(label+"-original")
		var original:=capture
		var old: Dictionary=samples[-1]
		cave.set_terrain_batched(true)
		await inspect_scene(label+"-batched")
		var optimized: Dictionary=samples[-1]
		compare_images(label,original,capture)
		if optimized.draw_calls_mean>=old.draw_calls_mean*0.60:
			failures.append(label+" draw calls did not drop at least 40 percent")
	else:
		cave.set_terrain_batched(false)
		for i in 4: await RenderingServer.frame_post_draw
		var original:=root.get_texture().get_image()
		original.save_png(folder.path_join(label+"-original.png"))
		cave.set_terrain_batched(true)
		for i in 4: await RenderingServer.frame_post_draw
		var optimized:=root.get_texture().get_image()
		optimized.save_png(folder.path_join(label+"-batched.png"))
		compare_images(label,original,optimized)

func run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="): folder=arg.trim_prefix("--output=")
	if folder.is_empty() or DisplayServer.get_name()=="headless": quit(2); return
	DirAccess.make_dir_recursive_absolute(folder)
	Engine.max_fps=0
	root.mode=Window.MODE_WINDOWED
	root.size=Vector2i(1280,720)
	world=Scene.instantiate()
	world.boot_mode=&"fresh"; world.persistence_enabled=false
	root.add_child(world)
	world.set_process(false); world.set_physics_process(false); world.clock.set_process(false)
	world.stream.ensure_region(&"hollow")
	world.player.position=Cave.OUTSIDE_PORTAL
	world.stream.update_position(world.player.position)
	await inspect_scene("01-outside")
	var before:=Time.get_ticks_usec()
	var entered: bool=world._cross_cave(true)
	var mount_ms:=float(Time.get_ticks_usec()-before)/1000.0
	if not entered or not Cave.contains(world.player.position): failures.append("entry failed")
	if world._cave_fade_tween!=null and world._cave_fade_tween.is_valid(): world._cave_fade_tween.kill()
	world._cave_fade.modulate.a=0.0
	world.hud._toast_card.hide()
	var cave: Node=world.stream.loaded[Cave.REGION_ID]
	await compare_view(cave,"02-cave-entry",Cave.ARRIVAL)
	await compare_view(cave,"03-main-chamber",Cave.ORIGIN+Vector2(480,366))
	# Also compare the secret wing, with its independent light and closed/open
	# chest overlays, without changing persistent world or loot state.
	await compare_view(cave,"04-secret-closed",Cave.SECRET_SWITCH,false)
	cave.set_secret_state(true,true)
	await compare_view(cave,"05-secret-open",Cave.SECRET_CHEST,false)
	cave.set_secret_state(false,false)
	if cave._terrain_batch==null or not cave._terrain_batch.valid or cave._terrain_batch.primitive_count<1000:
		failures.append("terrain batch unavailable or incomplete")
	var result: Dictionary={"samples":samples,"comparisons":comparisons,"first_cross_cpu_ms":mount_ms,"errors":failures,"adapter":RenderingServer.get_video_adapter_name(),"method":"same-scene original/batched uncapped rendered A/B; frozen simulation; original live lighting and output resolution; pixel comparisons"}
	var file:=FileAccess.open(folder.path_join("profile.json"),FileAccess.WRITE)
	if file==null: failures.append("profile file")
	else: file.store_string(JSON.stringify(result,"\t"))
	print("CARLOS_CAVE_RENDER_PROFILE ",JSON.stringify(result))
	world.free()
	quit(0 if failures.is_empty() else 1)
