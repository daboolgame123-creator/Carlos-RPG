extends SceneTree
const Scene=preload("res://p4c/p4c.tscn")
var checks:=0
var errors: Array[String]=[]
var folder:=""
var rendered:=false
var frames:=1200
var metrics: Array[Dictionary]=[]

func _initialize() -> void: call_deferred("run")
func expect(ok: bool,label: String) -> void:
	checks+=1
	if not ok: errors.append(label); push_error(label)

func make_scene() -> Node2D:
	var n:=Scene.instantiate()
	n.automated=true
	root.add_child(n)
	n.set_physics_process(false)
	return n

func capture(label: String) -> void:
	if not rendered: return
	await process_frame
	await RenderingServer.frame_post_draw
	var img:=root.get_texture().get_image()
	expect(img.save_png(folder.path_join(label+".png"))==OK,"capture "+label)

func fixed_step(n: Node,count: int) -> void:
	for i in count:
		await physics_frame
		n._physics_process(1.0/60.0)

func trace(dynamic: bool) -> Array:
	var n:=make_scene()
	n.set_style(dynamic,true)
	await physics_frame
	var samples:=[]
	for i in 150:
		if i==10: n.attack_pending=true
		if i==45: n.roll_pending=true
		n.automation_move=Vector2.LEFT if i<45 else (Vector2.DOWN if i<70 else Vector2.RIGHT)
		await fixed_step(n,1)
		var t: Dictionary=n.combat.threats[0].duplicate(true)
		t.erase("actor")
		samples.append({"p":n.player.position,"hp":n.player.hp,"t":t,"resources":n.combat.resources.state.duplicate(true),"roll":n.dodge.state.duplicate(true)})
	n.free()
	await process_frame
	return samples

func functional() -> void:
	var n:=make_scene()
	await physics_frame
	var signature: Dictionary=n.gameplay_signature()
	for use_dynamic in [false,true]:
		for dark in [false,true]:
			n.set_style(use_dynamic,dark)
			expect(n.gameplay_signature()==signature,"graphics changed gameplay state")
			expect(n.lights.filter(func(l): return l.enabled).size()==(3 if dark else 1) if use_dynamic else n.lights.all(func(l): return not l.enabled),"light budget")
	# Tree: clear path in front, clear path behind, solid trunk at foot.
	var tree: Node2D=n.props[0]
	n.player.position=tree.position+Vector2(-30,16)
	await physics_frame
	n.automation_move=Vector2.RIGHT
	await fixed_step(n,30)
	expect(n.player.position.x>tree.position.x+20,"cannot walk in front of tree")
	n.player.position=tree.position+Vector2(-30,-35)
	n.player.reset_physics_interpolation()
	await physics_frame
	await fixed_step(n,30)
	expect(n.player.position.x>tree.position.x+20,"cannot walk behind crown")
	n.player.position=tree.position+Vector2(0,-35)
	n.automation_move=Vector2.ZERO
	await fixed_step(n,20)
	expect(tree.faded and tree.front.modulate.a<=0.31,"cover does not fade")
	await capture("behind-tree")
	n.player.position=tree.position+Vector2(0,18)
	await fixed_step(n,20)
	expect(not tree.faded and tree.front.modulate.a>=0.99,"front cover fails to restore")
	await capture("in-front-tree")
	n.player.position=tree.position+Vector2(-30,0)
	await physics_frame
	n.automation_move=Vector2.RIGHT
	await fixed_step(n,30)
	expect(n.player.position.x<tree.position.x-12,"tree trunk collision missing")
	# The actual arch opening is walkable between the independent pillars.
	var arch: Node2D=n.props[3]
	n.player.position=arch.position+Vector2(0,30)
	n.automation_move=Vector2.UP
	await physics_frame
	await fixed_step(n,40)
	expect(n.player.position.y<arch.position.y-30,"arch opening blocked")
	n.automation_move=Vector2.ZERO
	# Existing roll integration; no enemy within range on the left clearing.
	n.player.position=n.ORIGIN+Vector2(210,303)
	n.player.facing=Vector2.RIGHT
	n.combat.resources.reset()
	await physics_frame
	var start: Vector2=n.player.position
	expect(n.begin_roll(Vector2.RIGHT),"native roll rejected")
	await fixed_step(n,12)
	expect(absf(n.player.position.distance_to(start)-68.0)<0.7,"native roll distance")
	expect(absf(n.combat.resources.state.stamina-82.0)<0.01,"native roll stamina")
	# Real attack contact, tell and hit audio. Do not directly inject damage.
	n.reset_encounter()
	n.player.position=n.enemy.position-Vector2(26,0)
	n.player.facing=Vector2.RIGHT
	await physics_frame
	n.attack_pending=true
	await fixed_step(n,32)
	expect(n.enemy.hp<7,"normal sword attack failed actual contact")
	expect(n.combat.hit_audio.events>0,"native contact audio absent")
	await capture("sword-contact")
	n.reset_encounter()
	n.player.position=n.enemy.position-Vector2(40,0)
	await physics_frame
	var saw_tell:=false
	for i in 120:
		await fixed_step(n,1)
		if n.enemy._warn_time>0 and not saw_tell:
			saw_tell=true
			await capture("body-warning")
	expect(saw_tell and n.cue_count>0,"body warning not reached")
	expect(n.player.hp<8,"enemy never applied actual damage")
	expect(n.audio.step_events>0 and n.audio.tell_events>0,"surface/tell audio not exercised")
	n.free()
	await process_frame
	var a:=await trace(false)
	var b:=await trace(true)
	expect(a==b,"A/B deterministic gameplay trace mismatch")
	write_json("functional.json",{"checks":checks,"errors":errors,"trace_frames_each":150,"same_trace":a==b,"scope":"sample only; native Combat/Actor/Dodge; real physics and damage"})

