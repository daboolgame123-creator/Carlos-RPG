extends "res://world/verify_wind_encounters.gd"
## LAB-02: actual viewport frames from the established input-driven driver.
## Manual 60 Hz simulation; capture every two simulation steps (30 fps video).
## No audio, no wall-clock FPS claim, no product edits or persistent owner saves.
const STRIDE := 2
const MAX_TICKS := 1800
var output_dir := ""
var frames_dir := ""
var clip := ""
var clip_start := Vector2.ZERO
var clip_ticks := 0
var frame_count := 0
var travel_distance := 0.0
var clips: Array[Dictionary] = []

func preview(img: Image, tag: String) -> void:
	print("CARLOS_LAB02_THUMB ", clip+"-"+tag, " ", Marshalls.raw_to_base64(img.save_jpg_to_buffer(0.76)))

func capture(n: Node, tag := "") -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	if img.is_empty():
		expect(false,"empty viewport")
		return
	img.resize(640,360,Image.INTERPOLATE_NEAREST)
	var name := "%06d.png" % frame_count
	expect(img.save_png(frames_dir.path_join(clip).path_join(name))==OK,"frame write "+name)
	frame_count += 1
	if not tag.is_empty():
		expect(img.save_png(output_dir.path_join(clip+"-"+tag+".png"))==OK,"still write "+tag)
		preview(img,tag)

func start_clip(n: Node, id: String) -> void:
	clip=id
	clip_ticks=0
	frame_count=0
	travel_distance=0.0
	clip_start=n.player.position
	DirAccess.make_dir_recursive_absolute(frames_dir.path_join(clip))
	n._process(DT)
	n._activate_player_camera()
	n.player.reset_physics_interpolation()
	await capture(n,"start")

func frame(n: Node, desired := Vector2.ZERO, sprint := false, aim := Vector2.ZERO, interact := false) -> void:
	var before: Vector2=n.player.position
	await super.frame(n,desired,sprint,aim,interact)
	n._process(DT)
	if clip.is_empty(): return
	clip_ticks+=1
	travel_distance+=n.player.position.distance_to(before)
	if clip_ticks>MAX_TICKS:
		if clip_ticks==MAX_TICKS+1: expect(false,"capture budget exceeded")
		return
	if clip_ticks % STRIDE != 0: return
	var tag: String=""
	if clip=="travel" and clip_ticks==240: tag="middle"
	if clip=="combat" and clip_ticks in [20,40,60]: tag="tick-"+str(clip_ticks)
	await capture(n,tag)

func finish_clip(n: Node, outcome: Dictionary) -> void:
	await RenderingServer.frame_post_draw
	var img:=root.get_texture().get_image()
	img.resize(640,360,Image.INTERPOLATE_NEAREST)
	expect(img.save_png(output_dir.path_join(clip+"-end.png"))==OK,"final still")
	preview(img,"end")
	expect(clip_ticks<=MAX_TICKS and frame_count==1+floori(float(clip_ticks)/STRIDE),"frame cadence")
	expect(frame_count>10,"clip too short")
	clips.append({"id":clip,"ticks":clip_ticks,"frames":frame_count,"video_fps":30,
		"simulation_seconds":float(clip_ticks)*DT,"distance":travel_distance,
		"start":[clip_start.x,clip_start.y],"end":[n.player.position.x,n.player.position.y],
		"outcome":outcome})
	clip=""

func travel_clip() -> void:
	label="LAB-02 ordinary main-road travel"
	init_metrics()
	var n=game()
	await at_wind(n,Vector2(700,-30))
	check_spawn(n)
	await start_clip(n,"travel")
	var ok:=true
	for target: Vector2 in [Vector2(700,-94),Vector2(805,-176),Vector2(955,-210),Vector2(1105,-270),Vector2(1475,-270)]:
		if not await walk_world(n,target):
			ok=false
			break
		for id in WindIds:
			var t:=get_threat(n,id)
			expect(not t.engaged and t.hp==Combat.SPECIES[t.kind].hp,"optional encounter undisturbed "+str(id))
	expect(ok and n.player.hp==8 and metrics.damage_taken==0 and metrics.attacks==0,"safe route")
	expect(n.world_audit().valid and travel_distance>700.0,"travel and world audit")
	await finish_clip(n,{"completed":ok,"damage":metrics.damage_taken,"attacks":metrics.attacks,"audit":n.world_audit().valid})
	release_controls()
	n.free()
	await process_frame

func combat_clip() -> void:
	label="LAB-02 native tower goblin fight"
	init_metrics()
	var n=game()
	await at_wind(n,Vector2(510,-246))
	await start_clip(n,"combat")
	var won: bool=await fight(n,WindIds[0],false,false)
	expect(won,"ordinary input victory")
	expect(n.progression.state.total_xp==70 and n.trade.player[&"iron_ore"]==1,"normal XP and loot")
	var t:=get_threat(n,WindIds[0])
	expect(t.hp==0 and not t.loot and n.world_audit().valid,"defeated and accounted")
	# Actual idle simulation after fight, not repeated or synthesized video frames.
	for i in range(60): await frame(n)
	await finish_clip(n,{"won":won,"xp":n.progression.state.total_xp,"iron":n.trade.player[&"iron_ore"],
		"damage":metrics.damage_taken,"attacks":metrics.attacks,"fights":metrics.fights,"audit":n.world_audit().valid})
	release_controls()
	n.free()
	await process_frame

func run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="): output_dir=arg.trim_prefix("--output=")
		if arg.begins_with("--frames="): frames_dir=arg.trim_prefix("--frames=")
	if output_dir.is_empty() or frames_dir.is_empty() or DisplayServer.get_name()=="headless":
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(output_dir)
	DirAccess.make_dir_recursive_absolute(frames_dir)
	root.mode=Window.MODE_WINDOWED
	root.size=Vector2i(960,540)
	await travel_clip()
	await combat_clip()
	var proof: Dictionary={"checks":checks,"errors":errors,"clips":clips,
		"adapter":RenderingServer.get_video_adapter_name(),"method":"60 Hz established input driver; 30 fps captured viewport; controlled initial positions, no audio or performance benchmark"}
	var file:=FileAccess.open(output_dir.path_join("capture.json"),FileAccess.WRITE)
	if file==null: errors.append("capture manifest")
	else:
		file.store_string(JSON.stringify(proof,"\t"))
		file.close()
	print("CARLOS_LAB02_CAPTURE ",JSON.stringify(proof))
	quit(0 if errors.is_empty() and clips.size()==2 else 1)
