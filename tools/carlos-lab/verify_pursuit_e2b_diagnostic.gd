extends "res://lab_forest_e2_parent.gd"
## E2B diagnosis on the accepted E2A runtime. No product change.
## Small controlled physical fixtures + the original native Rect42 route.
const ProbeActor=preload("res://actor.gd")
const PROBE_HOME:=Vector2(2400,300)
var recovery_rows: Array[Dictionary]=[]
var return_rows: Array[Dictionary]=[]
var rect42_rows: Array[Dictionary]=[]

func fixture_probe(kind: StringName,point: Vector2) -> Dictionary:
	var scene:=Node2D.new()
	root.add_child(scene)
	var actors:=Node2D.new()
	scene.add_child(actors)
	var p:=ProbeActor.new()
	p.role=ProbeActor.ROLE_PLAYER
	p.position=PROBE_HOME+point
	p.hp=8; p.max_hp=8
	actors.add_child(p)
	var c:=Combat.new()
	c.player=p
	c.actors=actors
	c.inventory={&"gel":0,&"hide":0,&"iron_ore":0}
	c.threats.clear()
	var t:=c._threat(&"e2b_probe",&"forest",kind,PROBE_HOME)
	c.threats.append(t)
	c.armory.grant_test_weapons()
	scene.add_child(c)
	expect(c.equip(&"sword"),"fixture owned weapon")
	c.set_region_active(&"forest",true)
	return {"scene":scene,"combat":c,"player":p,"enemy":t}

func wall(scene: Node2D,center: Vector2,size: Vector2) -> void:
	var body:=StaticBody2D.new()
	body.collision_layer=1
	body.collision_mask=0
	body.position=PROBE_HOME+center
	var feet:=CollisionShape2D.new()
	var shape:=RectangleShape2D.new()
	shape.size=size
	feet.shape=shape
	body.add_child(feet)
	scene.add_child(body)

func local_clear(a: Node2D,radius: float) -> bool:
	var circle:=CircleShape2D.new()
	circle.radius=radius-0.65
	var query:=PhysicsShapeQueryParameters2D.new()
	query.shape=circle
	query.collision_mask=1
	query.transform=Transform2D(0.0,a.global_position)
	return a.get_world_2d().direct_space_state.intersect_shape(query,1).is_empty()

func write_trace(tag: String,data: Dictionary) -> void:
	var file:=FileAccess.open(output_dir.path_join(tag+".json"),FileAccess.WRITE)
	if file==null: expect(false,"trace write "+tag)
	else:
		file.store_string(JSON.stringify(data,"\t"))
		file.close()

