extends "res://world/verify_wind_encounters.gd"
## WORLD-02C2B4: test one canonical optional encounter; no new terrain,
## road, cache, equipment, story, or public save override.
const VETERAN:=&"wind_north_veteran"
const SITE:=Vector2(1300,-455)
const ROAD:=Vector2(1300,-270)
const APPROACH:=Vector2(1300,-345)
var output_dir:=""
var visual_mode:=false
var shots: Array[Dictionary]=[]

func verify_site(n: Node) -> void:
	var t:=get_threat(n,VETERAN)
	expect(not t.is_empty() and t.kind==&"goblin_veteran" and t.region==&"wind" and t.home==SITE,"exact native identity")
	if t.is_empty(): return
	expect(t.hp==12 and t.loot and is_instance_valid(t.actor),"native first life")
	var shape:=CircleShape2D.new()
	shape.radius=14.0
	var query:=PhysicsShapeQueryParameters2D.new()
	query.shape=shape
	query.collision_mask=1
	var clear:=true
	for x in range(-40,41,20):
		for y in range(-40,41,20):
			query.transform=Transform2D(0.0,SITE+Vector2(x,y))
			if not n.player.get_world_2d().direct_space_state.intersect_shape(query,1).is_empty(): clear=false
	expect(clear,"80px local combat area physical clearance")
	var definition: Resource=load("res://regions/wind.tres")
	var distances: Array[float]=[]
	for road in definition.roads:
		var closest:=INF
		for i in range(road.size()-1):
			closest=minf(closest,SITE.distance_to(Geometry2D.get_closest_point_to_segment(SITE,road[i],road[i+1])))
		distances.append(closest)
		expect(closest>float(Combat.SPECIES[t.kind].detect)+30.0,"off authored road detection")
	for id in WindIds:
		var other:=get_threat(n,id)
		expect(SITE.distance_to(other.home)>float(Combat.SPECIES[t.kind].detect)+float(Combat.SPECIES[other.kind].detect)+20.0,"separate encounter "+str(id))
	reports.append({"site":[SITE.x,SITE.y],"road_distances":distances,"clearance":clear})

func road_both_ways() -> void:
	label="main road both ways"
	init_metrics()
	var n=game()
	await at_wind(n,Vector2(700,-30))
	verify_site(n)
	var route_points: Array[Vector2]=[Vector2(700,-94),Vector2(805,-176),Vector2(955,-210),Vector2(1105,-270),ROAD,Vector2(1475,-270),ROAD,Vector2(1105,-270),Vector2(955,-210),Vector2(805,-176),Vector2(700,-94),Vector2(700,-30)]
	var ok:=true
	for point in route_points:
		if not await walk_world(n,point):
			ok=false
			break
		for id in WindIds+[VETERAN]:
			var t:=get_threat(n,id)
			expect(not t.engaged and t.hp==Combat.SPECIES[t.kind].hp,"main road did not engage "+str(id))
	expect(ok and metrics.damage_taken==0 and metrics.attacks==0 and n.player.hp==8 and n.world_audit().valid,"main road safe both ways")
	reports.append({"route":label,"completed":ok,"damage":metrics.damage_taken,"frames":metrics.frames})
	release_controls()
	n.free(); await process_frame

func withdraw() -> void:
	label="optional approach and disengage"
	init_metrics()
	var n=game()
	await at_wind(n,ROAD)
	var t:=get_threat(n,VETERAN)
	var ok:=await walk_world(n,APPROACH)
	for i in range(18):
		if t.engaged: break
		await frame(n)
	expect(ok and t.engaged and t.hp==12,"deliberate approach starts optional encounter")
	ok=await walk_world(n,ROAD) and ok
	# Continue down the known road, outside the immutable home leash.
	ok=await walk_world(n,Vector2(1105,-270)) and ok
	for i in range(300):
		if not t.engaged and t.position.distance_to(t.home)<3.0: break
		await frame(n)
	expect(ok and not t.engaged and t.position.distance_to(t.home)<3.0 and t.hp==12,"can leave and enemy returns to native home")
	expect(n.player.hp>0 and n.progression.state.total_xp==0 and n.world_audit().valid,"withdrawal not a free reward")
	reports.append({"route":label,"completed":ok,"return_gap":t.position.distance_to(t.home),"damage":metrics.damage_taken,"frames":metrics.frames})
	release_controls()
	n.free(); await process_frame

