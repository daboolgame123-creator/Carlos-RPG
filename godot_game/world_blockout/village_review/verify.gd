extends SceneTree

const REVIEW = preload("review.tscn")
const BASELINE = preload("../nature_review/review.tscn")
const SAMPLE = preload("oak_sample.tscn")
const PACK = preload("res://addons/carlos_world_authoring/asset_browser.gd")
const SMALL_GATE := "Gate"
var errors: Array[String] = []
var checks := 0
var output: String
var world: Node2D

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		errors.append(label)
		push_error(label)

func load_area(point: Vector2) -> void:
	world._preview_pending = false
	world._set_position(point)
	for i in 12:
		world.stream.update_position(point)
		await physics_frame

func belongs(at: Vector2, parent: Node) -> bool:
	var query := PhysicsPointQueryParameters2D.new()
	query.position = at
	query.collision_mask = 1
	for item in world.get_world_2d().direct_space_state.intersect_point(query,24):
		if parent.is_ancestor_of(item.collider):return true
	return false

func snapshot(label: String) -> void:
	for i in 6: await process_frame
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(output.path_join(label+".png"))==OK,"capture "+label)

func authoring() -> void:
	var rows: Array = JSON.parse_string(FileAccess.get_file_as_string("res://assets/p9_village/index.json"))
	var ids := {}
	var png := {}
	var imported := 0
	for row: Dictionary in rows:
		check(not ids.has(row.id) and not png.has(row.sha256),"stable distinct asset "+str(row.id))
		ids[row.id]=true
		png[row.sha256]=true
		check(FileAccess.get_sha256(row.png)==row.sha256 and FileAccess.get_sha256(row.pxo)==row.pxo_sha256,"source asset hashes "+str(row.id))
		if not row.scene.is_empty():
			check((load(row.scene) as PackedScene)!=null,"template "+str(row.id))
			imported+=1
	check(rows.size()==106 and imported==97,"complete catalog")
	var sample := SAMPLE.instantiate() as Node2D
	check(sample.is_valid(),"real authored Oak scene")
	var items := sample.get_node("Props")
	var fence := items.get_node("FenceEast") as Node2D
	var target := items.get_node("FenceTurn") as Node2D
	fence.position += Vector2(9,0)
	var move: Variant = PACK.snap_delta(fence,[target])
	check(move is Vector2 and move.is_equal_approx(Vector2(-9,0)),"snap facing modular sockets")
	if move is Vector2:fence.position+=move
	var old := items.get_node("Rope")
	old.free()
	var duplicate := items.get_node("Bucket").duplicate() as Node2D
	items.add_child(duplicate,true)
	duplicate.owner=sample
	duplicate.position=Vector2(85,261)
	var pack := PackedScene.new()
	var file := "user://p9-village-authoring-test.tscn"
	check(pack.pack(sample)==OK and ResourceSaver.save(pack,file)==OK,"save placed, moved and deleted props")
	var loaded := (ResourceLoader.load(file,"PackedScene",ResourceLoader.CACHE_MODE_IGNORE) as PackedScene).instantiate()
	check(loaded.is_valid() and loaded.get_node_or_null("Props/Rope")==null
		and loaded.get_node("Props/"+str(duplicate.name)).position==duplicate.position,"reopen edited props with unchanged validator")
	loaded.free()
	sample.free()

