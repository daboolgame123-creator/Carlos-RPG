extends "res://verify_cave_playthrough.gd"
## Native forest geometry and real input, canonical two-extra roster.
const GROUP_IDS: Array[StringName]=[&"forest_south_wolf",&"forest_south_goblin"]
const SITES: Array[Vector2]=[Vector2(1700,470),Vector2(1770,480)]
const ROAD:=Vector2(1732,300)
const ROUTE: Array[Vector2]=[Vector2(1732,350),Vector2(1728,399),Vector2(1728,445)]
var output_dir:=""
var visual_mode:=false
var shots: Array[Dictionary]=[]
var disk_records: Array[Dictionary]=[]

func live(n: Node) -> bool:
	return n.player.hp>0 and Combat.TERRITORIES[&"forest"].has_point(n.player.position)

func at_forest(point: Vector2) -> Node:
	metrics={"frames":0,"damage_taken":0,"min_hp":8,"attacks":0,"fights":[]}
	var n=game()
	n.lifecycle.advance(n.clock.hours,n.player.position)
	n.stream.ensure_region(&"forest")
	n.player.position=point
	n._update_context()
	n.player.damaged.connect(func(amount: int) -> void: metrics.damage_taken+=amount)
	await physics_frame; await physics_frame
	return n

func walk_world(n: Node,point: Vector2) -> bool:
	for i in range(600):
		if not live(n): return false
		var offset: Vector2=point-n.player.position
		if offset.length()<4.0: return true
		await frame(n,offset,false)
	return false

func follow(n: Node,points: Array[Vector2]) -> bool:
	for point in points:
		if not await walk_world(n,point): return false
	return true

func site_geometry(n: Node) -> void:
	var definition: Resource=load("res://regions/forest.tres")
	var circle:=CircleShape2D.new()
	circle.radius=10.0
	var q:=PhysicsShapeQueryParameters2D.new()
	q.shape=circle
	q.collision_mask=1
	var detail: Array[Dictionary]=[]
	for i in range(2):
		var t:=get_threat(n,GROUP_IDS[i])
		if not expect(not t.is_empty() and t.home==SITES[i] and is_instance_valid(t.actor),"native temporary group home"): continue
		var clear:=0
		for dx in range(-24,25,12):
			for dy in range(-24,25,12):
				q.transform=Transform2D(0.0,SITES[i]+Vector2(dx,dy))
				if n.player.get_world_2d().direct_space_state.intersect_shape(q,1).is_empty(): clear+=1
		q.transform=Transform2D(0.0,SITES[i])
		expect(n.player.get_world_2d().direct_space_state.intersect_shape(q,1).is_empty(),"clear spawn "+str(t.id))
		var dist:=INF
		for road in definition.roads:
			for j in range(road.size()-1):
				dist=minf(dist,SITES[i].distance_to(Geometry2D.get_closest_point_to_segment(SITES[i],road[j],road[j+1])))
		expect(dist>float(Combat.SPECIES[t.kind].detect)+25.0,"passive detection separated from road "+str(t.id))
		var nearest_old:=INF
		for other in n.combat.all_threats():
			if other.id in GROUP_IDS or other.region==Cave.REGION_ID: continue
			nearest_old=minf(nearest_old,SITES[i].distance_to(other.home))
			expect(SITES[i].distance_to(other.home)>float(Combat.SPECIES[t.kind].detect)+float(Combat.SPECIES[other.kind].detect),"separate native homes "+str(other.id))
		detail.append({"id":t.id,"clear_samples":clear,"total_samples":25,"road_distance":dist,"nearest_old_home":nearest_old})
	reports.append({"case":"site_geometry","sites":detail})

