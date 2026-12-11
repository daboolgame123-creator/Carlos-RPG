extends "res://verify_cave_playthrough.gd"
## Live scene benchmark. Engine owns process, physics and draw scheduling.
## Controlled initial placements only, no fixed-fps, no damage/HP grants,
## no synthetic geometry or frozen simulation during any measured period.
var out: String=""
var rows: Array[Dictionary]=[]
var shots: Array[Dictionary]=[]
var frames:=PackedFloat64Array()
var physics_ms:=PackedFloat64Array()
var process_ms:=PackedFloat64Array()
var draw_calls:=PackedFloat64Array()
var last_draw:=0
var recording:=false
var max_live:=0
var max_engaged:=0
var max_loaded:=0
var requested_ticks:=0
var unloaded_ticks:=0
var overlap_max:=0.0
var active: Node

func capture_frame() -> void:
	if not recording: return
	var now:=Time.get_ticks_usec()
	if last_draw>0:
		frames.append(float(now-last_draw)/1000.0)
		physics_ms.append(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)*1000.0)
		process_ms.append(Performance.get_monitor(Performance.TIME_PROCESS)*1000.0)
		draw_calls.append(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	last_draw=now

func stats(v: PackedFloat64Array) -> Dictionary:
	if v.is_empty(): return {}
	var copy:=v.duplicate()
	copy.sort()
	var total:=0.0
	var stalls:=0
	for item in v:
		total+=item
		if item>33.4: stalls+=1
	return {"count":v.size(),"mean_ms":total/float(v.size()),"p50":copy[ceili(v.size()*0.5)-1],"p95":copy[ceili(v.size()*0.95)-1],"max":copy[-1],"over_33_4ms":stalls}

func clear_measurements() -> void:
	frames.clear()
	physics_ms.clear()
	process_ms.clear()
	draw_calls.clear()
	last_draw=0
	max_live=0
	max_engaged=0
	max_loaded=0
	requested_ticks=0
	unloaded_ticks=0
	overlap_max=0.0

func observe(n: Node) -> void:
	var bodies: Array[Node]=[]
	var engaged:=0
	for t in n.combat.all_threats():
		if is_instance_valid(t.actor) and t.hp>0:
			bodies.append(t.actor)
			engaged+=int(t.engaged)
	max_live=maxi(max_live,bodies.size())
	max_engaged=maxi(max_engaged,engaged)
	max_loaded=maxi(max_loaded,n.stream.loaded.size())
	if not n.stream._requested.is_empty(): requested_ticks+=1
	if not n.stream.contains_loaded_point(n.player.position): unloaded_ticks+=1
	for i in range(bodies.size()):
		for j in range(i+1,bodies.size()):
			overlap_max=maxf(overlap_max,float(bodies[i].body_radius+bodies[j].body_radius)-bodies[i].position.distance_to(bodies[j].position))

func press(direction: Vector2,sprint: bool) -> void:
	release_controls()
	if direction.x<-0.1: Input.action_press(&"move_left")
	if direction.x>0.1: Input.action_press(&"move_right")
	if direction.y<-0.1: Input.action_press(&"move_up")
	if direction.y>0.1: Input.action_press(&"move_down")
	if sprint: Input.action_press(&"run")

func actual_frame(n: Node,direction: Vector2,sprint: bool,aim: Vector2=Vector2.ZERO) -> void:
	press(direction,sprint)
	if not aim.is_zero_approx():
		n._attack_pending=true
		n._attack_direction=aim.normalized()
	await physics_frame
	observe(n)

func go(n: Node,point: Vector2,sprint: bool,max_ticks: int) -> bool:
	for i in range(max_ticks):
		var offset: Vector2=point-n.player.position
		if offset.length()<4.0:
			release_controls()
			return true
		if n.player.hp<=0: break
		await actual_frame(n,clear_direction(n,offset,sprint),sprint)
	release_controls()
	return false

func new_world(region: StringName,start: Vector2) -> Node:
	metrics={"attacks":0,"frames":0,"damage_taken":0,"min_hp":8,"fights":[]}
	var n:=game()
	n.lifecycle.advance(n.clock.hours,n.player.position)
	expect(n.stream.ensure_region(region),"initial real region")
	n.player.position=start
	n.player.reset_physics_interpolation()
	n._update_context()
	n._update_environment()
	n._activate_player_camera()
	n.player.damaged.connect(func(amount: int) -> void: metrics.damage_taken+=amount)
	n.set_process(true)
	n.set_physics_process(true)
	# Clock remains manually stepped by game._world_step in the product.
	for i in range(12): await RenderingServer.frame_post_draw
	expect(n.is_processing() and n.is_physics_processing() and n.session_started,"real active process/physics")
	return n

func finish(n: Node,tag: String,start: Vector2,extra: Dictionary) -> void:
	recording=false
	release_controls()
	var timing:=stats(frames)
	var physics:=stats(physics_ms)
	var process:=stats(process_ms)
	expect(frames.size()>=60 and physics_ms.size()==frames.size() and process_ms.size()==frames.size(),"real frame samples "+tag)
	expect(unloaded_ticks==0 and n.world_audit().valid and n._snapshot.validate(n._snapshot.capture(n)).ok,"loaded motion and valid world "+tag)
	var draw_total:=0.0
	for x in draw_calls: draw_total+=x
	var row: Dictionary={"case":tag,"frame":timing,"physics":physics,"process":process,"fps":1000.0/float(timing.get("mean_ms",1.0)),"draw_calls_mean":draw_total/maxi(1,draw_calls.size()),"max_live":max_live,"max_engaged":max_engaged,"max_loaded":max_loaded,"request_ticks":requested_ticks,"unloaded_ticks":unloaded_ticks,"overlap_max":overlap_max,"activation_max_ms":n.stream.activation_max_ms,"economy_max_ms":float(n.economy_tick_max_usec)/1000.0,"distance_from_start":n.player.position.distance_to(start),"hp":n.player.hp,"attacks":metrics.attacks,"damage_taken":metrics.damage_taken,"memory_bytes":Performance.get_monitor(Performance.MEMORY_STATIC)}
	row.merge(extra)
	rows.append(row)
	await RenderingServer.frame_post_draw
	var img:=root.get_texture().get_image()
	var path:=out.path_join(tag+".png")
	expect(not img.is_empty() and img.save_png(path)==OK,"actual rendered evidence "+tag)
	shots.append({"tag":tag,"sha256":FileAccess.get_sha256(path),"width":img.get_width(),"height":img.get_height()})
	print("CARLOS_P5E_LIVE_CASE ",JSON.stringify(row))
	n.free()
	await process_frame

func seam_case() -> void:
	label="live-seam"
	var start:=Vector2(1000,306)
	var n:=await new_world(&"oak",start)
	var loaded_before: Array=n.stream.loaded.keys().duplicate()
	clear_measurements()
	recording=true
	var reached:=await go(n,Vector2(1670,306),true,360)
	for i in range(70): await actual_frame(n,Vector2.ZERO,false)
	expect(reached and n.current_region==&"forest" and n.player.position.distance_to(start)>660.0,"live travel across real seam")
	expect(n.stream.loaded.has(&"forest") and not loaded_before.has(&"forest"),"forest loaded during approach")
	await finish(n,label,start,{"reached":reached,"loaded_before":str(loaded_before),"loaded_after":str(n.stream.loaded.keys())})

func group_case() -> void:
	label="live-forest-combat"
	var start:=Vector2(1732,300)
	var n:=await new_world(&"forest",start)
	var ids: Array[StringName]=[&"forest_south_wolf",&"forest_south_goblin"]
	clear_measurements()
	recording=true
	var reached:=true
	for point in [Vector2(1732,350),Vector2(1728,399),Vector2(1728,445)]:
		if not await go(n,point,false,180):
			reached=false
			break
	var initial_hp: int=n.player.hp
	var both:=false
	var hits:=0
	var damaged_ids: Dictionary={}
	for id in ids:
		var t:=get_threat(n,id)
		if not t.is_empty() and is_instance_valid(t.actor):
			t.actor.damaged.connect(func(amount: int) -> void:
				damaged_ids[id]=int(damaged_ids.get(id,0))+amount)
	for i in range(240):
		var nearest: Dictionary={}
		var nearest_gap:=INF
		var count:=0
		for id in ids:
			var t:=get_threat(n,id)
			if t.is_empty() or t.hp<=0 or not is_instance_valid(t.actor): continue
			count+=int(t.engaged)
			var gap: float=n.player.position.distance_to(t.actor.position)
			if gap<nearest_gap:
				nearest_gap=gap
				nearest=t
		both=both or count==2
		if nearest.is_empty(): break
		var offset: Vector2=nearest.actor.position-n.player.position
		var reach: float=n.combat.weapon_profile(n.combat.weapon_id).range
		var dir:=Vector2.ZERO
		var aim:=Vector2.ZERO
		if nearest.windup>0.0 and nearest_gap<nearest.actor.warning_range+8.0:
			dir=-offset
		elif nearest_gap>reach-4.0:
			dir=offset
		if nearest_gap<=reach and not n.combat._blocked(n.player.position,nearest.actor.position): aim=offset
		await actual_frame(n,clear_direction(n,dir,false),false,aim)
		if n.player.position.distance_to(start)>300.0 or n.player.hp<=0: break
	for value in damaged_ids.values(): hits+=int(value)
	for i in range(65): await actual_frame(n,Vector2.ZERO,false)
	expect(reached and both and int(metrics.attacks)>0 and hits>0,"actual two-threat combat and damage")
	expect(overlap_max<=0.1,"no live group body penetration")
	await finish(n,label,start,{"reached":reached,"both_engaged":both,"damage_dealt":hits,"damage_by_id":damaged_ids,"initial_hp":initial_hp})

func run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="): out=arg.trim_prefix("--output=")
	if out.is_empty() or DisplayServer.get_name()=="headless":
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(out)
	root.mode=Window.MODE_WINDOWED
	root.size=Vector2i(1280,720)
	Engine.max_fps=60
	RenderingServer.frame_post_draw.connect(capture_frame)
	await seam_case()
	await group_case()
	RenderingServer.frame_post_draw.disconnect(capture_frame)
	expect(rows.size()==2 and shots.size()==2,"complete actual live matrix")
	var proof: Dictionary={"checks":checks,"errors":errors,"rows":rows,"shots":shots,"adapter":RenderingServer.get_video_adapter_name(),"renderer":RenderingServer.get_current_rendering_method(),"window":str(root.size),"fps_cap":Engine.max_fps,"method":"real game process and physics, wall-clock rendered intervals, native stream and live two-threat fight; 60fps cap, CI software/hardware only; no fixed fps or manual ticks"}
	var f:=FileAccess.open(out.path_join("live.json"),FileAccess.WRITE)
	if f!=null:
		f.store_string(JSON.stringify(proof,"\t"))
		f.close()
	else: errors.append("write live proof")
	print("CARLOS_P5E_LIVE_GATE ",JSON.stringify(proof))
	quit(0 if errors.is_empty() else 1)
