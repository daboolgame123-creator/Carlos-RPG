extends SceneTree
## Native OpenGL frame intervals. Authored coordinates control the benchmark,
## not the separate journey gate. No claims about the owner's hardware.
const GAME = preload("res://game.tscn")
const Quality = preload("res://presentation/p8d_slice_quality.gd")
const BRIDGE := Vector2(2311,306)
var world: Node
var errors: Array[String]=[]
var results: Array[Dictionary]=[]

func _initialize() -> void:
	call_deferred("_run")

func sample(label: String, quality: int, stable: bool) -> void:
	world._set_slice_quality(quality)
	for i in 24: await RenderingServer.frame_post_draw
	var last:=Time.get_ticks_usec()
	var durations: Array[float]=[]
	var calls: Array[float]=[]
	for i in 60:
		await RenderingServer.frame_post_draw
		var now:=Time.get_ticks_usec()
		durations.append(float(now-last)/1000.0)
		last=now
		calls.append(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	durations.sort()
	calls.sort()
	if stable and (world.player.position!=BRIDGE or world.clock.hours!=23.0 or world._slice_quality!=quality):
		errors.append("matched test changed position, night or profile")
	results.append({"scene":label,"quality":quality,"frames":durations.size(),"p50_ms":durations[29],
		"p95_ms":durations[56],"worst_ms":durations[-1],"draw_calls_p50":calls[29]})

func _run() -> void:
	var args:=OS.get_cmdline_user_args()
	if DisplayServer.get_name()=="headless" or OS.get_environment("CARLOS_P8E_TEST")!="1" or args.size() not in [1, 2] or not args[0].is_absolute_path() or DirAccess.dir_exists_absolute(ProjectSettings.globalize_path("user://saves")):
		quit(2)
		return
	var expected_size := Vector2i(1280, 720)
	if args.size() == 2:
		var dimensions := args[1].split("x")
		if dimensions.size() != 2 or not dimensions[0].is_valid_int() or not dimensions[1].is_valid_int():
			quit(2)
			return
		expected_size = Vector2i(int(dimensions[0]), int(dimensions[1]))
	Engine.max_fps=0
	world=GAME.instantiate()
	world.boot_mode=&"fresh"
	world.persistence_enabled=false
	world.character_id="p8e-perf"
	root.add_child(world)
	current_scene=world
	await sample("village_live",Quality.FULL,false)
	world.set_physics_process(false)
	world.clock.set_process(false)
	if not world.stream.ensure_region(&"forest"): errors.append("forest preload failed")
	world.player.position=BRIDGE
	world.player.velocity=Vector2.ZERO
	world.player.reset_physics_interpolation()
	world.clock.hours=23.0
	world._activate_player_camera()
	world._update_context(false)
	world._update_environment()
	world.hud._toast_card.hide()
	for profile in [Quality.FULL,Quality.BALANCED,Quality.LOW,Quality.LOW,Quality.BALANCED,Quality.FULL]:
		await sample("bridge_night_matched",profile,true)
	var size:=root.get_texture().get_image().get_size()
	if size != expected_size: errors.append("unexpected viewport: " + str(size))
	var format:={"frames_total":420,"adapter":RenderingServer.get_video_adapter_name(),
		"display":DisplayServer.get_name(),"size":[size.x,size.y],"errors":errors,"samples":results}
	var f:=FileAccess.open(args[0],FileAccess.WRITE)
	if f==null: quit(3); return
	f.store_line(JSON.stringify(format))
	print("P8E_PERFORMANCE ",JSON.stringify(format))
	world.queue_free()
	await process_frame
	quit(0 if errors.is_empty() else 1)