func veteran_fight() -> void:
	label="native early veteran encounter"
	init_metrics()
	var n=game()
	await at_wind(n,ROAD)
	var ok:=await walk_world(n,APPROACH)
	var won:=false
	if ok: won=await fight(n,VETERAN,false,false)
	expect(ok and won,"ordinary input veteran victory and pickup")
	var t:=get_threat(n,VETERAN)
	if won:
		expect(t.hp==0 and not t.loot and not n.combat.collect_loot(),"one real corpse pickup")
		expect(n.progression.state.total_xp==120 and n.progression.state.masteries[&"sword"].xp==120 and n.trade.player[&"iron_ore"]==1,"exact encounter reward")
		var saved: Dictionary=n._snapshot.capture(n)
		var store=Store.new(n._snapshot.validate,"user://saves/tests/veteran-native-fight")
		var write: Dictionary=store.write(saved)
		var read: Dictionary=store.read()
		expect(write.ok and read.ok and read.get("state",{})==saved,"native paid corpse disk parity")
		if read.ok:
			n.free(); await process_frame
			n=game(read.state)
			t=get_threat(n,VETERAN)
			expect(n.load_result.ok and n._snapshot.capture(n)==saved and t.hp==0 and not t.loot,"native paid corpse exact resume")
		expect(await walk_world(n,ROAD),"normal walk back to main road")
		expect(n.world_audit().valid,"fight and return world audit")
	for id in WindIds:
		var other:=get_threat(n,id)
		expect(other.hp==Combat.SPECIES[other.kind].hp and not other.engaged,"old optional enemy unaffected "+str(id))
	reports.append({"route":label,"won":won,"frames":metrics.frames,"damage":metrics.damage_taken,"fights":metrics.fights})
	release_controls()
	n.free(); await process_frame

func capture_native(n: Node,tag: String) -> void:
	# Let camera settle, without advancing the world or editing UI.
	for i in range(20):
		n._process(DT)
		await RenderingServer.frame_post_draw
	var img:=root.get_texture().get_image()
	if img.is_empty():
		expect(false,"empty viewport")
		return
	img.resize(640,360,Image.INTERPOLATE_NEAREST)
	var path:=output_dir.path_join(tag+".png")
	expect(img.save_png(path)==OK,"native site still")
	shots.append({"tag":tag,"sha256":FileAccess.get_sha256(path)})
	print("CARLOS_VETERAN_SITE_THUMB ",tag," ",Marshalls.raw_to_base64(img.save_jpg_to_buffer(0.75)))

func site_visual() -> void:
	if DisplayServer.get_name()=="headless":
		expect(false,"native renderer required")
		return
	root.mode=Window.MODE_WINDOWED
	root.size=Vector2i(960,540)
	init_metrics()
	var n=game()
	await at_wind(n,SITE+Vector2(42,0))
	n._activate_player_camera()
	n.player.reset_physics_interpolation()
	var t:=get_threat(n,VETERAN)
	expect(is_instance_valid(t.actor) and t.hp==12,"real veteran site")
	await capture_native(n,"veteran-site-side")
	n.combat._tick_threat(t,t.actor,DT)
	for i in range(10):
		n.combat._tick_threat(t,t.actor,DT)
		await physics_frame
	expect(t.windup>0.0,"native side tell")
	await capture_native(n,"veteran-site-tell")
	n.free(); await process_frame
	expect(shots.size()==2,"two native site images")

func run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="): output_dir=arg.trim_prefix("--output=")
		elif arg=="--visual": visual_mode=true
	if output_dir.is_empty():
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(output_dir)
	if visual_mode:
		await site_visual()
	else:
		await road_both_ways()
		await withdraw()
		await veteran_fight()
	var proof: Dictionary={"checks":checks,"errors":errors,"reports":reports,"shots":shots,"visual":visual_mode}
	var file:=FileAccess.open(output_dir.path_join("site-visual.json" if visual_mode else "site.json"),FileAccess.WRITE)
	if file==null: expect(false,"proof write")
	else:
		file.store_string(JSON.stringify(proof,"\t"))
		file.close()
	print("CARLOS_VETERAN_SITE ",JSON.stringify(proof))
	quit(0 if errors.is_empty() else 1)
