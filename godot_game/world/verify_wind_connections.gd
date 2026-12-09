extends SceneTree
## Live terrain, actual Actor movement, native stream and disk restore.
## Geometry-only: do not advance combat/time or collide with dynamic NPCs.
## Existing gameplay suites cover those systems without these fixtures.
const Scene=preload("res://game.tscn")
const Store=preload("res://save_store.gd")
const Mount=preload("res://mount.gd")
const Routes=preload("res://horse_routes.gd")
const Cave=preload("res://cave_interior.gd")
const START=Vector2(850,307)
const STOP=Vector2(1890,-270)
const TOWER=Vector2(415,-306)
var checks:=0
var errors: Array[String]=[]
var distance:=0.0
var seen: Array[StringName]=[]
var peak:=0
var directory: String="user://saves/tests/wind-"+str(Time.get_ticks_usec())

func _initialize() -> void: call_deferred("run")
func expect(ok: bool,label: String) -> void:
	checks+=1
	if not ok: errors.append(label)

func game(state: Dictionary={}) -> Node:
	var n=Scene.instantiate()
	n.boot_mode=&"fresh" if state.is_empty() else &"resume"
	n.incoming_snapshot=state
	n.persistence_enabled=false
	root.add_child(n)
	n.set_process(false)
	n.set_physics_process(false)
	n.clock.set_process(false)
	# Terrain-only mask is a test fixture, never a gameplay change.
	n.player.collision_mask=1
	return n

func road(n: Node,id: StringName,index: int=0) -> PackedVector2Array:
	for r in n.stream.definitions:
		if r.id==id: return r.roads[index].duplicate()
	return PackedVector2Array()

func settle(n: Node) -> bool:
	for i in range(300):
		n.stream.update_position(n.player.position)
		var ready:=true
		for id in n.stream._wanted:
			if not n.stream.loaded.has(id): ready=false
		if ready:
			await physics_frame
			return true
		OS.delay_msec(2)
		await physics_frame
	expect(false,"stream timed out at "+str(n.player.position))
	return false

func sync_context(n: Node) -> void:
	n._update_context()
	n.mount.sync()
	n.atlas.update_player(n.player.position,n.discovered)
	if n.current_region not in seen: seen.append(n.current_region)
	peak=maxi(peak,n.stream.loaded.size())

func walk(n: Node,route: PackedVector2Array,label: String) -> bool:
	if route.size()<2 or n.player.position.distance_to(route[0])>0.15:
		expect(false,label+" invalid start")
		return false
	for i in range(1,route.size()):
		var target:=route[i]
		var start: Vector2=n.player.position
		var count:=maxi(1,ceili(start.distance_to(target)/3.0))
		for j in range(1,count+1):
			var point:=start.lerp(target,float(j)/count)
			var motion: Vector2=point-n.player.position
			n.stream.update_position(n.player.position)
			var ready:=true
			for id in n.stream._wanted:
				if not n.stream.loaded.has(id): ready=false
			if not ready:
				if not await settle(n): return false
			var contact: KinematicCollision2D=n.player.move_and_collide(motion)
			if contact!=null or n.player.position.distance_to(point)>0.08:
				expect(false,label+" blocked at "+str(point))
				return false
			distance+=motion.length()
			sync_context(n)
			await physics_frame
	expect(n.player.position.distance_to(route[-1])<0.1,label+" arrived")
	return true

func roundtrip(n: Node,label: String) -> Node:
	sync_context(n)
	var state: Dictionary=n._snapshot.capture(n)
	var valid: Dictionary=n._snapshot.validate(state)
	expect(valid.ok,label+" validate "+str(valid.get("error","")))
	if not valid.ok: return n
	var store=Store.new(n._snapshot.validate,directory+"/"+label)
	var written: Dictionary=store.write(state)
	var readback: Dictionary=store.read()
	expect(written.ok and readback.ok and readback.get("state",{})==state,label+" disk parity")
	if not readback.ok: return n
	n.free()
	await process_frame
	var next:=game(readback.state)
	expect(next.load_result.ok and next._snapshot.capture(next)==state,label+" native resume unchanged")
	expect(next.stream.loaded.has(&"wind") and next.current_region==&"wind",label+" correct terrain restored")
	expect(next.world_audit().valid,label+" world audit")
	await settle(next)
	return next

