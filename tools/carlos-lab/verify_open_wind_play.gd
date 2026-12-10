extends "res://verify_cave_playthrough.gd"
## Candidate gameplay gate: ordinary player input, real mount, disk roundtrip.
## Initial fixture placements only; no teleports during a recorded leg.
const Mount=preload("res://mount.gd")
const Routes=preload("res://horse_routes.gd")
const WEST=Vector2(1510,-330)
const EAST=Vector2(1562,-330)
var legs: Array[Dictionary]=[]

func reset_metrics() -> void:
	metrics={"frames":0,"attacks":0,"min_hp":8,"damage_taken":0}

func settle(n: Node) -> bool:
	for i in range(300):
		n.stream.update_position(n.player.position)
		var ready:=true
		for id in n.stream._wanted:
			if not n.stream.loaded.has(id): ready=false
		if ready:
			n._update_context()
			n.mount.sync()
			await physics_frame
			return expect(n.stream.loaded.has(&"wind") and n.stream.loaded.has(&"willow"),"both seam regions mounted")
		OS.delay_msec(2)
		await physics_frame
	return expect(false,"stream timeout")

func leg(n: Node, target: Vector2, sprint: bool, mode: String) -> bool:
	var start:Vector2=n.player.position
	var initial_stamina:float=n.combat.resources.state.stamina
	var initial_hp:int=n.player.hp
	var ticks:int=metrics.frames
	var distance:=0.0
	var reached:=false
	for i in range(180):
		var offset:Vector2=target-n.player.position
		if offset.length()<=4.1:
			reached=true
			break
		var before:Vector2=n.player.position
		n._process(DT)
		await frame(n,offset,sprint)
		distance+=before.distance_to(n.player.position)
		if n.player.hp<=0: break
	release_controls()
	n._process(DT)
	var expected_region:StringName=&"willow" if target.x>1536.0 else &"wind"
	expect(reached and n.current_region==expected_region,mode+" native input arrived")
	expect(n.player.hp==initial_hp and n.progression.state.total_xp==0,mode+" no damage or XP")
	expect(n.world_audit().valid,mode+" world audit")
	if sprint: expect(n.combat.resources.state.stamina<initial_stamina,mode+" actual sprint cost")
	if n.player.mounted: expect(n.mount.state.position==n.player.position,mode+" horse follows real body")
	legs.append({"mode":mode,"ticks":metrics.frames-ticks,"distance":distance,"from":[start.x,start.y],"to":[n.player.position.x,n.player.position.y],"region":str(n.current_region),"reached":reached,"mounted":n.player.mounted,"stamina_before":initial_stamina,"stamina_after":n.combat.resources.state.stamina})
	return reached

func diff_values(a: Variant, b: Variant, key: String, out: Array[String]) -> void:
	if out.size()>=40 or a==b: return
	if a is Dictionary and b is Dictionary:
		for k in a:
			if not b.has(k): out.append(key+"/"+str(k)+": missing after")
			else: diff_values(a[k],b[k],key+"/"+str(k),out)
		for k in b:
			if not a.has(k): out.append(key+"/"+str(k)+": added after")
	elif a is Array and b is Array and a.size()==b.size():
		for i in range(a.size()):
			diff_values(a[i],b[i],key+"/"+str(i),out)
	else:
		out.append(key+": "+str(a).left(140)+" -> "+str(b).left(140))

func roundtrip(n: Node, name: String) -> Node:
	release_controls()
	n._update_context()
	n.mount.sync()
	var saved:Dictionary=n._snapshot.capture(n)
	var store=Store.new(n._snapshot.validate,"user://saves/tests/open-seam-"+name+"-"+str(Time.get_ticks_usec()))
	var written:Dictionary=store.write(saved)
	var readback:Dictionary=store.read()
	if not expect(written.ok and readback.ok and readback.get("state",{})==saved,name+" disk parity"): return n
	n.free()
	await process_frame
	var next:=game(readback.state)
	var restored:Dictionary=next._snapshot.capture(next)
	var differences:Array[String]=[]
	diff_values(saved,restored,"",differences)
	print("CARLOS_OPEN_SEAM_RESTORE_DIFF ",JSON.stringify({"case":name,"load_ok":next.load_result.ok,"differences":differences}))
	expect(next.load_result.ok and restored==saved,name+" exact restore")
	expect(next.current_region==&"willow" and next.world_audit().valid,name+" region and world audit")
	await settle(next)
	return next

func run() -> void:
	label="open seam native play"
	reset_metrics()
	var n:=game()
	expect(n.stream.ensure_region(&"wind"),"wind fixture")
	n.player.position=WEST
	if await settle(n):
		expect(Routes.segment_clear(WEST,EAST),"off-road horse routing geometry")
		if await leg(n,EAST,false,"walk east"):
			n=await roundtrip(n,"foot")
			await leg(n,WEST,true,"sprint west")
	n.free()
	await process_frame

	reset_metrics()
	n=game()
	# Existing conserved purchase fixture used in verify_wind_connections.
	n.player.position=Vector2(354,274)
	n.residents[&"salma"].unbind()
	n.residents[&"salma"].position=Vector2(354,274)
	n.trade.villages[&"oak"].merchant_copper-=4
	n.trade.player[&"copper"]+=4
	var purchased:bool=n.mount.buy()
	expect(purchased,"finite horse purchase")
	n.player.position=Mount.HOME+Vector2(-28,0)
	var mounted:bool=n.mount.toggle()
	expect(mounted,"real mount")
	expect(n.stream.ensure_region(&"wind"),"mounted wind fixture")
	n.player.position=Vector2(1510,-210)
	if await settle(n) and purchased and mounted:
		expect(Routes.segment_clear(Vector2(1510,-210),Vector2(1562,-210)),"second off-road horse routing geometry")
		if await leg(n,Vector2(1562,-210),false,"ride east"):
			n=await roundtrip(n,"horse")
			expect(n.player.mounted and n.mount.state.mounted and n.mount.state.position==n.player.position,"mounted restore parity")
			await leg(n,Vector2(1510,-210),false,"ride west")
	n.free()
	await process_frame
	expect(legs.size()==4,"all four gameplay legs completed")
	print("CARLOS_OPEN_SEAM_PLAY ",JSON.stringify({"checks":checks,"errors":errors,"legs":legs,"method":"ordinary input, initial fixtures only; real disk restore, no balance change"}))
	quit(0 if errors.is_empty() else 1)
