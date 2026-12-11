extends "res://lab_p5a_movement.gd"
## Actual player input, owned mount, loaded region crossing and cave
## interaction. Reuse the accepted P5A movement cases unchanged.
var travel_rows: Array[Dictionary]=[]
var output: String=""

func ride(n: Node) -> void:
	n.player.position=Vector2(354,274)
	n.residents[&"salma"].unbind()
	n.residents[&"salma"].position=n.player.position
	n.trade.villages[&"oak"].merchant_copper-=4
	n.trade.player[&"copper"]+=4
	expect(n.mount.buy(),"owned mount by finite transaction")
	n.player.position=LabMount.HOME+Vector2(-28,0)
	await physics_frame; await physics_frame
	expect(n.mount.toggle() and n.player.mounted and n.mount.state.owner==&"player","native mount toggle")

func wall(n: Node,point: Vector2,size: Vector2) -> StaticBody2D:
	var block:=StaticBody2D.new()
	block.position=point
	block.collision_layer=1
	block.collision_mask=0
	var shape:=RectangleShape2D.new()
	shape.size=size
	var collider:=CollisionShape2D.new()
	collider.shape=shape
	block.add_child(collider)
	n.add_child(block)
	return block

func camera_visible(n: Node) -> bool:
	n._camera.force_update_scroll()
	await process_frame
	await physics_frame
	n._camera.force_update_scroll()
	var tr: Transform2D=n.get_canvas_transform()
	var viewport: Rect2=n.get_viewport_rect()
	var p: Vector2=n.player.global_position
	return n._camera.is_current() and viewport.has_point(tr*p) and viewport.has_point(tr*(p+Vector2(0,-44)))

func native_check(n: Node,tag: String) -> void:
	expect(n.world_audit().valid and n._snapshot.validate(n._snapshot.capture(n)).ok,"world/save valid "+tag)

func mount_speed_case(rate: int) -> void:
	var n:=game()
	release_controls()
	await ride(n)
	n.player.position=ORIGIN
	n.mount.sync()
	n._activate_player_camera()
	n.clock.rate=rate
	await physics_frame; await physics_frame
	var start: Vector2=n.player.position
	var stamina: float=n.combat.resources.state.stamina
	var hour: float=n.clock.hours
	Input.action_press(&"move_right")
	Input.action_press(&"run")
	await step(n,60)
	release_controls()
	var distance: float=n.player.position.distance_to(start)
	var radius: float=(n.player.get_child(0).shape as CircleShape2D).radius
	expect(absf(distance-LabMount.SPEED)<0.6 and absf(n.player.position.y-start.y)<0.5,"actual mounted speed x"+str(rate))
	expect(n.mount.state.position==n.player.position and radius==10.0 and n.player.mounted,"mounted radius and position")
	expect(absf(n.combat.resources.state.stamina-stamina)<0.001 and n.player.hp==8,"mounted no sprint stamina charge")
	var visible:=await camera_visible(n)
	expect(visible,"mounted camera follows")
	var end: Vector2=n.player.position
	await step(n,1)
	expect(n.player.position.distance_to(end)<0.05,"release stops mount")
	native_check(n,"mounted")
	travel_rows.append({"case":"mounted","rate":rate,"ticks":60,"distance":distance,"radius":radius,"stamina_used":stamina-n.combat.resources.state.stamina,"world_hours":n.clock.hours-hour,"camera_visible":visible})
	n.free()
	await process_frame

func load_neighbor(n: Node) -> bool:
	n.stream.update_position(Vector2(1510,306))
	for i in range(300):
		n.stream.update_position(Vector2(1510,306))
		if n.stream.loaded.has(&"forest"): return true
		OS.delay_msec(2)
		await physics_frame
	return false

