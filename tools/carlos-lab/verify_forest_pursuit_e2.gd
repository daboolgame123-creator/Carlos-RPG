extends "res://verify_cave_playthrough.gd"
## WORLD-02C2E1b: real forest and canonical group, no added colliders,
## actor relocation, modified health or artificial combat state.
## Each fresh fixture places the player at a verified start only.
const CASES: Array[Dictionary]=[
	{"id":&"forest_south_wolf","rect":"Rect40","start":Vector2(1650,435),"end":Vector2(1650,415)},
	{"id":&"forest_south_wolf","rect":"Rect42","start":Vector2(1759,427),"end":Vector2(1759,407)},
	{"id":&"forest_south_wolf","rect":"Rect71","start":Vector2(1739,542),"end":Vector2(1759,542)},
	{"id":&"forest_south_wolf","rect":"Rect69","start":Vector2(1676,543),"end":Vector2(1696,543)},
	{"id":&"forest_south_goblin","rect":"Rect42","start":Vector2(1715,393),"end":Vector2(1735,393)},
	{"id":&"forest_south_goblin","rect":"Rect44","start":Vector2(1877,422),"end":Vector2(1877,442)},
	{"id":&"forest_south_goblin","rect":"Rect69","start":Vector2(1676,535),"end":Vector2(1676,515)},
	{"id":&"forest_south_goblin","rect":"Rect71","start":Vector2(1745,538),"end":Vector2(1725,538)}
]
var output_dir:=""
var visual:=false
var records: Array[Dictionary]=[]
var stills: Array[Dictionary]=[]
var captured: Dictionary={}
var checkpoints: Array[Dictionary]=[]
var checkpoint_ids: Dictionary={}

func clear_foot(n: Node,point: Vector2,radius: float) -> bool:
	var circle:=CircleShape2D.new()
	circle.radius=radius
	var query:=PhysicsShapeQueryParameters2D.new()
	query.shape=circle
	query.collision_mask=1
	query.transform=Transform2D(0.0,point)
	return n.player.get_world_2d().direct_space_state.intersect_shape(query,1).is_empty()

func ray_shape(n: Node,from: Vector2,to: Vector2) -> String:
	var ray:=PhysicsRayQueryParameters2D.create(from,to,1)
	ray.hit_from_inside=true
	var hit: Dictionary=n.player.get_world_2d().direct_space_state.intersect_ray(ray)
	if hit.is_empty(): return ""
	var collider: Object=hit.collider
	if not collider is CollisionObject2D: return str(collider)
	var owner_id: int=collider.shape_find_owner(int(hit.shape))
	var node: Object=collider.shape_owner_get_owner(owner_id)
	return str(node.name) if node is Node else str(node)

func setup(point: Vector2) -> Node:
	metrics={"frames":0,"damage_taken":0,"min_hp":8,"attacks":0,"fights":[]}
	var n:=game()
	n.lifecycle.advance(n.clock.hours,n.player.position)
	n.stream.ensure_region(&"forest")
	await physics_frame; await physics_frame
	n.player.position=point
	n._update_context()
	n._activate_player_camera()
	n.player.reset_physics_interpolation()
	n.player.damaged.connect(func(amount: int) -> void: metrics.damage_taken+=amount)
	await physics_frame; await physics_frame
	return n

# Real cardinal input, not the helper that silently chooses another
# direction at an obstacle. No speed override or scripted position.
func raw_frame(n: Node,direction: Vector2,sprint: bool) -> void:
	release_controls()
	if direction.x<-0.1: Input.action_press(&"move_left")
	if direction.x>0.1: Input.action_press(&"move_right")
	if direction.y<-0.1: Input.action_press(&"move_up")
	if direction.y>0.1: Input.action_press(&"move_down")
	if sprint: Input.action_press(&"run")
	n._physics_process(DT)
	metrics.frames+=1
	metrics.min_hp=mini(metrics.min_hp,n.player.hp)
	await physics_frame

