extends SceneTree
## Exercise actual rendered E-input transition; no fake load time or scene.
const Scene=preload("res://game.tscn")
const Cave=preload("res://cave_interior.gd")
var world: Node
var errors: Array[String]=[]
var checks:=0
var folder: String=""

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
	var path:=folder.path_join("loading-enter.png" if enter else "loading-exit.png")
	expect(root.get_texture().get_image().save_png(path)==OK,"loading screenshot")
	# Drive the actual process until the resource is ready, mounted and drawn.
	for i in 1800:
		world._process(1.0/60.0)
		if world._cave_loading_phase==0: break
		await process_frame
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
	var proof:={"checks":checks,"errors":errors,"method":"rendered real interaction path; simulation paused only during crossing"}
	print("CARLOS_CAVE_LOADING ",JSON.stringify(proof))
	world.free()
	quit(0 if errors.is_empty() else 1)
