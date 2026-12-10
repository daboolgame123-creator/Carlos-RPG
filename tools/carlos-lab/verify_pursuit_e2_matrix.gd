extends "res://verify_integrated_spacing.gd"
## WORLD-02C2E1. Diagnostic only; same actual combat.tick and Actor.drive.
## Controlled terrain, not a claim to reproduce the owner's exact tree.
## No production changes, direct damage, god mode or fabricated clocks.
const KINDS: Array[StringName]=[&"wolf",&"slime",&"goblin",&"goblin_veteran",&"bear",&"armored"]
var results: Array[Dictionary]=[]
var output_dir:=""

func add_wall(scene: Node2D,center: Vector2,size: Vector2) -> StaticBody2D:
	var wall:=StaticBody2D.new()
	wall.collision_layer=1
	wall.collision_mask=0
	wall.position=center
	var collision:=CollisionShape2D.new()
	var shape:=RectangleShape2D.new()
	shape.size=size
	collision.shape=shape
	wall.add_child(collision)
	scene.add_child(wall)
	return wall

func body_clear(a: Node2D,radius: float) -> bool:
	var shape:=CircleShape2D.new()
	shape.radius=maxf(1.0,radius-0.65)
	var query:=PhysicsShapeQueryParameters2D.new()
	query.shape=shape
	query.collision_mask=1
	query.transform=Transform2D(0.0,a.global_position)
	return a.get_world_2d().direct_space_state.intersect_shape(query,1).is_empty()

