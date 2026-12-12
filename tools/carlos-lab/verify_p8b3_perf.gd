extends SceneTree
## A/B/C on the same displayed Godot scene. No simulation-time or state
## changes are coupled to quality. This static frame probe is not owner FPS.
const SCENE = preload("res://game.tscn")
const POINT := Vector2(2311,306)
var errors: Array[String] = []

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=2 or DisplayServer.get_name()=="headless" or OS.get_environment("CARLOS_P8B3_TEST")!="1" or DirAccess.dir_exists_absolute(ProjectSettings.globalize_path("user://saves")):
		quit(2); return
	var mode:=args[0]
	var path:=args[1]
	if not path.is_absolute_path() or not mode in ["baseline","full","calm"]:
		quit(2); return
	var world:=SCENE.instantiate()
	world.boot_mode=&"fresh"
	world.persistence_enabled=false
	world.character_id="p8b3perf"
	world.initial_character_name="قياس جسر الحصى"
	root.add_child(world)
	current_scene=world
	world.set_physics_process(false)
	world.player.position=POINT
	world.player.velocity=Vector2.ZERO
	world.player.reset_physics_interpolation()
	world.clock.hours=23.0
	world._activate_player_camera()
	world._update_context(false)
	world._update_environment()
	world.hud._toast_card.hide()
	if not world.stream.ensure_region(&"forest") or not is_instance_valid(world._p8_bridge_art): quit(3); return
	var art: Node2D=world._p8_bridge_art
	if mode=="calm":
		if not art.has_method("set_decorative_motion"): quit(4); return
		art.set_decorative_motion(false)
	Engine.max_fps=0
	for j in 65: await RenderingServer.frame_post_draw
	var dims:=root.get_texture().get_image().get_size()
	if dims!=Vector2i(1280,720): errors.append("unexpected actual viewport")
	var previous:=Time.get_ticks_usec()
	var times: Array[float]=[]
	var calls: Array[float]=[]
	for j in 120:
		await RenderingServer.frame_post_draw
		var now:=Time.get_ticks_usec()
		times.append(float(now-previous)/1000.0)
		calls.append(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		previous=now
	times.sort()
	calls.sort()
	if world.player.position!=POINT or world.clock.hours!=23.0 or world.clock.rate!=1 or Engine.time_scale!=1.0: errors.append("nonidentical sample state")
	var data:={"profile":mode,"median_ms":times[59],"p95_ms":times[113],"max_ms":times[-1],"draw_calls_median":calls[59],
		"frames":times.size(),"warmup":65,"width":dims.x,"height":dims.y,"errors":errors,
		"adapter": RenderingServer.get_video_adapter_name(),"point":[POINT.x,POINT.y],"hour":world.clock.hours}
	var file:=FileAccess.open(path,FileAccess.WRITE)
	if file==null: quit(5); return
	file.store_line(JSON.stringify(data))
	print("P8B3_PERF ",JSON.stringify(data))
	quit(0 if errors.is_empty() else 1)
