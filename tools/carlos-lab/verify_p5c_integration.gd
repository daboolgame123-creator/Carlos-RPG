extends "res://lab_p5c_diagnostic.gd"
## Real streamed region contract and disk replay of two live combat bodies.
var stream_rows: Array[Dictionary]=[]
var save_rows: Array[Dictionary]=[]

func stream_case() -> void:
	label="native-stream-paths"
	var n:=await setup(Vector2(1800,306))
	n.stream.ensure_region(&"forest")
	await physics_frame; await physics_frame
	var c: Node=n.combat
	var home:=Vector2(1555,262)
	var start:=Vector2(1555,350)
	# Test-only actor in an actual mounted forest region, not in authored
	# roster or persisted world data. No personal or canonical save writes.
	var t: Dictionary=c._threat(&"p5c_stream_probe",&"forest",&"wolf",home)
	t.position=start
	# Keep the temporary body out of the canonical lifecycle registry.
	c._spawn(t)
	await physics_frame; await physics_frame
	var act: Node=t.actor
	var allowed:=func(point: Vector2) -> bool: return Combat._pursuit_point_in_bounds(t,point) and c._terrain_allowed(t,point)
	var initial: bool=local_clear(act,act.body_radius) and allowed.call(start) and allowed.call(home)
	expect(initial,"native streamed starting feet and home legal")
	expect(act.collision_layer==4 and act.collision_mask==5 and n.player.collision_layer==2 and n.player.collision_mask==5,"real live combat bodies collide; player mask retained")
	expect(not n.stream.contains_loaded_point(Vector2(1520,350)),"oak unloaded at actual seam")
	var direct: Vector2=Nav.waypoint(act,home,act.body_radius,allowed)
	var forbidden: Vector2=Nav.waypoint(act,Vector2(1520,350),act.body_radius,allowed)
	var beyond: Vector2=Nav.waypoint(act,home+Vector2(170,0),act.body_radius,allowed)
	expect(direct==home and not forbidden.is_finite() and not beyond.is_finite(),"actual loaded direct allowed; unloaded and beyond leash denied")
	# A test-only wall near the actual loaded/unloaded seam: the expanded
	# left corner falls in oak, the right detour is within forest/leash.
	local_wall(n,Vector2(1555,306),Vector2(36,8))
	await physics_frame; await physics_frame
	var alternative: Vector2=Nav.waypoint(act,home,act.body_radius,allowed)
	expect(alternative.is_finite() and alternative.x>1573.0 and allowed.call(alternative),"alternate route rejects unloaded/village side")
	var unsafe:=0
	var arrival:=-1
	var trace: Array[Dictionary]=[]
	for i in range(180):
		c._return_home(t,act,float(Combat.SPECIES[t.kind].speed),DT)
		if not allowed.call(act.position) or not local_clear(act,act.body_radius): unsafe+=1
		trace.append({"tick":i,"position":act.position,"loaded":n.stream.contains_loaded_point(act.position)})
		if act.position.distance_to(home)<=0.5:
			arrival=i
			break
		await physics_frame
	expect(arrival>=0 and unsafe==0 and n.player.hp==8 and not t.engaged,"actual return around seam wall remains in loaded territory/leash")
	# Mount the neighbor too: ordinary pursuit still may not enter village.
	var neighbors: Array[StringName]=[&"oak"]
	expect(n.stream.restore_saved_regions(&"forest",neighbors),"mount actual neighbor")
	await physics_frame; await physics_frame
	var loaded_oak: bool=n.stream.contains_loaded_point(Vector2(1520,262))
	expect(loaded_oak and not allowed.call(Vector2(1520,262)),"mounted village is still not ordinary creature territory")
	var village_goal: Vector2=Nav.waypoint(act,Vector2(1520,262),act.body_radius,allowed)
	expect(not village_goal.is_finite(),"direct path cannot enter mounted village")
	var row: Dictionary={"case":"native-stream","direct":direct,"unloaded_rejected":not forbidden.is_finite(),"outside_leash_rejected":not beyond.is_finite(),"alternate":alternative,"arrival_tick":arrival,"unsafe_ticks":unsafe,"mounted_village_rejected":not village_goal.is_finite()}
	stream_rows.append(row)
	write_trace("native-stream-paths",{"case":row,"trace":trace})
	print("CARLOS_P5C_STREAM ",JSON.stringify(row))
	release_controls()
	n.free()
	await process_frame

func group_sample(n: Node,ids: Array[StringName]) -> Array[Dictionary]:
	var samples: Array[Dictionary]=[]
	for id in ids:
		var t: Dictionary=get_threat(n,id)
		samples.append({"id":id,"position":t.actor.position,"hp":t.hp,"engaged":t.engaged,"cooldown":t.cooldown,"windup":t.windup,"lunge":t.lunge,"mode":t.step_clock,"aim":t.aim,"memory":n.combat.pursuit_memory.get(id,{}).duplicate(true)})
	return samples