func seam_case(rate: int,mounted: bool) -> void:
	var n:=game()
	release_controls()
	if mounted: await ride(n)
	n.clock.rate=rate
	expect(await load_neighbor(n),"actual threaded neighbor load")
	n.player.position=Vector2(1500,306)
	n.mount.sync()
	n._activate_player_camera()
	await physics_frame; await physics_frame
	var start: Vector2=n.player.position
	var speed: float=LabMount.SPEED if mounted else n.progression.walk_speed()
	var contacts:=0
	var unloaded:=0
	Input.action_press(&"move_right")
	for i in range(30):
		await step(n,1)
		contacts+=n.player.get_slide_collision_count()
		if not n.stream.contains_loaded_point(n.player.position): unloaded+=1
	release_controls()
	var distance: float=n.player.position.distance_to(start)
	expect(absf(distance-speed*0.5)<0.6 and n.current_region==&"forest","cross actual oak/forest seam")
	expect(unloaded==0 and contacts==0 and n.player.hp==8,"no unloaded motion or contacts on clear seam")
	var visible:=await camera_visible(n)
	expect(visible and n._camera.limit_left==0 and n._camera.limit_right==3072,"continuous surface camera")
	native_check(n,"seam")
	travel_rows.append({"case":"seam","rate":rate,"mounted":mounted,"ticks":30,"distance":distance,"contacts":contacts,"unloaded_ticks":unloaded,"region":n.current_region,"camera_visible":visible})
	n.free()
	await process_frame

func narrow_case(mounted: bool) -> void:
	var n:=game()
	release_controls()
	if mounted: await ride(n)
	n.player.position=ORIGIN
	n.mount.sync()
	n._activate_player_camera()
	var gap:=18.0
	wall(n,Vector2(1100,306+gap/2.0+45.0),Vector2(120,90))
	wall(n,Vector2(1100,306-gap/2.0-45.0),Vector2(120,90))
	await physics_frame; await physics_frame
	var contacts:=0
	var entered:=0
	var lateral:=0.0
	Input.action_press(&"move_right")
	for i in range(120):
		await step(n,1)
		contacts+=n.player.get_slide_collision_count()
		lateral=maxf(lateral,absf(n.player.position.y-306.0))
		if n.player.position.x>1040.0 and n.player.position.x<1160.0 and absf(n.player.position.y-306.0)<gap*0.5: entered+=1
	release_controls()
	var radius: float=(n.player.get_child(0).shape as CircleShape2D).radius
	if mounted:
		expect(entered==0 and contacts>0 and n.player.position.x<1040.0,"mounted diameter 20 cannot enter width 18")
	else:
		expect(entered>0 and contacts==0 and n.player.position.x>1160.0,"foot diameter 14 passes width 18")
	expect(n.player.hp==8,"physical narrow passage no damage")
	var visible:=await camera_visible(n)
	expect(visible,"camera in narrow case")
	native_check(n,"narrow")
	travel_rows.append({"case":"narrow","mounted":mounted,"gap":gap,"radius":radius,"entered_ticks":entered,"contacts":contacts,"end":n.player.position,"max_lateral":lateral,"camera_visible":visible})
	n.free()
	await process_frame

func blocked_roll(rate: int) -> void:
	var n:=game()
	release_controls()
	n.player.position=ORIGIN
	n._activate_player_camera()
	n.clock.rate=rate
	wall(n,Vector2(1032,306),Vector2(6,80))
	await physics_frame; await physics_frame
	var stamina: float=n.combat.resources.state.stamina
	Input.action_press(&"move_right")
	var event:=InputEventKey.new()
	event.physical_keycode=KEY_V
	event.pressed=true
	n._unhandled_input(event)
	var contacts:=0
	for i in range(12):
		await step(n,1)
		contacts+=n.player.get_slide_collision_count()
		if i==0:
			expect(n.dodge.active(),"paid roll actually started")
			Input.action_release(&"move_right")
	release_controls()
	var distance: float=n.player.position.distance_to(ORIGIN)
	var cost: float=stamina-n.combat.resources.state.stamina
	expect(distance<23.0 and contacts>0 and n.player.position.x<1023.0,"roll stops at solid wall")
	expect(not n.dodge.active() and absf(cost-LabResources.DODGE_COST)<0.01 and absf(n.dodge.state.cooldown-LabDodge.GAP)<0.00001,"wall does not change paid roll clock/cost")
	var visible:=await camera_visible(n)
	expect(visible,"roll camera")
	native_check(n,"blocked roll")
	travel_rows.append({"case":"blocked-roll","rate":rate,"ticks":12,"distance":distance,"contacts":contacts,"stamina_used":cost,"gap_after":n.dodge.state.cooldown,"camera_visible":visible})
	n.free()
	await process_frame

