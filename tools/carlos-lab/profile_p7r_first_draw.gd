extends SceneTree
## A rendered diagnostic, not a performance target or a change to the game.
var stage: String
var measure_cpu_only:=false
var _pre_usec:=0
var _post_usec:=0
var _render_usec:=0
var _result: Dictionary={}

func _initialize() -> void:
	call_deferred("_run")

func _before_draw() -> void:
	_pre_usec=Time.get_ticks_usec()

func _after_draw() -> void:
	_post_usec=Time.get_ticks_usec()
	_render_usec=_post_usec-_pre_usec if _pre_usec>0 else -1

func _finish(error: String) -> void:
	print("CARLOS_P7R_STARTUP ", JSON.stringify({
		"stage":stage, "cpu_only":measure_cpu_only, "display":DisplayServer.get_name(),
		"adapter":RenderingServer.get_video_adapter_name(), "driver":RenderingServer.get_current_rendering_driver_name(),
		"measures":_result,"error":error,
	}))
	quit(0 if error.is_empty() else 1)

func _frame(name: String, began: int, ready: int) -> void:
	await RenderingServer.frame_post_draw
	var first: int=_post_usec
	var first_render: int=_render_usec
	var last: int=first
	var durations: Array[float]=[]
	for i in 60:
		await RenderingServer.frame_post_draw
		durations.append((_post_usec-last)/1000.0)
		last=_post_usec
	durations.sort()
	_result[name]={
		"setup_ms":(ready-began)/1000.0,
		"ready_to_first_post_ms":(first-ready)/1000.0,
		"begin_to_first_post_ms":(first-began)/1000.0,
		"first_pre_to_post_ms":first_render/1000.0,
		"later_frames":durations.size(),"later_p95_ms":durations[56],"later_max_ms":durations[-1],
	}

func _run() -> void:
	var args:=OS.get_cmdline_user_args()
	stage=args[0] if not args.is_empty() else ""
	measure_cpu_only="--cpu-only" in args
	if not stage in ["blank","immediate","normal"]:
		_finish("unknown probe case")
		return
	if OS.get_environment("CARLOS_P7R_STARTUP")!="1" or DirAccess.dir_exists_absolute(ProjectSettings.globalize_path("user://saves")):
		_finish("fresh synthetic save path required")
		return
	if (DisplayServer.get_name()=="headless") != measure_cpu_only or (measure_cpu_only and stage=="blank"):
		_finish("render/CPU mode mismatch")
		return
	Engine.max_fps=60
	RenderingServer.frame_pre_draw.connect(_before_draw)
	RenderingServer.frame_post_draw.connect(_after_draw)
	var began:=Time.get_ticks_usec()
	if stage=="blank":
		var label:=ColorRect.new()
		label.color=Color("#2d4d58")
		label.size=Vector2(640,360)
		root.add_child(label)
		await _frame("blank",began,Time.get_ticks_usec())
		_finish("")
		return
	var scene: PackedScene=load("res://game.tscn")
	_result["resource_load_ms"]=(Time.get_ticks_usec()-began)/1000.0
	var menu:=scene.instantiate()
	menu.force_boot_menu=true
	menu.test_persistence_override=true
	root.add_child(menu)
	current_scene=menu
	var boot_ready:=Time.get_ticks_usec()
	_result["menu_setup_ms"]=(boot_ready-began)/1000.0
	if stage=="normal" and not measure_cpu_only:
		await _frame("menu",began,boot_ready)
		# Unlike the immediate historical fixture, wait for the active player
		# session of a subsequent frame before asking the real menu to create.
		await process_frame
	var create_start:=Time.get_ticks_usec()
	menu.session_menu._request_new()
	menu.session_menu._name.text="ملف اختبار الرسم"
	menu.session_menu._request_new()
	var world:=current_scene
	if world==menu or not world.session_started or not world.load_result.ok:
		_finish("real menu did not create the synthetic character")
		return
	var create_end:=Time.get_ticks_usec()
	_result["create_request_ms"]=(create_end-create_start)/1000.0
	if not measure_cpu_only:
		# From synchronous scene return, just like the P7F first sample, but
		# keep it separate from the following 60 draw-to-draw intervals.
		await _frame("world",create_start,create_end)
	_finish("")