func group_depth(n: Node,ids: Array[StringName]) -> float:
	var a: Dictionary=get_threat(n,ids[0])
	var b: Dictionary=get_threat(n,ids[1])
	return maxf(0.0,float(a.actor.body_radius+b.actor.body_radius)-a.actor.position.distance_to(b.actor.position))

func native_group_save(legacy_overlap: bool) -> void:
	label="group-save-"+("legacy-overlap" if legacy_overlap else "crossing")
	var n:=await setup(Vector2(2200,306))
	var ids: Array[StringName]=[&"forest_south_wolf",&"forest_south_goblin"]
	var a: Dictionary=get_threat(n,ids[0])
	var b: Dictionary=get_threat(n,ids[1])
	expect(not a.is_empty() and not b.is_empty() and is_instance_valid(a.actor) and is_instance_valid(b.actor),"canonical pair present")
	# Controlled positions in the existing forest, no modified clocks,
	# resources, homes or HP. Old snapshots permitted overlapping feet.
	var starts: Array[Vector2]=[]
	starts.assign([Vector2(1757,477),Vector2(1713,473)] if not legacy_overlap else [Vector2(1734,475),Vector2(1738,475)])
	for i in range(2):
		var t: Dictionary=get_threat(n,ids[i])
		t.actor.position=starts[i]
		t.position=starts[i]
		t.actor.reset_physics_interpolation()
	await physics_frame; await physics_frame
	var initial:=group_depth(n,ids)
	expect(local_clear(a.actor,a.actor.body_radius) and local_clear(b.actor,b.actor.body_radius),"canonical pair terrain clear")
	expect(initial>8.0 if legacy_overlap else initial==0.0,"known initial overlap contract")
	if not legacy_overlap:
		for i in range(10):
			n.combat.tick(DT)
			await physics_frame
		expect(group_depth(n,ids)<=0.1 and not a.engaged and not b.engaged,"checkpoint during real group return")
	var state: Dictionary=n._snapshot.capture(n)
	expect(n._snapshot.validate(state).ok and n.world_audit().valid,"canonical snapshot valid")
	var store=Store.new(n._snapshot.validate,"user://saves/tests/p5c-"+label)
	var written: Dictionary=store.write(state)
	var read: Dictionary=store.read()
	expect(written.ok and read.ok and read.get("state",{})==state,"actual disk checkpoint")
	if not read.ok:
		n.free()
		await process_frame
		return
	var traces: Array=[]
	var unsafe:=0
	var overlap_after:=0
	var first_clear:=-1
	var arrived:=-1
	for pass_index in range(2):
		if pass_index==1:
			n.free()
			await process_frame
			n=game(read.state)
			await physics_frame; await physics_frame
			expect(n.load_result.ok and n._snapshot.capture(n)==state and n.world_audit().valid,"exact live restore before physics")
		var trace: Array[Dictionary]=[]
		for i in range(180):
			n.combat.tick(DT)
			var depth:=group_depth(n,ids)
			var safe:=true
			var home:=true
			for id in ids:
				var t: Dictionary=get_threat(n,id)
				safe=safe and local_clear(t.actor,t.actor.body_radius) and t.actor.position.distance_to(t.home)<=float(Combat.SPECIES[t.kind].leash)+0.1
				home=home and t.actor.position.distance_to(t.home)<=0.5
			if not safe: unsafe+=1
			if pass_index==0 and first_clear<0 and depth<=0.1: first_clear=i
			if pass_index==0 and first_clear>=0 and depth>0.1: overlap_after+=1
			trace.append({"tick":i,"actors":group_sample(n,ids),"depth":depth,"player_hp":n.player.hp})
			if pass_index==0 and arrived<0 and home: arrived=i
			await physics_frame
		expect(n.world_audit().valid and n._snapshot.validate(n._snapshot.capture(n)).ok,"canonical state after real ticks")
		traces.append(trace)
	var equal: bool=traces[0]==traces[1]
	expect(equal and unsafe==0 and first_clear>=0 and overlap_after==0 and arrived>=0,"group save replay preserves motion and resolves old overlap safely")
	var row: Dictionary={"case":label,"initial_penetration":initial,"first_clear_tick":first_clear,"arrived_tick":arrived,"unsafe_ticks":unsafe,"overlap_after_clear":overlap_after,"replay_exact":equal,"ticks":180}
	save_rows.append(row)
	write_trace(label,{"case":row,"uninterrupted":traces[0],"restored":traces[1]})
	print("CARLOS_P5C_SAVE ",JSON.stringify(row))
	release_controls()
	n.free()
	await process_frame

func run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="): output_dir=arg.trim_prefix("--output=")
	if output_dir.is_empty():
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(output_dir)
	await stream_case()
	await native_group_save(false)
	await native_group_save(true)
	expect(stream_rows.size()==1 and save_rows.size()==2,"complete actual stream and disk matrix")
	var proof: Dictionary={"checks":checks,"errors":errors,"streams":stream_rows,"saves":save_rows}
	write_trace("p5c-integration",proof)
	print("CARLOS_P5C_INTEGRATION_GATE ",JSON.stringify(proof))
	quit(0 if errors.is_empty() else 1)