func pursuit(kind: StringName,policy: String) -> void:
	var x:=fixture(&"sword",kind,72.0)
	var c: Node=x.combat
	var p: Actor=x.player
	var t: Dictionary=x.enemy
	var a: Node=t.actor
	var base: Dictionary=Combat.SPECIES[kind]
	var home: Vector2=t.home
	p.position=home+Vector2(72,-24)
	p.reset_physics_interpolation()
	if policy in ["occlusion","occlusion_hold"]:
		add_wall(x.scene,home+Vector2(40,24),Vector2(8,48))
	elif policy=="unseen":
		add_wall(x.scene,home+Vector2(36,-12),Vector2(10,70))
	await physics_frame; await physics_frame
	var expected_blocked:=policy=="unseen"
	expect(c._blocked(a.global_position,p.global_position)==expected_blocked,"fixture initial line of sight "+str(kind)+":"+policy)
	var trace: Array[Dictionary]=[]
	var blocked_ticks:=0
	var drops:=0
	var occluded_drops:=0
	var reacquisitions:=0
	var first_drop: Dictionary={}
	var engaged_before:=false
	var ever_engaged:=false
	var safe:=true
	var peak_home:=0.0
	var end_tick:=0
	var first_search: Dictionary={}
	var search_ticks:=0
	var search_travel:=0.0
	var expirations:=0
	var rush_ticks:=0
	var rush_travel:=0.0
	for i in range(150):
		if p.hp<=0: break
		var direction:=Vector2.ZERO
		match policy:
			"open","occlusion":
				if i in range(2,21): direction=Vector2.DOWN
				elif i in range(23,42): direction=Vector2.UP
			"occlusion_hold":
				if i in range(2,21): direction=Vector2.DOWN
				elif i in range(85,104): direction=Vector2.UP
			"retreat":
				if i in range(2,115): direction=Vector2.RIGHT
		p.drive(direction,180.0 if not direction.is_zero_approx() else 0.0,DT)
		var before: Vector2=a.global_position
		var blocked_before: bool=c._blocked(before,p.global_position)
		var committed_before: bool=t.windup>0.0 or t.lunge>0.0 or Combat.HeavyPursuit.active(t)
		var home_gap: float=p.global_position.distance_to(home)
		var actor_gap: float=p.global_position.distance_to(before)
		var response: float=c.response_radius(t)
		var remembered: Dictionary=c.pursuit_memory.get(t.id,{}).duplicate(true)
		var free_move: bool=t.cooldown<=DT and not committed_before and (not Combat.GoblinTactics.is_melee_kind(t.kind) or t.step_clock!=Combat.GoblinTactics.CHAIN_PENDING)
		var prior_hp: int=p.hp
		var rush_before: bool=Combat.GoblinTactics.is_melee_kind(t.kind) and t.step_clock==Combat.GoblinTactics.RUSH and t.cooldown>DT
		var prior_cooldown: float=t.cooldown
		var locked: Vector2=t.aim
		var allowed_rush:=0.0
		if rush_before:
			allowed_rush=Combat.GoblinTactics.RUSH_SPEED*Combat.GoblinTactics.rush_time(prior_cooldown,maxf(0.0,prior_cooldown-DT))
			if not c._goblin_path_clear(t,a,locked*allowed_rush): allowed_rush=0.0
		var eligible_search: bool=blocked_before and engaged_before and home_gap<=response and actor_gap<=response and (free_move or rush_before) and not remembered.is_empty()
		c.tick(DT)
		if eligible_search and float(remembered.left)>DT+0.000001:
			var after: Dictionary=c.pursuit_memory.get(t.id,{})
			expect(t.engaged and not after.is_empty(),"bounded search retains acquired target")
			if not after.is_empty():
				expect(after.point==remembered.point and absf(float(after.left)-float(remembered.left)+DT)<0.00001,"hidden target never refreshes remembered point or clock")
				expect(t.windup==0.0 and t.lunge==0.0 and p.hp==prior_hp,"search cannot start attack or damage through obstacle")
				search_ticks+=1
				if rush_before:
					rush_ticks+=1
					var moved: Vector2=a.global_position-before
					rush_travel+=moved.length()
					expect(t.step_clock==Combat.GoblinTactics.RUSH and t.aim==locked and absf(float(t.cooldown)-maxf(0.0,prior_cooldown-DT))<0.00001,"hidden rush preserves existing heading, mode and clock")
					expect(moved.length()<=allowed_rush+0.05 and absf(moved.cross(locked))<=0.05 and moved.dot(locked)>=-0.05,"hidden rush stays on original collision-checked path")
				else:
					search_travel+=before.distance_to(a.global_position)
				if first_search.is_empty(): first_search={"tick":i,"point":after.point,"actual_hidden_position":p.global_position,"left":after.left,"phase":"locked_rush" if rush_before else "free_search"}
		elif eligible_search and float(remembered.left)<=DT+0.000001:
			expect(not t.engaged and not c.pursuit_memory.has(t.id),"finite memory expires without refreshing unseen target")
			expirations+=1
		var blocked_after: bool=c._blocked(a.global_position,p.global_position)
		if blocked_before: blocked_ticks+=1
		var engaged: bool=t.engaged
		if engaged and not engaged_before:
			if ever_engaged: reacquisitions+=1
			ever_engaged=true
		if engaged_before and not engaged:
			drops+=1
			if blocked_before and home_gap<=response and actor_gap<=response: occluded_drops+=1
			if first_drop.is_empty():
				first_drop={"tick":i,"blocked":blocked_before,"home_gap":home_gap,"actor_gap":actor_gap,"response":response,"committed":committed_before,"enemy":before,"player":p.global_position}
		engaged_before=engaged
		peak_home=maxf(peak_home,a.global_position.distance_to(home))
		safe=safe and body_clear(a,float(base.radius)) and body_clear(p,7.0)
		trace.append({"tick":i,"enemy":a.global_position,"player":p.global_position,"engaged":engaged,"blocked_before":blocked_before,"blocked_after":blocked_after,"windup":t.windup,"lunge":t.lunge,"cooldown":t.cooldown,"hp":p.hp,"enemy_hp":a.hp,"home_gap":home_gap,"response":response})
		end_tick=i+1
		await physics_frame
	var label:=str(kind)+":"+policy
	expect(a.hp==int(base.hp),"no synthetic damage or player attack "+label)
	expect(not c.test_enemy_attacks and not c.test_enemy_motion and not c.resources.test_stamina and not c.momentum.enabled,"original combat switches "+label)
	expect(safe,"body clearance throughout "+label)
	expect(peak_home<=float(base.leash)+2.0,"bounded original movement "+label)
	if policy=="unseen":
		expect(not ever_engaged and p.hp==8 and blocked_ticks==end_tick,"unseen player not acquired through solid wall "+label)
	else:
		expect(ever_engaged,"native detection acquired "+label)
	if policy=="retreat":
		expect(not t.engaged and not c.pursuit_memory.has(t.id) and p.global_position.distance_to(home)>float(base.leash),"finite retreat boundary "+label)
	if policy=="unseen": expect(not c.pursuit_memory.has(t.id),"no memory for unseen player "+label)
	if policy in ["occlusion","occlusion_hold"]:
		expect(search_ticks>0 and not first_search.is_empty() and int(first_search.tick)==10,"original first hidden tick now retained "+label)
		expect(first_search.get("point",Vector2.ZERO)!=first_search.get("actual_hidden_position",Vector2.ZERO),"last seen differs from hidden target "+label)
		if kind==&"goblin_veteran":
			expect(rush_ticks>0 and first_search.get("phase","")=="locked_rush","veteran retains its original committed rush across first occlusion "+label)
	var row: Dictionary={"kind":kind,"policy":policy,"frames":end_tick,"ever_engaged":ever_engaged,"blocked_ticks":blocked_ticks,"drops":drops,"occluded_drops":occluded_drops,"first_drop":first_drop,"reacquisitions":reacquisitions,"final_engaged":t.engaged,"final_home_gap":a.global_position.distance_to(home),"peak_home_gap":peak_home,"damage_received":8-p.hp,"body_clear":safe}
	row["search_ticks"]=search_ticks
	row["search_travel"]=search_travel
	row["rush_ticks"]=rush_ticks
	row["rush_travel"]=rush_travel
	row["first_search"]=first_search
	row["expirations"]=expirations
	results.append(row)
	var file:=FileAccess.open(output_dir.path_join(label.replace(":","-")+".json"),FileAccess.WRITE)
	if file==null: expect(false,"trace output "+label)
	else:
		file.store_string(JSON.stringify({"case":row,"trace":trace}))
		file.close()
	print("CARLOS_PURSUIT_CANDIDATE ",JSON.stringify(row))
	x.scene.free()
	await process_frame

