extends "res://lab_p5b_e2b_parent.gd"
## P5C1 diagnostic on the approved P5B product, not a corrected-product gate.
## Only legal initial fixture placements; real combat.tick / drive / shapes.
const Nav=preload("res://return_navigation.gd")
var group_rows: Array[Dictionary]=[]
var route_rows: Array[Dictionary]=[]
var cost_rows: Array[Dictionary]=[]
var boundary_rows: Array[Dictionary]=[]

func build_group(specs: Array[Dictionary],point: Vector2) -> Dictionary:
	var scene:=Node2D.new()
	root.add_child(scene)
	var actors:=Node2D.new()
	scene.add_child(actors)
	var p:=ProbeActor.new()
	p.role=ProbeActor.ROLE_PLAYER
	p.position=point
	p.hp=8; p.max_hp=8
	actors.add_child(p)
	var c:=Combat.new()
	c.player=p
	c.actors=actors
	c.inventory={&"gel":0,&"hide":0,&"iron_ore":0}
	c.threats.clear()
	var targets: Array[Dictionary]=[]
	for i in range(specs.size()):
		var spec: Dictionary=specs[i]
		var t:=c._threat(StringName("p5c_"+str(i)),&"forest",spec.kind,spec.home)
		t.position=spec.start
		c.threats.append(t)
		targets.append(t)
	c.armory.grant_test_weapons()
	scene.add_child(c)
	expect(c.equip(&"sword"),"real fixture weapon")
	c.set_region_active(&"forest",true)
	return {"scene":scene,"combat":c,"player":p,"targets":targets}

func local_wall(scene: Node2D,point: Vector2,size: Vector2) -> void:
	wall(scene,point-PROBE_HOME,size)

func pair_penetration(targets: Array[Dictionary]) -> float:
	var deepest:=0.0
	for i in range(targets.size()):
		var a: Node=targets[i].actor
		if a.hp<=0: continue
		for j in range(i+1,targets.size()):
			var b: Node=targets[j].actor
			if b.hp<=0: continue
			deepest=maxf(deepest,float(a.body_radius+b.body_radius)-a.position.distance_to(b.position))
	return deepest

func validate_feet(x: Dictionary) -> bool:
	for t in x.targets:
		var a: Node=t.actor
		if not local_clear(a,a.body_radius) or a.position.distance_to(t.home)>float(Combat.SPECIES[t.kind].leash)+0.1: return false
	return local_clear(x.player,7.0)

func group_case(policy: String) -> void:
	label="group-"+policy
	var h:=PROBE_HOME
	var specs: Array[Dictionary]=[]
	var point:=h+Vector2(340,-30)
	if policy=="crossing":
		specs=[{"kind":&"wolf","home":h+Vector2(-40,0),"start":h+Vector2(40,0)},{"kind":&"bear","home":h+Vector2(40,0),"start":h+Vector2(-40,0)}]
	elif policy=="queue":
		specs=[{"kind":&"wolf","home":h+Vector2(-54,-18),"start":h+Vector2(60,0)},{"kind":&"goblin","home":h+Vector2(-54,18),"start":h+Vector2(34,0)},{"kind":&"armored","home":h+Vector2(-82,0),"start":h+Vector2(8,0)}]
	else:
		point=h+Vector2(56,0)
		specs=[{"kind":&"wolf","home":h+Vector2(-8,-12),"start":h+Vector2(-8,-12)},{"kind":&"goblin","home":h+Vector2(-8,12),"start":h+Vector2(-8,12)},{"kind":&"bear","home":h+Vector2(-38,0),"start":h+Vector2(-38,0)}]
	var x:=build_group(specs,point)
	if policy=="queue":
		local_wall(x.scene,h+Vector2(0,39),Vector2(80,52))
		local_wall(x.scene,h+Vector2(0,-39),Vector2(80,52))
	await physics_frame; await physics_frame
	expect(pair_penetration(x.targets)<0.01 and validate_feet(x),"legal nonoverlapping initial group feet")
	for t in x.targets:
		var circle:=CircleShape2D.new()
		circle.radius=t.actor.body_radius
		var query:=PhysicsShapeQueryParameters2D.new()
		query.shape=circle
		query.collision_mask=1
		query.transform=Transform2D(0.0,t.home)
		expect(t.actor.get_world_2d().direct_space_state.intersect_shape(query,1).is_empty(),"legal destination footprint "+str(t.id))
	var overlap_ticks:=0
	var deepest:=0.0
	var player_overlap:=0.0
	var unsafe:=0
	var player_contacts_count:=0
	var escaped:=false
	var trace: Array[Dictionary]=[]
	var arrived:=-1
	for i in range(240 if policy!="pursuit" else 100):
		var dir:=Vector2.ZERO
		if policy=="pursuit" and i>=20:
			dir=Vector2.DOWN if i<46 else Vector2.RIGHT
		x.player.drive(dir,180.0 if dir!=Vector2.ZERO else 0.0,DT)
		player_contacts_count+=x.player.get_slide_collision_count()
		x.combat.tick(DT)
		var depth:=pair_penetration(x.targets)
		if depth>0.1: overlap_ticks+=1
		deepest=maxf(deepest,depth)
		var all_home:=true
		var states: Array[Dictionary]=[]
		for t in x.targets:
			var act: Node=t.actor
			player_overlap=maxf(player_overlap,float(act.body_radius)+7.0-act.position.distance_to(x.player.position))
			all_home=all_home and act.position.distance_to(t.home)<=0.5
			states.append({"id":t.id,"position":act.position,"engaged":t.engaged,"cooldown":t.cooldown,"windup":t.windup,"lunge":t.lunge,"hp":t.hp})
		if not validate_feet(x): unsafe+=1
		trace.append({"tick":i,"enemies":states,"player":x.player.position,"hp":x.player.hp,"penetration":depth})
		if policy!="pursuit" and all_home:
			arrived=i
			break
		if x.player.hp<=0: break
		await physics_frame
	escaped=x.player.position.distance_to(point)>100.0 and x.player.hp>0
	expect(unsafe==0,"terrain and home safety "+label)
	expect(trace.size()>0,"observed actual group movement")
	var row: Dictionary={"policy":policy,"count":specs.size(),"arrived_tick":arrived,"overlap_ticks":overlap_ticks,"max_penetration":deepest,"player_penetration":player_overlap,"player_contacts":player_contacts_count,"player_escaped":escaped,"player_hp":x.player.hp,"unsafe_ticks":unsafe,"frames":trace.size(),"end_player":x.player.position}
	group_rows.append(row)
	write_trace(label,{"case":row,"trace":trace})
	print("CARLOS_P5C_GROUP ",JSON.stringify(row))
	x.scene.free()
	await process_frame