func road_probe() -> void:
	var n:=await at_forest(Vector2(1600,306))
	site_geometry(n)
	var safe:=true
	for point: Vector2 in [ROAD,Vector2(1876,305),ROAD,Vector2(1600,306)]:
		if not await walk_world(n,point):
			safe=false
			break
		for id in GROUP_IDS:
			var t:=get_threat(n,id)
			safe=safe and not t.engaged and t.hp==Combat.SPECIES[t.kind].hp
	expect(safe and metrics.damage_taken==0 and metrics.attacks==0 and n.world_audit().valid,"unprovoked new group leaves existing road segment safe")
	reports.append({"case":"road_probe","safe":safe,"damage":metrics.damage_taken,"ticks":metrics.frames})
	release_controls()
	n.free(); await process_frame

func approach_and_retreat() -> void:
	var n:=await at_forest(ROAD)
	var reached:=await follow(n,ROUTE)
	var active:=0
	for id in GROUP_IDS:
		if get_threat(n,id).engaged: active+=1
	expect(reached and active==2,"actual voluntary entry engages both roles")
	var back: Array[Vector2]=[ROUTE[1],ROUTE[0],ROAD,Vector2(1876,305)]
	var left:=await follow(n,back)
	for i in range(360):
		if not live(n): break
		var done:=true
		for id in GROUP_IDS:
			var t:=get_threat(n,id)
			done=done and not t.engaged and t.position.distance_to(t.home)<3.0
		if done: break
		await frame(n)
	var gaps: Dictionary={}
	var returned:=true
	for id in GROUP_IDS:
		var t:=get_threat(n,id)
		gaps[id]=t.position.distance_to(t.home)
		returned=returned and not t.engaged and gaps[id]<3.0 and t.hp==Combat.SPECIES[t.kind].hp
	expect(left and returned and live(n) and n.progression.state.total_xp==0 and n.world_audit().valid,"can escape both without reward or displaced homes")
	reports.append({"case":"retreat","reached":reached,"engaged":active,"left":left,"returned":returned,"home_gaps":gaps,"damage":metrics.damage_taken,"ticks":metrics.frames})
	release_controls()
	n.free(); await process_frame