func still(n: Node,tag: String) -> void:
	n._activate_player_camera()
	n.player.reset_physics_interpolation()
	for i in range(12):
		n._process(DT)
		await RenderingServer.frame_post_draw
	var img:=root.get_texture().get_image()
	if img.is_empty():
		expect(false,"native viewport missing "+tag)
		return
	var path:=output_dir.path_join(tag+".png")
	expect(img.save_png(path)==OK,"native still "+tag)
	stills.append({"tag":tag,"sha256":FileAccess.get_sha256(path),"width":img.get_width(),"height":img.get_height()})
	img.resize(640,360,Image.INTERPOLATE_NEAREST)
	print("CARLOS_FOREST_E2_THUMB ",tag," ",Marshalls.raw_to_base64(img.save_jpg_to_buffer(0.78)))

func inspect_route(n: Node,spec: Dictionary,t: Dictionary) -> Dictionary:
	var start: Vector2=spec.start
	var finish: Vector2=spec.end
	var base: Dictionary=Combat.SPECIES[t.kind]
	var player_clear:=0
	var monster_clear:=0
	var samples:=11
	for i in range(samples):
		var point:=start.lerp(finish,float(i)/float(samples-1))
		if clear_foot(n,point,7.0): player_clear+=1
		if clear_foot(n,point,float(base.radius)): monster_clear+=1
	var start_ray:=ray_shape(n,t.home,start)
	var end_ray:=ray_shape(n,t.home,finish)
	expect(start_ray=="" and end_ray==spec.rect,"authored tree separates visible start and hidden endpoint")
	expect(start.distance_to(t.home)<float(base.detect) and finish.distance_to(t.home)<float(base.leash),"route inside original detection and response")
	expect(player_clear==samples,"cardinal route clear for real 7px player feet")
	return {"player_clear":player_clear,"enemy_clear":monster_clear,"samples":samples,"start_ray":start_ray,"end_ray":end_ray}

func disk_checkpoint(n: Node,spec: Dictionary) -> Node:
	var state: Dictionary=n._snapshot.capture(n)
	var memory: Dictionary=state.extensions.get(&"pursuit_memory",{})
	expect(memory.has(spec.id) and n._snapshot.validate(state).ok and n.world_audit().valid,"active pursuit snapshot")
	if not memory.has(spec.id): return n
	for invalid_case in ["expired","overlong","nonfinite","unknown","shape","village"]:
		var bad: Dictionary=state.duplicate(true)
		var data: Dictionary=bad.extensions[&"pursuit_memory"]
		match invalid_case:
			"expired": data[spec.id].left=0.0
			"overlong": data[spec.id].left=99.0
			"nonfinite": data[spec.id].point=Vector2(INF,0)
			"unknown": data[&"unknown_enemy"]=data[spec.id].duplicate(true)
			"shape": data[spec.id]["bonus"]=1
			"village": data[spec.id].point=Vector2(200,200)
		expect(not n._snapshot.validate(bad).ok,"reject malformed pursuit memory "+invalid_case)
	var legacy: Dictionary=state.duplicate(true)
	legacy.extensions.erase(&"pursuit_memory")
	expect(n._snapshot.validate(legacy).ok,"historical save without memory still valid")
	var store=Store.new(n._snapshot.validate,"user://saves/tests/e2-forest-"+str(spec.id))
	var write: Dictionary=store.write(state)
	var read: Dictionary=store.read()
	expect(write.ok and read.ok and read.get("state",{})==state,"actual disk checkpoint during hidden search")
	if not read.ok: return n
	n.free(); await process_frame
	var restored:=game(read.state)
	await physics_frame; await physics_frame
	var exact: bool=restored.load_result.ok and restored._snapshot.capture(restored)==state and restored.world_audit().valid
	expect(exact,"live restore preserves remembered point, remaining time and full old state")
	checkpoints.append({"id":spec.id,"exact":exact,"point":memory[spec.id].point,"left":memory[spec.id].left})
	restored.player.damaged.connect(func(amount: int) -> void: metrics.damage_taken+=amount)
	return restored