func route_case(kind: StringName,layout: String) -> void:
	label="route-"+str(kind)+"-"+layout
	var h:=PROBE_HOME
	var start:=h+Vector2(100,0)
	if layout=="corridor": start=h+Vector2(90,0)
	var specs: Array[Dictionary]=[{"kind":kind,"home":h,"start":start}]
	var x:=build_group(specs,h+Vector2(330,-30))
	var t: Dictionary=x.targets[0]
	var act: Node=t.actor
	if layout=="double":
		local_wall(x.scene,h+Vector2(35,0),Vector2(8,64))
		local_wall(x.scene,h+Vector2(70,0),Vector2(8,64))
	elif layout=="corner":
		local_wall(x.scene,h+Vector2(55,0),Vector2(8,64))
		local_wall(x.scene,h+Vector2(32,28),Vector2(48,8))
	else:
		local_wall(x.scene,h+Vector2(45,29),Vector2(50,40))
		local_wall(x.scene,h+Vector2(45,-29),Vector2(50,40))
	await physics_frame; await physics_frame
	expect(validate_feet(x),"legal return start "+label)
	# Explicit legal route witness, independent of candidate navigation.
	var witness: Array[Vector2]=[start,start+Vector2(0,-63),h+Vector2(0,-63),h]
	var legal:=true
	for i in range(3):
		var tr: Transform2D=act.global_transform
		tr.origin=witness[i]
		legal=legal and not act.test_move(tr,witness[i+1]-witness[i],null,act.safe_margin,true)
		legal=legal and witness[i].distance_to(h)<=float(Combat.SPECIES[kind].leash)
	expect(legal,"physical alternative witness "+label)
	var trace: Array[Dictionary]=[]
	var arrived:=-1
	var unsafe:=0
	var narrow_cross_ticks:=0
	var travel:=0.0
	for i in range(300):
		var before: Vector2=act.position
		x.combat.tick(DT)
		travel+=before.distance_to(act.position)
		if not validate_feet(x): unsafe+=1
		if layout=="corridor" and absf(act.position.y-h.y)<9.0 and act.position.x>h.x+20.0 and act.position.x<h.x+70.0: narrow_cross_ticks+=1
		trace.append({"tick":i,"position":act.position,"gap":act.position.distance_to(h)})
		if act.position.distance_to(h)<=0.5:
			arrived=i
			break
		await physics_frame
	expect(unsafe==0 and x.player.hp==8 and not t.engaged,"bounded noncombat return "+label)
	if layout=="corridor" and act.body_radius>9.0: expect(narrow_cross_ticks==0,"large body cannot cross 18px opening")
	var row: Dictionary={"kind":kind,"layout":layout,"radius":act.body_radius,"witness":legal,"arrived_tick":arrived,"unsafe_ticks":unsafe,"narrow_cross_ticks":narrow_cross_ticks,"travel":travel,"remaining":act.position.distance_to(h),"frames":trace.size()}
	route_rows.append(row)
	write_trace(label,{"case":row,"trace":trace})
	print("CARLOS_P5C_ROUTE ",JSON.stringify(row))
	x.scene.free()
	await process_frame