func percentile(sorted: Array,value: float) -> float:
	return sorted[mini(sorted.size()-1,int(float(sorted.size()-1)*value))]

func benchmark() -> void:
	for mode in ["A-day","B-day","A-night","B-night"]:
		print("P4C_BENCH_BEGIN ",mode)
		var n:=make_scene()
		n.set_style(mode.begins_with("B"),mode.ends_with("night"))
		# Keep identical world state for render comparison. Animated water,
		# foliage and all scene nodes remain active; combat is intentionally fixed.
		for i in 180: await process_frame
		await capture(mode)
		var samples: Array[float]=[]
		var csv:="frame,wall_ms,process_ms,static_bytes\n"
		var last:=Time.get_ticks_usec()
		for i in frames:
			await process_frame
			var now:=Time.get_ticks_usec()
			var wall:=float(now-last)/1000.0
			last=now
			samples.append(wall)
			# GPU memory queries can stall this legacy ANGLE driver. Query
			# that monitor only after the timed window, never once per frame.
			csv+="%d,%.5f,%.5f,%d\n" % [i,wall,Performance.get_monitor(Performance.TIME_PROCESS)*1000.0,Performance.get_monitor(Performance.MEMORY_STATIC)]
			if i%300==0: print("P4C_BENCH_FRAME ",mode," ",i," ",wall)
		var csv_file:=FileAccess.open(folder.path_join(mode+"-frames.csv"),FileAccess.WRITE)
		csv_file.store_string(csv)
		var total:=0.0
		var stalls:=0
		for value in samples:
			total+=value
			if value>50: stalls+=1
		samples.sort()
		metrics.append({"mode":mode,"frames":frames,"mean_ms":total/frames,"fps_from_mean":1000.0/(total/frames),"p50_ms":percentile(samples,0.50),"p95_ms":percentile(samples,0.95),"p99_ms":percentile(samples,0.99),"over_50ms":stalls,"static_bytes":Performance.get_monitor(Performance.MEMORY_STATIC),"static_peak_bytes":Performance.get_monitor(Performance.MEMORY_STATIC_MAX),"video_bytes":Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED),"draw_calls":Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),"objects":Performance.get_monitor(Performance.OBJECT_NODE_COUNT),"startup_usec":n.spawn_time_usec,"viewport":str(root.get_texture().get_size())})
		n.free()
		await process_frame
	write_json("benchmark.json",{"engine":Engine.get_version_info(),"os":OS.get_name()+" "+OS.get_version(),"cpu":OS.get_processor_name(),"threads":OS.get_processor_count(),"memory":OS.get_memory_info(),"gpu":RenderingServer.get_video_adapter_name(),"driver":RenderingServer.get_current_rendering_method(),"display":DisplayServer.get_name(),"user_data_dir":OS.get_user_data_dir(),"window":str(root.size),"vsync":DisplayServer.window_get_vsync_mode(),"max_fps":Engine.max_fps,"method":"normal render loop, uncapped wall intervals; 180 warmup + 1200 measured; fixed combat snapshot, animated water/foliage; memory/draw-call summary queries after timing; not whole-game or hardware-tier certification","runs":metrics})

