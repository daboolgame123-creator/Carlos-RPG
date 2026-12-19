extends SceneTree

const Review = preload("review.tscn")
const Store = preload("res://save_store.gd")
var world: Node2D
var checks := 0
var errors: Array[String] = []
var output: String
var results: Array[Dictionary] = []

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if OS.get_environment("CARLOS_NATURE_TEST") != "1" or args.is_empty():
		quit(2)
		return
	output = args[0]
	var visual := DisplayServer.get_name() != "headless"
	if visual:
		root.size = Vector2i(1280,720)
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	world = Review.instantiate()
	root.add_child(world)
	world.set_physics_process(false)
	var plan = world.stream.plan
	var deck: PackedVector2Array = plan.bridges["west_east/central"]
	var middle := (deck[0]+deck[1])*0.5
	var heading := deck[0].direction_to(deck[1])
	await place(middle-heading*180.0)
	check(world.stream.motion_ready(world.player.position,world.player.position),"mounted colliders")
	await travel(middle+heading*180.0,400)
	check(world.player.position.distance_to(middle+heading*180.0)<4.0,"native bridge crossing")
	var bank := Vector2(28360,37417)
	check(not plan.is_clear(bank, []),"native water boundary")
	var left: Node2D = world.stream.authored_tiles.get(&"13:18")
	var right: Node2D = world.stream.authored_tiles.get(&"14:18")
	check(is_instance_valid(left) and is_instance_valid(right),"both authored parts mounted")
	if left != null and right != null:
		check(world.stream.y_sort_enabled
			and left.get_node("Props").y_sort_enabled,"valid sortable scene")
		var scratch := left.duplicate() as Node2D
		scratch.position = Vector2.ZERO
		check(scratch.is_valid(), "valid authoring transform")
		var props := scratch.get_node("Props")
		var added := preload("res://world_blockout/authoring/library/nature/grassland/wild_daisy.tscn").instantiate() as Node2D
		props.add_child(added)
		added.owner = scratch
		added.position = Vector2(700,700)
		added.rotation = 0.35
		var removed := props.get_child(0)
		removed.free()
		var count := props.get_child_count()
		var packed := PackedScene.new()
		check(packed.pack(scratch)==OK,"editor style packed edits")
		var path := "user://p9-nature-authored-roundtrip.tscn"
		check(ResourceSaver.save(packed,path)==OK,"saved edited scene")
		var reopened := (ResourceLoader.load(path,"PackedScene",ResourceLoader.CACHE_MODE_IGNORE) as PackedScene).instantiate()
		var last := reopened.get_node("Props").get_child(-1) as Node2D
		check(reopened.get_node("Props").get_child_count()==count and last.position==added.position
			and is_equal_approx(last.rotation,added.rotation) and last.get_node_or_null("Solid")==null,"reload placement and deletion")
		reopened.free()
		scratch.free()
	await place(Vector2(33550,36518))
	check(not world.stream.authored_tiles.has(&"13:18"),"western scene streamed out")
	await place(middle-heading*120)
	check(world.stream.authored_tiles.has(&"13:18"),"western scene remounted")
	var saved: Dictionary = world.save_checkpoint()
	check(saved.get("ok",false) and world.store.read().get("ok",false),"isolated checkpoint round trip")
	var water: Node2D = world.landscape.water
	var first: float = water.material_water.get_shader_parameter("flow_time")
	for quality in 3:
		world.quality = quality
		await create_timer(0.12).timeout
		check(water.profile==quality,"native water quality "+str(quality))
	check(water.material_water.get_shader_parameter("flow_time")>first,"native water phase advances")
	world.clock.hours = 6.25
	check(world.current_light() != world.clock.daylight(),"original dawn mist modulates light")
	world.clock.hours = 11.0
	check(world.current_light() == world.clock.daylight(),"clear daytime uses world clock")
	if visual:
		await capture(middle,"day")
		world.clock.hours = 22.0
		await capture(middle,"night")
		world.clock.hours = 11.0
		for quality in 3:
			world.quality = quality
			for x in [27940.0,28530.0,28970.0]:
				var y: float = middle.y + heading.y/heading.x*(x-middle.x)
				await place(Vector2(x-45.0,y))
				await measure(Vector2(x+50.0,y),quality)
		var report := FileAccess.open(output.path_join("performance.json"),FileAccess.WRITE)
		report.store_string(JSON.stringify({"adapter":RenderingServer.get_video_adapter_name(),"rows":results},"  "))
	print("P9_NATURE ", "PASS" if errors.is_empty() else "FAIL", " ", checks, " ", errors)
	quit(0 if errors.is_empty() else 1)

func place(point: Vector2) -> void:
	world._preview_pending = false
	world._set_position(point)
	for i in 12:
		world.stream.update_position(point)
		await physics_frame

func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		errors.append(label)
		push_error(label)

func travel(target: Vector2, limit: int) -> void:
	for i in limit:
		await physics_frame
		var distance: Vector2 = target-world.player.position
		if distance.length()<2.0:
			return
		world.step(distance.normalized(),true,1.0/60.0)

func capture(point: Vector2,label: String) -> void:
	await place(point)
	for i in 8:
		await process_frame
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(output.path_join(label+".png"))==OK,label)

func measure(target: Vector2, quality: int) -> void:
	var times: Array[float] = []
	var next := Time.get_ticks_usec()
	var peak := 0
	var local_props := 0
	var traveled := float(world.distance)
	for frame in 125:
		await process_frame
		var direction: Vector2 = world.player.position.direction_to(target)
		if world.player.position.distance_to(target)>3.0:
			world.step(direction,false,1.0/60.0)
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		if frame>=35:
			times.append((now-next)/1000.0)
			peak = maxi(peak,OS.get_static_memory_usage())
			var count := 0
			for prop in get_nodes_in_group("p9_nature"):
				if prop.global_position.distance_to(world.player.position)<420.0:
					count += 1
			local_props = maxi(local_props,count)
		next = now
	times.sort()
	var mean: float = times.reduce(func(total: float, v: float) -> float: return total+v,0.0)/times.size()
	results.append({"quality":quality,"x":target.x,"mean_ms":mean,"p95_ms":times[85],
		"fps":1000.0/mean,"peak_engine_bytes":peak,"nearby_assets":local_props,
		"world_units_traveled":world.distance-traveled})