func native_case(spec: Dictionary) -> void:
	label=str(spec.id)+"-"+spec.rect
	var start: Vector2=spec.start
	var finish: Vector2=spec.end
	var direction:=start.direction_to(finish)
	var n:=await setup(start)
	var t:=get_threat(n,spec.id)
	if not expect(not t.is_empty() and is_instance_valid(t.actor) and t.hp==Combat.SPECIES[t.kind].hp and t.position==t.home,"canonical living target"):
		n.free(); await process_frame
		return
	var geometry:=inspect_route(n,spec,t)
	var initial_hp: int=n.player.hp
	var trace: Array[Dictionary]=[]
	var engaged:=false
	var ever_engaged:=false
	var reached:=false
	var returned:=false
	var was_drop:=false
	var first_drop: Dictionary={}
	var occluded_ticks:=0
	var drops:=0
	var eligible_drops:=0
	var reacquisitions:=0
	var start_moving:=false
	var reversed:=false
	var hold_ticks:=0
	var first_search: Dictionary={}
	var search_ticks:=0
	var search_travel:=0.0
	var a: Node=t.actor
	# Start once the real enemy acquires us, then make the short
	# clear 20px traverse, hold for 0.25s and return along same path.
	for i in range(100):
		if not is_instance_valid(t.actor) or n.player.hp<=0: break
		var move:=Vector2.ZERO
		if engaged and not start_moving: start_moving=true
		if start_moving and not reached:
			if (finish-n.player.position).dot(direction)<=2.0: reached=true
			else: move=direction
		if reached and not reversed:
			hold_ticks+=1
			if hold_ticks>15: reversed=true
		if reversed and not returned:
			if (n.player.position-start).dot(direction)<=2.0: returned=true
			else: move=-direction
		# Observe geometry immediately before/after each actual movement
		# tick. Player input executes first inside game._physics_process.
		var pre_enemy: Vector2=a.position
		var pre_player: Vector2=n.player.position
		var before: bool=t.engaged
		var committed: bool=t.windup>0.0 or t.lunge>0.0 or Combat.HeavyPursuit.active(t)
		var response: float=n.combat.response_radius(t)
		var remembered: Dictionary=n.combat.pursuit_memory.get(spec.id,{}).duplicate(true)
		var free_move: bool=t.cooldown<=DT and not committed
		await raw_frame(n,move,true if not move.is_zero_approx() else false)
		if not is_instance_valid(t.actor): break
		a=t.actor
		var target: Vector2=n.player.position
		var occluder:=ray_shape(n,pre_enemy,target)
		var blocked_after:=ray_shape(n,a.position,target)
		if occluder!="": occluded_ticks+=1
		engaged=t.engaged
		if before and occluder!="" and free_move and not remembered.is_empty() and float(remembered.left)>DT+0.000001 and target.distance_to(t.home)<=response and target.distance_to(pre_enemy)<=response:
			var after: Dictionary=n.combat.pursuit_memory.get(spec.id,{})
			expect(engaged and not after.is_empty(),"retain known native enemy across occlusion")
			if not after.is_empty():
				expect(after.point==remembered.point and absf(float(after.left)-float(remembered.left)+DT)<0.00001,"native hidden point and clock unchanged except aging")
				expect(t.windup==0.0 and t.lunge==0.0,"no new attack from hidden search")
				search_ticks+=1
				search_travel+=pre_enemy.distance_to(a.position)
				if first_search.is_empty():
					first_search={"tick":i,"shape":occluder,"point":after.point,"hidden":target,"left":after.left,"enemy_before":pre_enemy,"enemy_after":a.position,"home_gap":target.distance_to(t.home)}
					if visual and not captured.has(spec.id):
						captured[spec.id]=true
						await still(n,label+"-search")
					elif not visual and not checkpoint_ids.has(spec.id):
						checkpoint_ids[spec.id]=true
						n=await disk_checkpoint(n,spec)
						t=get_threat(n,spec.id)
						a=t.actor
		if engaged and not before:
			if ever_engaged: reacquisitions+=1
			ever_engaged=true
		if before and not engaged:
			drops+=1
			var inside: bool=target.distance_to(t.home)<=response and target.distance_to(pre_enemy)<=response
			if inside and occluder!="":
				eligible_drops+=1
				if first_drop.is_empty():
					first_drop={"tick":i,"shape":occluder,"player":target,"enemy_before":pre_enemy,"enemy_after":a.position,"home_gap":target.distance_to(t.home),"actor_gap":target.distance_to(pre_enemy),"response":response,"committed":committed}

			was_drop=true
		trace.append({"tick":i,"before_player":pre_player,"player":target,"enemy":a.position,"engaged":engaged,"occluder":occluder,"after_occluder":blocked_after,"windup":t.windup,"lunge":t.lunge,"cooldown":t.cooldown,"hp":n.player.hp,"other_engaged":int(get_threat(n,&"forest_south_wolf").engaged)+int(get_threat(n,&"forest_south_goblin").engaged)})
		expect(clear_foot(n,target,6.35) and clear_foot(n,a.position,float(Combat.SPECIES[t.kind].radius)-0.65),"native body clearance tick "+str(i))
		if returned and i>40: break
	expect(ever_engaged,"native acquisition")
	expect(search_ticks>0 and not first_search.is_empty() and int(first_search.tick)<=4,"retain original first tree occlusion")
	expect(first_search.get("point",Vector2.ZERO)!=first_search.get("hidden",Vector2.ZERO),"remember last visible not concealed location")
	expect(n.combat.momentum.enabled==false and metrics.attacks==0 and n.progression.state.total_xp==0 and t.hp==Combat.SPECIES[t.kind].hp,"no test combat intervention or rewards")
	expect(n.world_audit().valid and n._snapshot.validate(n._snapshot.capture(n)).ok,"canonical save and ledger valid")
	var row: Dictionary={"id":spec.id,"rect":spec.rect,"start":start,"end":finish,"geometry":geometry,"ever_engaged":ever_engaged,"reached":reached,"returned":returned,"occluded_ticks":occluded_ticks,"drops":drops,"eligible_drops":eligible_drops,"first_drop":first_drop,"reacquisitions":reacquisitions,"frames":trace.size(),"damage":initial_hp-n.player.hp}
	row["first_search"]=first_search
	row["search_ticks"]=search_ticks
	row["search_travel"]=search_travel
	records.append(row)
	var file:=FileAccess.open(output_dir.path_join(label+("-visual" if visual else "")+".json"),FileAccess.WRITE)
	if file==null: expect(false,"trace output")
	else:
		file.store_string(JSON.stringify({"case":row,"trace":trace}))
		file.close()
	print("CARLOS_FOREST_E2_CASE ",JSON.stringify(row))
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
	for spec in CASES: await native_case(spec)
	expect(records.size()==CASES.size(),"all native routes exercised")
	var affected: Dictionary={}
	var reproduced:=0
	for row in records:
		if row.search_ticks>0:
			affected[row.id]=true
			reproduced+=1
	# A measurement, not a desired number of failures. Require concrete
	# reproduction in each role before asserting the native diagnosis.
	expect(affected.size()==2 and reproduced==8,"retain first occlusion in eight native cases")
	if visual: expect(stills.size()==2,"one actual search frame for each role")
	else: expect(checkpoints.size()==2,"both native roles restored during hidden search")
	var proof: Dictionary={"checks":checks,"errors":errors,"cases":records,"affected":affected.keys(),"retained_cases":reproduced,"visual":visual,"stills":stills,"checkpoints":checkpoints,"method":"actual canonical forest geometry and raw native player input; initial player placement only; no map changes; candidate AI"}
	var file:=FileAccess.open(output_dir.path_join("forest-e2-"+("visual" if visual else "trace")+".json"),FileAccess.WRITE)
	if file==null: expect(false,"summary write")
	else:
		file.store_string(JSON.stringify(proof,"\t"))
		file.close()
	print("CARLOS_FOREST_E2_GATE ",JSON.stringify({"checks":checks,"errors":errors,"cases":records.size(),"affected":affected.keys(),"retained_cases":reproduced,"visual":visual,"stills":stills}))
	quit(0 if errors.is_empty() else 1)