func recovery_case(kind: StringName,gap: float,cover: bool) -> void:
	label="recovery-"+str(kind)+("-cover" if cover else "-open")
	var x:=fixture_probe(kind,Vector2(gap,-9))
	var c: Node=x.combat
	var p: Node=x.player
	var t: Dictionary=x.enemy
	var a: Node=t.actor
	var base: Dictionary=Combat.SPECIES[kind]
	if cover: wall(x.scene,Vector2(gap*0.5,11),Vector2(4,12))
	await physics_frame; await physics_frame
	expect(not c._blocked(a.position,p.position),"initial clear sight")
	expect(local_clear(a,float(base.radius)) and local_clear(p,7.0),"legal starting feet")
	var trace: Array[Dictionary]=[]
	var impact_tick:=-1
	var occlusion: Dictionary={}
	var first_drop: Dictionary={}
	var damage_through_wall:=0
	var unsafe:=0
	for i in range(155):
		if p.hp<=0: break
		var dir:=Vector2.DOWN if impact_tick>=0 and i<=impact_tick+12 else Vector2.ZERO
		p.drive(dir,180.0 if dir!=Vector2.ZERO else 0.0,DT)
		var blocked: bool=c._blocked(a.position,p.position)
		var memory: Dictionary=c.pursuit_memory.get(t.id,{}).duplicate(true)
		var prev_cd: float=t.cooldown
		var prev_engaged: bool=t.engaged
		var prev_hp: int=p.hp
		var prev_mode: float=t.step_clock
		var prev_windup: float=t.windup
		var prev_lunge: float=t.lunge
		var recovery: bool=impact_tick>=0 and prev_cd>DT and prev_windup==0.0 and prev_lunge==0.0 and not Combat.HeavyPursuit.active(t)
		var prior_pos: Vector2=a.position
		c.tick(DT)
		if impact_tick<0 and p.hp<prev_hp and t.cooldown>0.0: impact_tick=i
		if blocked and p.hp<prev_hp: damage_through_wall+=prev_hp-p.hp
		if not local_clear(a,float(base.radius)) or not local_clear(p,7.0): unsafe+=1
		if blocked and recovery and prev_engaged and not memory.is_empty() and float(memory.left)>DT+0.000001:
			if occlusion.is_empty():
				occlusion={"tick":i,"cooldown_before":prev_cd,"cooldown_after":t.cooldown,"mode_before":prev_mode,"mode_after":t.step_clock,"point":memory.point,"left":memory.left,"engaged_after":t.engaged,"before":prior_pos,"after":a.position}
			if not t.engaged and first_drop.is_empty():
				first_drop={"tick":i,"cooldown_before":prev_cd,"cooldown_after":t.cooldown,"mode_before":prev_mode,"mode_after":t.step_clock}
		trace.append({"tick":i,"player":p.position,"enemy":a.position,"blocked":blocked,"engaged":t.engaged,"cooldown":t.cooldown,"mode":t.step_clock,"windup":t.windup,"lunge":t.lunge,"hp":p.hp})
		await physics_frame
	expect(impact_tick>=0,"actual native attack connected before recovery test")
	expect(unsafe==0 and a.hp==int(base.hp),"physical feet and no player attacks")
	if cover: expect(not occlusion.is_empty(),"actual loss of sight while cooling down with valid memory")
	else: expect(occlusion.is_empty() and damage_through_wall==0,"unobstructed paired control")
	var row: Dictionary={"kind":kind,"cover":cover,"impact_tick":impact_tick,"first_occlusion":occlusion,"first_drop":first_drop,"damage_on_blocked_tick":damage_through_wall,"unsafe_ticks":unsafe,"frames":trace.size(),"final_hp":p.hp}
	recovery_rows.append(row)
	write_trace(label,{"case":row,"trace":trace})
	print("CARLOS_E2B_RECOVERY ",JSON.stringify(row))
	x.scene.free()
	await process_frame

func return_case(kind: StringName,size: Vector2) -> void:
	label="return-"+str(kind)+"-"+str(int(size.y))
	var x:=fixture_probe(kind,Vector2(260,-30))
	var c: Node=x.combat
	var p: Node=x.player
	var t: Dictionary=x.enemy
	var a: Node=t.actor
	var base: Dictionary=Combat.SPECIES[kind]
	# Controlled legal initial return position, not a claim of a native
	# encounter path. No timer/engagement/health writes after setup.
	a.position=PROBE_HOME+Vector2(70,0)
	t.position=a.position
	a.reset_physics_interpolation()
	wall(x.scene,Vector2(35,0),size)
	await physics_frame; await physics_frame
	expect(c._blocked(a.position,t.home) and local_clear(a,float(base.radius)),"return starts behind real solid obstacle")
	expect(p.position.distance_to(t.home)>float(base.leash),"player outside original response")
	var trace: Array[Dictionary]=[]
	var arrived:=-1
	var still_ticks:=0
	var unsafe:=0
	var distance_travel:=0.0
	var direction_reversals:=0
	var last_y:=0.0
	for i in range(240):
		var before: Vector2=a.position
		c.tick(DT)
		var motion: Vector2=a.position-before
		distance_travel+=motion.length()
		if motion.length()<0.04: still_ticks+=1
		if absf(motion.y)>0.04:
			if last_y!=0.0 and signf(motion.y)!=last_y: direction_reversals+=1
			last_y=signf(motion.y)
		if not local_clear(a,float(base.radius)) or a.position.distance_to(t.home)>float(base.leash)+0.1: unsafe+=1
		expect(not t.engaged and t.windup==0.0 and t.lunge==0.0 and p.hp==8 and not c.pursuit_memory.has(t.id),"return not a new pursuit")
		trace.append({"tick":i,"enemy":a.position,"motion":motion,"home_gap":a.position.distance_to(t.home)})
		if arrived<0 and a.position.distance_to(t.home)<=0.5: arrived=i
		if arrived>=0: break
		await physics_frame
	expect(unsafe==0 and a.hp==int(base.hp),"bounded return body safety")
	var row: Dictionary={"kind":kind,"wall":size,"arrived_tick":arrived,"frames":trace.size(),"stalled_ticks":still_ticks,"direction_reversals":direction_reversals,"travel":distance_travel,"remaining":a.position.distance_to(t.home),"unsafe_ticks":unsafe}
	return_rows.append(row)
	write_trace(label,{"case":row,"trace":trace})
	print("CARLOS_E2B_RETURN ",JSON.stringify(row))
	x.scene.free()
	await process_frame