func resolutions() -> void:
	# Capture final output pixels as well as the 640x360 native screenshots.
	# A 640x360 SubViewport is composed with nearest integer scaling onto an
	# unscaled root; this exposes letterboxing at off-grid output sizes.
	var viewport:=SubViewport.new()
	viewport.size=Vector2i(640,360)
	viewport.world_2d=World2D.new()
	viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var n:=Scene.instantiate()
	n.automated=true
	viewport.add_child(n)
	n.set_physics_process(false)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	root.content_scale_size=Vector2i.ZERO
	var output:=TextureRect.new()
	output.texture=viewport.get_texture()
	output.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
	root.add_child(output)
	var records:=[]
	for size in [Vector2i(640,360),Vector2i(1280,720),Vector2i(1366,768),Vector2i(1920,1080)]:
		root.size=size
		var factor: int=mini(size.x/640,size.y/360)
		output.size=Vector2(640,360)*factor
		output.position=(Vector2(size)-output.size)/2
		await process_frame
		await process_frame
		await capture("resolution-%dx%d" % [size.x,size.y])
		var img:=root.get_texture().get_image()
		expect(img.get_size()==size,"output screenshot size")
		var exact:=true
		for p in [Vector2i(35,90),Vector2i(319,270),Vector2i(480,205),Vector2i(571,310)]:
			var origin: Vector2i=Vector2i(output.position)+Vector2i(p)*factor
			var color:=img.get_pixelv(origin)
			for y in factor:
				for x in factor:
					exact=exact and img.get_pixelv(origin+Vector2i(x,y))==color
		expect(exact,"nearest pixel block at "+str(size))
		records.append({"output":str(size),"native":"640x360","integer_scale":factor,"offset":str(output.position),"pixel_blocks_exact":exact})
	write_json("resolutions.json",{"method":"actual GPU framebuffer capture; native SubViewport composed at nearest integer scale; output may exceed physical monitor; no display hardware certification","records":records})
	root.size=Vector2i(1280,720)
	output.free()
	viewport.free()

func shadow_proof() -> void:
	var n:=make_scene()
	n.set_style(true,true)
	await process_frame
	await capture("dynamic-shadows-on")
	var on:=root.get_texture().get_image()
	var state: Dictionary=n.gameplay_signature()
	for light in n.lights: light.shadow_enabled=false
	await capture("dynamic-shadows-off")
	var off:=root.get_texture().get_image()
	var changed:=0
	for y in on.get_height():
		for x in on.get_width():
			var a:=on.get_pixel(x,y)
			var b:=off.get_pixel(x,y)
			if maxf(absf(a.r-b.r),maxf(absf(a.g-b.g),absf(a.b-b.b)))>0.04: changed+=1
	expect(changed>50,"dynamic occluders produced no visible shadow difference")
	expect(state==n.gameplay_signature(),"shadow toggle changed gameplay")
	write_json("dynamic-shadow-proof.json",{"pixels_changed_over_0_04":changed,"native_size":str(on.get_size()),"gameplay_unchanged":state==n.gameplay_signature(),"limit":"animated foliage/water may contribute a few edge pixels; large stationary stone/trunk changes must also be visually reviewed"})
	n.free()
	await process_frame

func write_json(name: String,data: Dictionary) -> void:
	var f:=FileAccess.open(folder.path_join(name),FileAccess.WRITE)
	if f==null: errors.append("write "+name)
	else: f.store_string(JSON.stringify(data,"\t"))

func run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="): folder=arg.trim_prefix("--output=")
	if folder.is_empty(): quit(2); return
	DirAccess.make_dir_recursive_absolute(folder)
	rendered=DisplayServer.get_name()!="headless"
	root.mode=Window.MODE_WINDOWED
	root.size=Vector2i(1280,720)
	Engine.max_fps=0
	await functional()
	if rendered:
		await benchmark()
		await shadow_proof()
		await resolutions()
	print("P4C_VERIFY ",JSON.stringify({"checks":checks,"errors":errors,"rendered":rendered}))
	quit(0 if errors.is_empty() else 1)