func cave_case(rate: int) -> void:
	var n:=game()
	release_controls()
	n.clock.rate=rate
	n.stream.ensure_region(&"hollow")
	n.player.position=Cave.OUTSIDE_PORTAL
	n._activate_player_camera()
	await physics_frame; await physics_frame
	n._interact(false)
	await step(n,2)
	var arrived: bool=n.player.position==Cave.ARRIVAL and n.stream.loaded.has(Cave.REGION_ID)
	var inside_camera:=await camera_visible(n)
	expect(arrived and inside_camera and n._camera.limit_left==int(Cave.BOUNDS.position.x),"real portal arrival and camera")
	var start: Vector2=n.player.position
	Input.action_press(&"move_down")
	await step(n,20)
	release_controls()
	var inside_distance: float=n.player.position.distance_to(start)
	expect(inside_distance>20.0 and inside_distance<40.0 and n.player.position.distance_to(Cave.EXIT_POINT)<34.0,"walk actual interior gate approach")
	n._interact(false)
	await step(n,2)
	var returned: bool=n.player.position==Cave.RETURN_POINT and n.stream.loaded.has(&"hollow")
	var outside_camera:=await camera_visible(n)
	expect(returned and outside_camera and n._camera.limit_left==0 and n._camera.limit_right==3072,"actual portal return and camera")
	expect(n.player.hp==8 and not n._aim.active and not n.dodge.active(),"portal preserves health and clears transient input")
	native_check(n,"cave transition")
	travel_rows.append({"case":"cave","rate":rate,"interior_distance":inside_distance,"arrived":arrived,"returned":returned,"inside_camera":inside_camera,"outside_camera":outside_camera})
	n.free()
	await process_frame

func run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="): output=arg.trim_prefix("--output=")
	if output.is_empty():
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(output)
	for rate in [1,2,4]:
		for mode in ["walk","run","roll"]: await movement_case(rate,mode)
		await mount_speed_case(rate)
		await seam_case(rate,false)
		await seam_case(rate,true)
		await blocked_roll(rate)
		await cave_case(rate)
	await diagonal_case()
	await narrow_case(false)
	await narrow_case(true)
	expect(movement_rows.size()==10 and travel_rows.size()==17,"complete native travel matrix")
	for mode in ["walk","run","roll"]:
		var distances: Array=[]
		for row in movement_rows:
			if row.mode==mode: distances.append(row.distance)
		expect(distances.size()==3 and absf(distances.max()-distances.min())<0.05,"world speed invariant "+mode)
	for kind in ["mounted","blocked-roll","cave"]:
		var distances: Array=[]
		for row in travel_rows:
			if row.case==kind: distances.append(row.interior_distance if kind=="cave" else row.distance)
		expect(distances.size()==3 and absf(distances.max()-distances.min())<0.05,"world speed invariant "+kind)
	for mounted in [false,true]:
		var distances: Array=[]
		for row in travel_rows:
			if row.case=="seam" and row.mounted==mounted: distances.append(row.distance)
		expect(distances.size()==3 and absf(distances.max()-distances.min())<0.05,"world speed invariant seam")
	var proof: Dictionary={"checks":checks,"errors":errors,"movement":movement_rows,"travel":travel_rows,"camera":camera_row,"method":"existing P5A native movement, real mount purchase/toggle, actual mounted terrain and portals, isolated test walls; 60Hz and clock x1/2/4"}
	var f:=FileAccess.open(output.path_join("travel.json"),FileAccess.WRITE)
	if f!=null:
		f.store_string(JSON.stringify(proof,"\t"))
		f.close()
	else: expect(false,"travel output")
	print("CARLOS_P5D_TRAVEL_GATE ",JSON.stringify(proof))
	quit(0 if errors.is_empty() else 1)
