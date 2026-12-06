extends SceneTree
## Exercise actual rendered E-input transition; no fake load time or scene.
const Scene=preload("res://game.tscn")
const Cave=preload("res://cave_interior.gd")
var world: Node
var errors: Array[String]=[]
var checks:=0
var folder: String=""
var animation_records: Array[Dictionary]=[]

func _initialize() -> void: call_deferred("run")
func expect(ok: bool,label: String) -> void:
	checks+=1
	if not ok: errors.append(label)

func press_e() -> void:
	var e:=InputEventKey.new()
	e.physical_keycode=KEY_E
	e.pressed=true
	world._unhandled_input(e)
	world._physics_process(1.0/60.0)

func runner_image() -> PackedByteArray:
	var img:=root.get_texture().get_image()
	var dimensions:=img.get_size()
	var center:=Vector2(dimensions)*0.5
	var extent:=Vector2(dimensions)*Vector2(0.32,0.28)
	return img.get_region(Rect2i(Vector2i(center-extent*0.5),Vector2i(extent))).get_data()

func crossing(enter: bool) -> void:
	var source: Vector2=Cave.RETURN_POINT if enter else Cave.EXIT_POINT+Vector2(0,-24)
	var target: Vector2=Cave.ARRIVAL if enter else Cave.RETURN_POINT
	world.player.position=source
	world.player.velocity=Vector2.ZERO
	world._activate_player_camera()
	var hour: float=world.clock.hours
	var hp: int=world.player.hp
	var totals: Dictionary=world._world_explained()
	press_e()
	expect(world._cave_loading_phase==1 and world._cave_loading.visible and world.player.position.distance_to(source)<0.1,"E does not show loading before crossing")
	press_e()
	Input.action_press(&"move_right")
	world._physics_process(1.0/60.0)
	Input.action_release(&"move_right")
	expect(world.player.position.distance_to(source)<0.1 and world.clock.hours==hour and world.player.hp==hp,"transition leaked movement, world time or damage")
	await RenderingServer.frame_post_draw
	expect(world._cave_loading.visible and world._cave_loading_presented,"loading was not presented before commit")
	var first_visible: int=world._cave_loading_first_frame_usec
	var observed_poses: Dictionary={world._cave_loading.drawn_pose:true}
	var path:=folder.path_join("loading-enter.png" if enter else "loading-exit.png")
	expect(root.get_texture().get_image().save_png(path)==OK,"loading screenshot")
	# On exit deliberately delay polling the real resource request, not
	# resource loading itself. An expired minimum must not permit crossing
	# until readiness, attachment and a rendered destination are observed.
	if not enter:
		await create_timer(1.10).timeout
		expect(world._cave_loading_phase==1 and world._cave_loading.visible and world.player.position==source and world.clock.hours==hour,"minimum timer incorrectly completed an uncommitted crossing")
	# Verify the displayed animation changes across actual preparation and
	# attachment, not just an elapsed number or a static loading screenshot.
	var transitions:=0
	var changed:=0
	var max_frame_ms:=0.0
	var stage_timings: Array[Dictionary]=[]
	var prior_usec:=Time.get_ticks_usec()
	for i in 1800:
		var before_phase: int=world._cave_loading_phase
		var before_pose: int=world._cave_loading.drawn_pose
		var before_pixels:=runner_image() if world._cave_loading_presented and before_phase in [1,2] else PackedByteArray()
		var cpu_start:=Time.get_ticks_usec()
		world._process(1.0/60.0)
		var cpu_end:=Time.get_ticks_usec()
		if world._cave_loading_phase==0: break
		await RenderingServer.frame_post_draw
		observed_poses[world._cave_loading.drawn_pose]=true
		var now:=Time.get_ticks_usec()
		max_frame_ms=maxf(max_frame_ms,float(now-prior_usec)/1000.0)
		prior_usec=now
		if world._cave_loading_phase!=before_phase:
			transitions+=1
			stage_timings.append({"phase":world._cave_loading_phase,"main_thread_ms":float(cpu_end-cpu_start)/1000.0,"until_presented_ms":float(now-cpu_end)/1000.0})
			if not before_pixels.is_empty() and before_pose!=world._cave_loading.drawn_pose and before_pixels!=runner_image():
				changed+=1
			expect(root.get_texture().get_image().save_png(folder.path_join(("entry" if enter else "exit")+"-stage-"+str(world._cave_loading_phase)+".png"))==OK,"animated stage screenshot")
	var visible_usec:=Time.get_ticks_usec()-first_visible
	expect(transitions==2 and changed==2,"loading stages did not present distinct runner poses")
	expect(visible_usec>=1000000,"loading closed before one visible second")
	if enter: expect(observed_poses.size()>=3,"one-second interval did not animate")
	expect(world.stream.visible and world._actors.visible,"world remained hidden after crossing")
	animation_records.append({"enter":enter,"stage_transitions":transitions,"distinct_rendered_poses":changed,"unique_poses":observed_poses.size(),"visible_ms":visible_usec/1000.0,"max_observed_frame_ms":max_frame_ms,"stages":stage_timings})
	expect(world._cave_loading_phase==0 and not world._cave_loading.visible,"loading did not finish")
	expect(world.player.position.distance_to(target)<0.1 and world.current_region==(Cave.REGION_ID if enter else &"hollow"),"wrong destination")
	expect(world.stream.loaded.has(Cave.REGION_ID if enter else &"hollow"),"destination terrain not mounted")
	expect(world.clock.hours==hour and world.player.hp==hp and world._world_explained()==totals and world.world_audit().valid,"crossing changed simulation totals")
	expect(world._snapshot.validate(world._snapshot.capture(world)).ok,"crossing produced invalid save")

func run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="): folder=arg.trim_prefix("--output=")
	if folder.is_empty() or DisplayServer.get_name()=="headless": quit(2); return
	DirAccess.make_dir_recursive_absolute(folder)
	world=Scene.instantiate()
	world.boot_mode=&"fresh"; world.persistence_enabled=false
	root.add_child(world)
	world.set_process(false); world.set_physics_process(false); world.clock.set_process(false)
	expect(not world._cave_loading.visible and world._cave_loading_phase==0,"loading visible at startup")
	expect(not world._begin_cave_loading(true),"remote entrance accepted")
	world.stream.ensure_region(&"hollow")
	await crossing(true)
	await crossing(false)
	var proof:={"checks":checks,"errors":errors,"animation":animation_records,"method":"rendered real E interaction, distinct runner pixels at work boundaries; frame stalls measured, not a hardware guarantee"}
	print("CARLOS_CAVE_LOADING ",JSON.stringify(proof))
	world.free()
	quit(0 if errors.is_empty() else 1)