func real_group(policy: String) -> void:
	var n:=await at_forest(ROAD)
	var reached:=await follow(n,ROUTE)
	expect(reached,"group route reached "+policy)
	var begin: int=metrics.frames
	var begin_damage: int=metrics.damage_taken
	var max_engaged:=0
	var max_tells:=0
	var overlap:=0
	var min_stamina:=100.0
	var contacts: Dictionary={}
	for id in GROUP_IDS:
		var tally: Dictionary={"damage":0,"hits":0}
		contacts[id]=tally
		var t:=get_threat(n,id)
		if is_instance_valid(t.actor):
			t.actor.damaged.connect(func(amount: int) -> void:
				tally.damage+=amount
				tally.hits+=1)
	var bounded:=true
	var both_defeated:=false
	for i in range(900):
		if not live(n): break
		var nearest: Dictionary={}
		var warning: Dictionary={}
		var gap:=INF
		var warn_gap:=INF
		var engaged:=0
		var tells:=0
		for id in GROUP_IDS:
			var t:=get_threat(n,id)
			if t.hp<=0: continue
			if not is_instance_valid(t.actor):
				bounded=false
				continue
			var d: float=n.player.position.distance_to(t.position)
			if d<gap: gap=d; nearest=t
			if t.engaged: engaged+=1
			if t.windup>0.0:
				tells+=1
				if d<float(t.actor.warning_range)+16.0 and d<warn_gap: warn_gap=d; warning=t
		max_engaged=maxi(max_engaged,engaged)
		max_tells=maxi(max_tells,tells)
		if tells==2: overlap+=1
		if nearest.is_empty():
			both_defeated=true
			break
		var direction:=Vector2.ZERO
		var aim:=Vector2.ZERO
		var offset: Vector2=nearest.position-n.player.position
		var reach: float=n.combat.weapon_profile(&"sword").range
		if policy=="reactive" and not warning.is_empty():
			direction=n.player.position-warning.position
		else:
			if gap>reach-4.0: direction=offset
			if gap<=reach and not n.combat._blocked(n.player.position,nearest.position): aim=offset
		# Keep the physical world authoritative, no teleports in the fight.
		await frame(n,direction,false,aim)
		min_stamina=minf(min_stamina,n.combat.resources.state.stamina)
		for id in GROUP_IDS:
			var t:=get_threat(n,id)
			bounded=bounded and t.home==SITES[GROUP_IDS.find(id)] and t.position.distance_to(t.home)<=Combat.RANGED_RESPONSE_RADIUS+1.0
	var hp_by_id: Dictionary={}
	var damage_sum:=0
	for id in GROUP_IDS:
		var t:=get_threat(n,id)
		hp_by_id[id]=t.hp
		damage_sum+=int(contacts[id].damage)
		expect(int(contacts[id].damage)==int(Combat.SPECIES[t.kind].hp)-int(t.hp),"actual contact ledger "+str(id))
	expect(bounded and max_engaged==2 and min_stamina>=0.0,"actual native group dynamics "+policy)
	expect(n.world_audit().valid,"group world audit "+policy)
	var xp: int=n.progression.state.total_xp
	var fight_ticks: int=metrics.frames-begin
	var combat_damage: int=metrics.damage_taken-begin_damage
	var won: bool=both_defeated and live(n)
	if won:
		expect(xp==130 and n.progression.state.masteries[&"sword"].xp==130,"separate actual group rewards")
		# No direct damage or free loot: walk to each corpse and press E.
		for pickup in range(2):
			var target: Dictionary={}
			var gap_to_loot:=INF
			for id in GROUP_IDS:
				var t:=get_threat(n,id)
				if not t.loot: continue
				var d: float=n.player.position.distance_to(t.position)
				if d<gap_to_loot: gap_to_loot=d; target=t
			if target.is_empty(): break
			for i in range(180):
				if n.combat.has_loot_nearby(): break
				await frame(n,target.position-n.player.position)
			await frame(n,Vector2.ZERO,false,Vector2.ZERO,true)
		expect(n.trade.player[&"iron_ore"]==1 and n.trade.player[&"hide"]==1 and not n.combat.collect_loot(),"separate paid drops")
		expect(n._snapshot.validate(n._snapshot.capture(n)).ok and n.world_audit().valid,"native group save-valid")
	reports.append({"case":"real_group","policy":policy,"won":won,"seconds":float(fight_ticks)/60.0,"damage":combat_damage,"approach_damage":begin_damage,"pickup_ticks":int(metrics.frames)-begin-fight_ticks,"min_hp":metrics.min_hp,"min_stamina":min_stamina,"max_engaged":max_engaged,"max_tells":max_tells,"overlap_seconds":overlap/60.0,"remaining":hp_by_id,"xp":xp,"contacts":contacts})
	release_controls()
	if won:
		n=await disk_restore(n,policy+"-paid")
		for id in GROUP_IDS:
			var dead:=get_threat(n,id)
			expect(dead.hp==0 and not dead.loot,"paid corpse remains paid "+str(id))
		expect(n.progression.state.total_xp==130 and n.trade.player[&"iron_ore"]==1 and n.trade.player[&"hide"]==1,"no duplicate group rewards on load")
		if policy=="direct":
			n.stream.ensure_region(&"oak")
			n.player.position=n.SPAWN
			n._update_context()
			n.clock.rate=4
			var ticks:=0
			for i in range(4000):
				if n.lifecycle.state.lives[GROUP_IDS[0]].generation==1 and n.lifecycle.state.lives[GROUP_IDS[1]].generation==1: break
				n._physics_process(DT)
				ticks+=1
				await physics_frame
			for id in GROUP_IDS:
				var t:=get_threat(n,id)
				expect(t.hp==Combat.SPECIES[t.kind].hp and t.loot and n.lifecycle.state.lives[id].generation==1,"independent renewed life "+str(id))
			expect(n.progression.state.total_xp==130 and n.progression.state.archived_xp==130 and n.progression.state.archived_damage[&"sword"]==13,"exact archived group progress")
			expect(n.trade.player[&"iron_ore"]==1 and n.trade.player[&"hide"]==1 and n.world_audit().valid,"renewal does not pay again")
			disk_records.append({"renewal_ticks":ticks,"xp":n.progression.state.total_xp,"archived_xp":n.progression.state.archived_xp})
			n=await disk_restore(n,"renewed-pair")
	n.free(); await process_frame