func run() -> void:
	var n:=game()
	expect(n.stream.definitions.size()==5 and not n.stream.definitions.has(n.stream.INTERIOR),"five exterior regions; cave separate")
	expect(n._snapshot.validate(n._snapshot.capture(n)).ok,"fresh snapshot valid")
	expect(&"wind" not in n.discovered and &"wind_watchtower" not in n.discovered,"unvisited region hidden")
	expect(n.atlas._map._world.end.x<Cave.ORIGIN.x,"surface atlas excludes cave")
	# Unloaded neighbor gate must physically stop the actor at the portal.
	n.player.position=Vector2(700,20)
	n.stream.ensure_region(&"oak")
	n.stream._update_gates()
	await physics_frame
	await physics_frame
	var gate_hit: KinematicCollision2D=n.player.move_and_collide(Vector2(0,-40))
	expect(gate_hit!=null and n.player.position.y>=0.0 and not n.stream.loaded.has(&"wind"),"unloaded neighbor is gated")
	# Initial fixture starts on existing public road; subsequent travel
	# is physical, including both region crossings and optional detour.
	n.player.position=START
	sync_context(n)
	await settle(n)
	var oak:=road(n,&"oak",8)
	oak.reverse()
	var main:=road(n,&"wind")
	var side:=road(n,&"wind",1)
	expect(oak.size()==4 and oak[0]==START and oak[-1]==main[0],"oak route joins wind")
	expect(main[-1]==Vector2(1536,-270) and side[0]==main[3] and side[-1]==main[5],"two routes and east exit")
	for path: PackedVector2Array in [oak,main,side]:
		for i in range(path.size()-1):
			expect(Routes.segment_clear(path[i],path[i+1]),"horse graph leg "+str(path[i])+" to "+str(path[i+1]))
	var foot: bool=await walk(n,oak,"oak north approach")
	if foot: foot=await walk(n,main.slice(0,4),"walk into wind")
	if foot: foot=await walk(n,side.slice(0,7),"tower and lookout")
	if foot:
		expect(n.current_region==&"wind" and &"wind_watchtower" in n.discovered and &"wind_lookout" in n.discovered,"discovery by physical exploration")
		n._toggle_atlas()
		expect(n.atlas.is_open() and n.atlas._map._player==n.player.position,"atlas player correct")
		var marker: Vector2=n.atlas._map._from_world(TOWER)
		expect(n.atlas._map._near_place(marker)==&"wind_watchtower","new landmark selectable")
		n.atlas.close()
		n=await roundtrip(n,"foot-lookout")
		foot=await walk(n,side.slice(6),"resume side path")
	if foot: foot=await walk(n,main.slice(5),"wind east exit")
	var willow_path:=PackedVector2Array([Vector2(1536,-270),Vector2(1600,-270),Vector2(1732,-276),Vector2(1876,-271),STOP])
	if foot: foot=await walk(n,willow_path,"willow arrival")
	expect(foot and n.current_region==&"willow","oak-wind-willow journey")
	if foot:
		foot=await walk(n,PackedVector2Array([STOP,Vector2(2096,-270),Vector2(2251,-274),Vector2(2436,-270),Vector2(2436,0),Vector2(2436,306),Vector2(2251,302),Vector2(2096,306),Vector2(1876,305),Vector2(1732,300),Vector2(1600,306),Vector2(1536,306),Vector2(1472,306),Vector2(1216,302),Vector2(994,312),START]),"original forest return")
	expect(foot and n.current_region==&"oak" and n.player.position.distance_to(START)<0.1,"full physical loop")
	expect(n.world_audit().valid,"walking world audit")
	n.free()
	await process_frame
	n=game()
	# Established conserved purchase fixture, then the real mounted body.
	n.player.position=Vector2(354,274)
	n.residents[&"salma"].unbind()
	n.residents[&"salma"].position=Vector2(354,274)
	n.trade.villages[&"oak"].merchant_copper-=4
	n.trade.player[&"copper"]+=4
	expect(n.mount.buy(),"finite horse purchase")
	n.player.position=Mount.HOME+Vector2(-28,0)
	expect(n.mount.toggle(),"mount existing owned horse")
	n.player.position=START
	sync_context(n)
	await settle(n)
	var mounted: bool=await walk(n,oak,"mounted north approach")
	if mounted: mounted=await walk(n,main.slice(0,5),"mounted wind main route")
	if mounted:
		expect(n.player.mounted and n.mount.state.position==n.player.position and n.current_region==&"wind","actual mounted state")
		n=await roundtrip(n,"mounted-wind")
		expect(n.player.mounted and n.mount.state.position==n.player.position,"mounted disk restore")
		mounted=await walk(n,main.slice(4),"mounted east crossing")
	if mounted: mounted=await walk(n,willow_path,"mounted willow")
	expect(mounted and n.current_region==&"willow","mounted crossing")
	expect(n.world_audit().valid,"mounted world audit")
	var state: Dictionary=n._snapshot.capture(n)
	var invalid:=state.duplicate(true)
	invalid.world.current_region=&"imaginary_region"
	expect(not n._snapshot.validate(invalid).ok,"unknown region rejected")
	invalid=state.duplicate(true)
	invalid.player.position=Vector2(700,-700)
	if invalid.extensions.has(&"mount"): invalid.extensions[&"mount"].position=invalid.player.position
	expect(not n._snapshot.validate(invalid).ok,"outside north boundary rejected")
	print("CARLOS_WIND_CONNECTIONS ",JSON.stringify({"checks":checks,"errors":errors,"distance":distance,"visited":seen,"peak_loaded":peak,"foot_loop":foot,"mounted":mounted}))
	n.free()
	quit(0 if errors.is_empty() else 1)
