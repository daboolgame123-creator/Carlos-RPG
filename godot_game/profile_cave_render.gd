extends SceneTree
## Opt-in renderer diagnostic. Frozen simulation for like-for-like scene cost;
## not a real-play FPS guarantee. No changes to lights, materials or resolution.
const Scene=preload("res://game.tscn")
const Cave=preload("res://cave_interior.gd")
var world: Node
var samples: Array[Dictionary]=[]
var folder: String=""
var failures: Array[String]=[]

func _initialize() -> void: call_deferred("run")

func inspect_scene(label: String) -> void:
	world._update_environment()
	world._update_context()
	world._activate_player_camera()
	world.hud._toast_card.hide()
	for i in 45: await RenderingServer.frame_post_draw
	var times:=PackedFloat64Array()
	var draws:=PackedFloat64Array()
	var primitives:=PackedFloat64Array()
	var previous:=Time.get_ticks_usec()
	for i in 120:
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
	if root.get_texture().get_image().save_png(path)!=OK: failures.append("capture "+label)
	print("CARLOS_CAVE_RENDER_SAMPLE ",JSON.stringify(row))

func draws_sum(values: PackedFloat64Array) -> float:
	var total:=0.0
	for value in values: total+=value
	return total

func count_lights(node: Node) -> int:
	var count:=1 if node is PointLight2D else 0
	for child in node.get_children(): count+=count_lights(child)
	return count

func run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="): folder=arg.trim_prefix("--output=")
	if folder.is_empty() or DisplayServer.get_name()=="headless": quit(2); return
	DirAccess.make_dir_recursive_absolute(folder)
	Engine.max_fps=0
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
	await inspect_scene("02-cave-entry")
	world.player.position=Cave.ORIGIN+Vector2(480,366)
	await inspect_scene("03-main-chamber")
	world.player.position=Cave.ARRIVAL
	await inspect_scene("04-cave-entry-warm")
	var result: Dictionary={"samples":samples,"first_cross_cpu_ms":mount_ms,"errors":failures,"adapter":RenderingServer.get_video_adapter_name(),"method":"uncapped rendered frames; frozen simulation; identical window size; no quality changes"}
	var file:=FileAccess.open(folder.path_join("profile.json"),FileAccess.WRITE)
	if file==null: failures.append("profile file")
	else: file.store_string(JSON.stringify(result,"\t"))
	print("CARLOS_CAVE_RENDER_PROFILE ",JSON.stringify(result))
	world.free()
	quit(0 if failures.is_empty() else 1)