func run() -> void:
	var args := OS.get_cmdline_user_args()
	if OS.get_environment("CARLOS_VILLAGE_TEST")!="1" or args.is_empty():
		quit(2)
		return
	output=args[0]
	var visual:=DisplayServer.get_name()!="headless"
	if visual:
		root.size=Vector2i(1280,720)
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	authoring()
	world=REVIEW.instantiate()
	root.add_child(world)
	world.set_physics_process(false)
	var oak: Vector2=world.stream.plan.site_position("oak")
	await load_area(oak+Vector2(0,83))
	var resident: Node2D=world.stream._oak_patch
	check(is_instance_valid(resident) and resident.scene_file_path.ends_with("oak_sample.tscn"),"native stream mounts authored Oak")
	if resident == null or not resident.has_node("Props/Gate"):
		quit(1)
		return
	var gate: Node2D=resident.get_node("Props/"+SMALL_GATE)
	var lamp: Node2D=resident.get_node("Props/PostLamp")
	var wind: Sprite2D=resident.get_node("Props/Windmill/Wheel")
	var at:=gate.global_position
	var angle:=wind.rotation
	world.clock.hours=22.0
	await create_timer(.25).timeout
	check(lamp.get_node("Glow").enabled and not is_equal_approx(angle,wind.rotation),"resident lamps and original mill movement")
	check(belongs(at,gate),"gate initially closed")
	check(await gate.toggle(at-Vector2(0,22)),"open resident gate")
	await physics_frame
	await physics_frame
	check(not belongs(at,gate),"open gate clears passage")
	await load_area(at-Vector2(0,39))
	for i in 46:
		await physics_frame
		world.step(Vector2.DOWN,false,1.0/60.0)
	check(world.player.position.y>at.y+10,"live motion through passage")
	var save: Dictionary=world.save_checkpoint()
	check(save.get("ok",false) and world.store.read().get("ok",false)
		and world._review_save_path()=="user://saves/tests/p9-village-review","isolated checkpoint")
	await load_area(oak+Vector2(5700,0))
	check(not is_instance_valid(world.stream._oak_patch),"Oak unmounts")
	await load_area(oak+Vector2(0,83))
	resident=world.stream._oak_patch
	gate=resident.get_node("Props/Gate")
	await create_timer(.15).timeout
	check(not gate.opened and belongs(gate.global_position,gate),"gate initializes closed after eviction")
	check(resident.get_node("Props/PostLamp/Glow").enabled,"lamp restores current night after remount")
	var native := resident.get_node("Props/PostLamp/Glow") as PointLight2D
	var local := resident.get_node("Props/PostLamp/LocalGlow") as Sprite2D
	check(local.visible and not native.visible and native.enabled,"balanced glow remounts with active lamp but uses sprite")
	world.quality = world.Quality.LOW
	await process_frame
	await process_frame
	check(local.visible and not native.visible,"light tier uses local sprite")
	world.quality = world.Quality.FULL
	await process_frame
	await process_frame
	check(not local.visible and native.visible and native.enabled,"full tier restores original light")
	world.clock.hours = 11.0
	await process_frame
	await process_frame
	check(not native.enabled and not local.visible,"lantern switches off by day")
	world.clock.hours = 22.0
	world.quality = world.Quality.BALANCED
	if not visual:
		await verify_remount_memory(oak)
	if visual:
		world.camera.zoom=Vector2.ONE*0.68
		await load_area(oak+Vector2(122,114))
		world.clock.hours=11
		await snapshot("oak-day")
		world.clock.hours=22
		await snapshot("oak-night")
		await load_area(Vector2(28300,37312))
		world.clock.hours=11
		await snapshot("river")
		var rows := await benchmark(oak)
		var file := FileAccess.open(output.path_join("performance.json"),FileAccess.WRITE)
		file.store_string(JSON.stringify({"adapter":RenderingServer.get_video_adapter_name(),"rows":rows},"  "))
		file.close()
	print("P9_VILLAGE ", "PASS" if errors.is_empty() else "FAIL"," ",checks," ",errors)
	world.free()
	world = null
	await process_frame
	quit(0 if errors.is_empty() else 1)

func verify_remount_memory(oak: Vector2) -> void:
	var loaded_at := oak + Vector2(0,83)
	var distant := oak + Vector2(5700,0)
	for cycle in 5:
		await load_area(distant)
		await load_area(loaded_at)
	await process_frame
	var initial_nodes := get_node_count()
	var initial_bytes := OS.get_static_memory_usage()
	var peak := initial_bytes
	for cycle in 24:
		await load_area(distant)
		await load_area(loaded_at)
		await process_frame
		peak = maxi(peak, OS.get_static_memory_usage())
		var patch: Node2D = world.stream._oak_patch
		check(is_instance_valid(patch) and patch.has_node("Props/PostLamp/LocalGlow")
			and get_node_count() == initial_nodes, "fixed node count after fixture remount")
	var end := OS.get_static_memory_usage()
	print("P9_VILLAGE_MEMORY cycles=24 nodes=",initial_nodes," start=",initial_bytes," end=",end," peak=",peak)
	check(peak - initial_bytes <= 262144, "bounded fixture remount memory after warm-up")

func benchmark(oak: Vector2) -> Array:
	var rows := []
	for upgraded in [true,false]:
		world.free()
		world=(REVIEW if upgraded else BASELINE).instantiate()
		root.add_child(world)
		world.set_physics_process(false)
		world.camera.zoom=Vector2.ONE*0.68
		for tier in 3:
			world.quality=tier
			for night in [false,true]:
				world.clock.hours=22.0 if night else 11.0
				for route in [Vector2(-235,43),Vector2(15,281)]:
					await load_area(oak+route)
					rows.append(await measure(upgraded,tier,night,route.y))
	return rows

func measure(upgraded: bool,tier: int,night: bool,route: float) -> Dictionary:
	var samples: Array[float]=[]
	var prior:=Time.get_ticks_usec()
	var moved:=0.0
	var peak:=0
	var density:=0
	for i in 85:
		await physics_frame
		var before: Vector2=world.player.position
		world.step(Vector2.RIGHT if i<54 else Vector2.LEFT,false,1.0/60.0)
		moved+=before.distance_to(world.player.position)
		await RenderingServer.frame_post_draw
		var now:=Time.get_ticks_usec()
		if i>=25:
			samples.append((now-prior)/1000.0)
			peak=maxi(peak,OS.get_static_memory_usage())
			if i%15==0 and is_instance_valid(world.stream._oak_patch):
				var nearby:=0
				for prop in world.stream._oak_patch.get_node("Props").get_children():
					if prop.global_position.distance_to(world.player.global_position)<190:
						nearby+=1
				density=maxi(density,nearby)
		prior=now
	samples.sort()
	return {"village":upgraded,"quality":tier,"night":night,"route":route,
		"p95_ms":samples[56],"frame_ms":samples,"engine_bytes":peak,"moved_units":moved,"nearby_props":density}