func lifecycle_boundaries() -> void:
	var x:=fixture(&"sword",&"wolf",72.0)
	var c: Node=x.combat
	var t: Dictionary=x.enemy
	var p: Actor=x.player
	await physics_frame; await physics_frame
	c.tick(DT)
	expect(t.engaged and c.pursuit_memory.has(t.id),"native acquisition records memory")
	var adapter=Adapter.new()
	adapter.configure(c)
	expect(adapter.claim_threat(t.id,701),"actual road ownership claim")
	expect(not c.pursuit_memory.has(t.id),"claim synchronously clears player memory")
	adapter.release_threat(t.id)
	expect(not t.engaged and not c.pursuit_memory.has(t.id),"release does not leak memory")
	c.tick(DT)
	expect(c.pursuit_memory.has(t.id),"reacquire after release")
	c.set_region_active(t.region,false)
	expect(not c.pursuit_memory.has(t.id) and not t.engaged,"unload clears memory")
	await physics_frame
	c.set_region_active(t.region,true)
	await physics_frame; await physics_frame
	c.tick(DT)
	expect(c.pursuit_memory.has(t.id),"normal new observation after load")
	c.clear_boundary_attacks()
	expect(c.pursuit_memory.is_empty(),"boundary clears observations")
	c.tick(DT)
	expect(c.pursuit_memory.has(t.id),"normal observation after boundary")
	c.apply_test_options({&"enemy_motion":true})
	expect(c.pursuit_memory.is_empty(),"training clears memory")
	c.tick(DT)
	expect(c.pursuit_memory.is_empty(),"training cannot create memory")
	x.scene.free()
	await process_frame

func run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="): output_dir=arg.trim_prefix("--output=")
	if output_dir.is_empty():
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(output_dir)
	for kind in KINDS:
		for policy in ["open","occlusion","occlusion_hold","unseen","retreat"]:
			await pursuit(kind,policy)
	await lifecycle_boundaries()
	expect(results.size()==30,"complete six by five diagnostic matrix")
	var total_occluded:=0
	var cases_with_occlusion:=0
	for row in results:
		total_occluded+=int(row.occluded_drops)
		if row.policy in ["occlusion","occlusion_hold"] and int(row.blocked_ticks)>0: cases_with_occlusion+=1
	# Report whether geometry reproduced the issue. Do not count absence
	# of a bug as success of an improvement, or require a fixed bug result.
	var proof: Dictionary={"checks":checks,"errors":errors,"cases":results,"occluded_drops":total_occluded,"cases_with_occlusion":cases_with_occlusion,"method":"actual fixed-60Hz physical ticks in isolated fixtures; candidate with actual remembered-point search, not human balance"}
	var file:=FileAccess.open(output_dir.path_join("pursuit-candidate.json"),FileAccess.WRITE)
	if file==null:
		expect(false,"summary output")
	else:
		file.store_string(JSON.stringify(proof,"\t"))
		file.close()
	print("CARLOS_PURSUIT_CANDIDATE_GATE ",JSON.stringify({"checks":checks,"errors":errors,"cases":results.size(),"occluded_drops":total_occluded,"cases_with_occlusion":cases_with_occlusion}))
	quit(0 if errors.is_empty() else 1)