func player_contacts(n: Node) -> Array[Dictionary]:
	var out: Array[Dictionary]=[]
	for i in n.player.get_slide_collision_count():
		var contact: KinematicCollision2D=n.player.get_slide_collision(i)
		var collider: Object=contact.get_collider()
		var layer:=0
		var identity: String=str(collider)
		if collider is CollisionObject2D: layer=collider.collision_layer
		for enemy in n.combat.all_threats():
			if is_instance_valid(enemy.actor) and collider==enemy.actor:
				identity=str(enemy.id)
				break
		if layer==1 and collider is CollisionObject2D:
			var owner: Object=collider.shape_owner_get_owner(collider.shape_find_owner(contact.get_collider_shape_index()))
			if owner is Node: identity=str(owner.name)
		out.append({"layer":layer,"id":identity,"normal":contact.get_normal(),"position":contact.get_position(),"travel":contact.get_travel(),"remainder":contact.get_remainder()})
	return out

func rect42_case(escape: bool) -> void:
	label="rect42-"+("side_exit" if escape else "straight")
	var start:=Vector2(1759,427)
	var finish:=Vector2(1759,407)
	var direction:=Vector2.UP
	var n:=await setup(start)
	var t:=get_threat(n,&"forest_south_wolf")
	var g:=get_threat(n,&"forest_south_goblin")
	var trace: Array[Dictionary]=[]
	var reached:=false
	var returning:=false
	var returned:=false
	var hold:=0
	var blocked_attempts:=0
	var terrain_contacts:=0
	var monster_contacts:=0
	var other_contacts:=0
	var blocked_by: Dictionary={}
	var first_block: Dictionary={}
	var start_escape:=false
	var escape_ticks:=0
	var escaped:=false
	var escape_origin:=Vector2.ZERO
	var raw_blocked:=0
	for i in range(100 if not escape else 150):
		if n.player.hp<=0: break
		var move:=Vector2.ZERO
		if t.engaged and not reached:
			if (finish-n.player.position).dot(direction)<=2.0: reached=true
			else: move=direction
		if reached and not returning:
			hold+=1
			if hold>15: returning=true
		if returning and not returned and not start_escape:
			if (n.player.position-start).dot(direction)<=2.0: returned=true
			else: move=-direction
		if escape and returning and raw_blocked>=8 and not start_escape:
			start_escape=true
			escape_origin=n.player.position
		if start_escape:
			# A fixed, explicit rightward player input then down, not an
			# auto-navigation helper or movement through bodies.
			escape_ticks+=1
			move=Vector2.RIGHT if escape_ticks<=12 else Vector2.DOWN
			if escape_ticks>12 and n.player.position.y>=start.y+6.0: escaped=true
			if escaped: break
		var before: Vector2=n.player.position
		await raw_frame(n,move,not move.is_zero_approx())
		var progress: float=(n.player.position-before).dot(move)
		var contacts:=player_contacts(n)
		var stalled: bool=returning and not move.is_zero_approx() and progress<0.6
		if stalled:
			blocked_attempts+=1
			if not start_escape: raw_blocked+=1
			for contact in contacts:
				if contact.layer==1: terrain_contacts+=1
				elif contact.layer==4: monster_contacts+=1
				else: other_contacts+=1
				blocked_by[contact.id]=int(blocked_by.get(contact.id,0))+1
			if first_block.is_empty():
				first_block={"tick":i,"position":before,"requested":move,"progress":progress,"contacts":contacts}
				if visual: await still(n,label+"-blocked")
		if start_escape and visual and escape_ticks==12: await still(n,label+"-side")
		trace.append({"tick":i,"before":before,"player":n.player.position,"requested":move,"progress":progress,"contacts":contacts,"wolf":t.actor.position,"goblin":g.actor.position,"hp":n.player.hp,"stamina":n.combat.resources.state.stamina,"returning":returning,"escape":start_escape})
		expect(clear_foot(n,n.player.position,6.35),"real player feet remain clear of terrain")
	expect(reached and returning,"original native route reached reverse phase")
	expect(n.world_audit().valid and n._snapshot.validate(n._snapshot.capture(n)).ok and metrics.attacks==0,"native state conserved")
	var row: Dictionary={"escape_policy":escape,"returned":returned,"escaped":escaped,"escape_started":start_escape,"escape_origin":escape_origin,"escape_ticks":escape_ticks,"blocked_attempts":blocked_attempts,"terrain_contacts":terrain_contacts,"monster_contacts":monster_contacts,"other_contacts":other_contacts,"blocked_by":blocked_by,"first_block":first_block,"end":n.player.position,"hp":n.player.hp,"frames":trace.size()}
	if not escape: expect(not returned and blocked_attempts>0,"original Rect42 stall reproduced")
	rect42_rows.append(row)
	write_trace(label+("-visual" if visual else ""),{"case":row,"trace":trace})
	print("CARLOS_E2B_RECT42 ",JSON.stringify(row))
	release_controls()
	n.free(); await process_frame