func disk_restore(n: Node,tag: String) -> Node:
	var state: Dictionary=n._snapshot.capture(n)
	expect(n._snapshot.validate(state).ok and n.world_audit().valid,"checkpoint valid "+tag)
	var store=Store.new(n._snapshot.validate,"user://saves/tests/canonical-forest-"+tag)
	var write: Dictionary=store.write(state)
	var read: Dictionary=store.read()
	expect(write.ok and read.ok and read.get("state",{})==state,"actual disk "+tag)
	if not read.ok: return n
	n.free(); await process_frame
	var restored=game(read.state)
	await physics_frame; await physics_frame
	var same: bool=restored.load_result.ok and restored._snapshot.capture(restored)==state and restored.world_audit().valid
	expect(same,"exact restored world "+tag)
	disk_records.append({"checkpoint":tag,"parity":same})
	return restored

func still(n: Node,tag: String) -> void:
	for i in range(20):
		n._process(DT)
		await RenderingServer.frame_post_draw
	var img:=root.get_texture().get_image()
	if img.is_empty():
		expect(false,"empty render "+tag)
		return
	var path:=output_dir.path_join(tag+".png")
	expect(img.save_png(path)==OK,"real viewport "+tag)
	shots.append({"tag":tag,"sha256":FileAccess.get_sha256(path),"width":img.get_width(),"height":img.get_height()})
	img.resize(640,360,Image.INTERPOLATE_NEAREST)
	print("CARLOS_GROUP_THUMB ",tag," ",Marshalls.raw_to_base64(img.save_jpg_to_buffer(0.75)))

func visual() -> void:
	if DisplayServer.get_name()=="headless":
		expect(false,"render requires window")
		return
	root.mode=Window.MODE_WINDOWED
	root.size=Vector2i(960,540)
	var n:=await at_forest(ROAD)
	n._activate_player_camera()
	n.player.reset_physics_interpolation()
	await still(n,"forest-road")
	expect(await follow(n,ROUTE),"native visual approach")
	n._activate_player_camera()
	n.player.reset_physics_interpolation()
	await still(n,"forest-pair")
	var engaged:=0
	for id in GROUP_IDS:
		if get_threat(n,id).engaged: engaged+=1
	expect(engaged==2,"two active enemies in actual visual scenario")
	release_controls()
	n.free(); await process_frame
	expect(shots.size()==2,"two actual views")

func run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="): output_dir=arg.trim_prefix("--output=")
		elif arg=="--visual": visual_mode=true
	if output_dir.is_empty():
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(output_dir)
	if visual_mode:
		await visual()
	else:
		await road_probe()
		await approach_and_retreat()
		for policy in ["direct","reactive"]:
			await real_group(policy)
		expect(reports.size()==5 and disk_records.size()==4,"complete native group, three exact restores and renewal")
	var proof: Dictionary={"checks":checks,"errors":errors,"reports":reports,"method":"canonical native roster; actual input/terrain/ledger and two renewals; controlled initial travel only; visual approval pending","disk":disk_records,"shots":shots}
	var file:=FileAccess.open(output_dir.path_join("group-visual.json" if visual_mode else "group-site.json"),FileAccess.WRITE)
	if file==null: expect(false,"manifest write")
	else:
		file.store_string(JSON.stringify(proof,"\t"))
		file.close()
	print("CARLOS_CANONICAL_GROUP ",JSON.stringify(proof))
	quit(0 if errors.is_empty() else 1)