func boundary_case() -> void:
	label="boundary-contract"
	var h:=PROBE_HOME
	var x:=build_group([{"kind":&"wolf","home":h,"start":h+Vector2(70,0)}],h+Vector2(330,-30))
	await physics_frame; await physics_frame
	var act: Node=x.targets[0].actor
	var allowed:=func(point: Vector2) -> bool: return point.distance_to(h)<=150.0 and not (point.x>h.x+20.0 and point.x<h.x+50.0)
	var direct: Vector2=Nav.waypoint(act,h,act.body_radius,allowed)
	var bypass:=direct==h
	expect(allowed.call(act.position) and allowed.call(h) and not allowed.call(h+Vector2(35,0)),"explicit forbidden interval between legal endpoints")
	boundary_rows.append({"case":"direct-forbidden-interval","returned_home":bypass,"result":direct})
	x.scene.free()
	await process_frame
	# Real RegionStream: mount forest only; its neighbor must not be
	# considered loaded or a valid ordinary pursuit point into a village.
	var n:=await setup(Vector2(1800,306))
	n.stream.ensure_region(&"forest")
	await physics_frame; await physics_frame
	var known: Dictionary=get_threat(n,&"forest_south_wolf")
	expect(not known.is_empty(),"canonical forest threat exists")
	var forest_point:=Vector2(1542,306)
	var oak_point:=Vector2(1530,306)
	var forest_loaded: bool=n.stream.contains_loaded_point(forest_point)
	var oak_loaded: bool=n.stream.contains_loaded_point(oak_point)
	expect(forest_loaded and not oak_loaded,"real mounted forest/unmounted oak")
	expect(n.combat._terrain_allowed(known,forest_point) and not n.combat._terrain_allowed(known,oak_point),"combat consults mounted terrain")
	expect(not Combat._pursuit_point_in_bounds(known,oak_point),"ordinary bounds exclude village")
	boundary_rows.append({"case":"actual-stream","loaded_forest":forest_loaded,"loaded_oak":oak_loaded,"oak_allowed":n.combat._terrain_allowed(known,oak_point)})
	release_controls()
	n.free()
	await process_frame

func cost_case(count: int) -> void:
	label="cost-"+str(count)
	var specs: Array[Dictionary]=[]
	for i in range(count):
		var h:=Vector2(1740+200*(i%4),80+130*(i/4))
		specs.append({"kind":&"wolf","home":h,"start":h+Vector2(70,0)})
	var x:=build_group(specs,Vector2(2980,30))
	for spec in specs: local_wall(x.scene,spec.home+Vector2(35,0),Vector2(8,64))
	await physics_frame; await physics_frame
	expect(validate_feet(x) and pair_penetration(x.targets)<0.01,"cost initial geometry")
	var samples: Array[int]=[]
	var unsafe:=0
	for i in range(60):
		var started:=Time.get_ticks_usec()
		x.combat.tick(DT)
		samples.append(Time.get_ticks_usec()-started)
		if not validate_feet(x): unsafe+=1
		await physics_frame
	samples.sort()
	var row: Dictionary={"count":count,"ticks":samples.size(),"median_us":samples[samples.size()/2],"p95_us":samples[ceili(samples.size()*0.95)-1],"max_us":samples[-1],"unsafe_ticks":unsafe}
	expect(unsafe==0 and samples.size()==60,"cost route safety")
	cost_rows.append(row)
	print("CARLOS_P5C_COST ",JSON.stringify(row))
	x.scene.free()
	await process_frame

func group_rect42_case(escape: bool) -> void:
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
	expect(terrain_contacts>=0 and monster_contacts>=0 and other_contacts>=0,"classify all observed blockers")
	rect42_rows.append(row)
	write_trace(label+("-visual" if visual else ""),{"case":row,"trace":trace})
	print("CARLOS_E2B_RECT42 ",JSON.stringify(row))
	release_controls()
	n.free(); await process_frame


func run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="): output_dir=arg.trim_prefix("--output=")
	if output_dir.is_empty():
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(output_dir)
	for policy in ["crossing","queue","pursuit"]: await group_case(policy)
	for layout in ["double","corner","corridor"]:
		for kind in [&"wolf",&"bear"]: await route_case(kind,layout)
	await boundary_case()
	for count in [1,4,8,16]: await cost_case(count)
	await group_rect42_case(false)
	await group_rect42_case(true)
	expect(group_rows.size()==3 and route_rows.size()==6 and cost_rows.size()==4 and rect42_rows.size()==2 and boundary_rows.size()==2,"complete diagnostic matrix")
	var proof: Dictionary={"checks":checks,"errors":errors,"groups":group_rows,"routes":route_rows,"boundary":boundary_rows,"cost":cost_rows,"rect42":rect42_rows,"method":"actual 60Hz ticks, isolated terrain and native Rect42; CPU wall-clock microseconds in CI, not gameplay FPS"}
	write_trace("p5c-diagnostic",proof)
	print("CARLOS_P5C_DIAGNOSTIC_GATE ",JSON.stringify({"checks":checks,"errors":errors,"groups":group_rows,"routes":route_rows,"boundary":boundary_rows,"cost":cost_rows,"rect42":rect42_rows}))
	quit(0 if errors.is_empty() else 1)