func run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="): output_dir=arg.trim_prefix("--output=")
		elif arg=="--visual": visual=true
	if output_dir.is_empty():
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(output_dir)
	if visual:
		if DisplayServer.get_name()=="headless":
			quit(2)
			return
		root.mode=Window.MODE_WINDOWED
		root.size=Vector2i(960,540)
	else:
		for spec in [{"kind":&"slime","gap":28.0},{"kind":&"goblin","gap":36.0},{"kind":&"armored","gap":29.0}]:
			for cover in [false,true]: await recovery_case(spec.kind,spec.gap,cover)
		for kind in [&"wolf",&"goblin"]:
			for size in [Vector2(8,16),Vector2(8,64)]: await return_case(kind,size)
		expect(recovery_rows.size()==6 and return_rows.size()==4,"complete representative diagnostic cases")
	await rect42_case(false)
	await rect42_case(true)
	expect(rect42_rows.size()==2,"both native input policies recorded")
	var proof: Dictionary={"checks":checks,"errors":errors,"visual":visual,"recovery":recovery_rows,"return":return_rows,"rect42":rect42_rows,"stills":stills,"method":"accepted E2A actual ticks; initial controlled fixture placement only; no product changes"}
	write_trace("e2b-"+("visual" if visual else "trace"),proof)
	print("CARLOS_E2B_GATE ",JSON.stringify({"checks":checks,"errors":errors,"visual":visual,"recovery_cases":recovery_rows.size(),"return_cases":return_rows.size(),"native_cases":rect42_rows.size(),"stills":stills}))
	quit(0 if errors.is_empty() else 1)
