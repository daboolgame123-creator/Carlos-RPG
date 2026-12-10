extends "res://world/verify_wind_connections.gd"
## Actual Actor sweeps and the ordinary streamer, with initial fixtures
## placed on authored clear land. No damage, time or economy mutations.
var passages:Array[Dictionary]=[]

func crossing(n: Node,a: Vector2,z: Vector2,label: String) -> void:
	n.player.position=a
	if not await settle(n): return
	var routed: bool=Routes.segment_clear(a,z)
	expect(routed,label+" horse clearance")
	var forward:bool=await walk(n,PackedVector2Array([a,z]),label+" forward")
	var reverse:bool=false
	if forward: reverse=await walk(n,PackedVector2Array([z,a]),label+" reverse")
	passages.append({"case":label,"forward":forward,"reverse":reverse,"horse_geometry":routed})

func gate(n: Node,isolated: Vector2,start: Vector2,end: Vector2,missing: StringName,label: String) -> void:
	n.player.position=isolated
	if not await settle(n): return
	var absent:bool=not n.stream.loaded.has(missing)
	expect(absent,label+" neighbor unloaded")
	if not absent: return
	n.player.position=start
	n.stream._update_gates()
	await physics_frame
	await physics_frame
	var hit:KinematicCollision2D=n.player.move_and_collide(end-start)
	expect(hit!=null and not n.stream.loaded.has(missing),label+" temporary gate blocks")
	n.player.position=start
	if not await settle(n): return
	expect(n.stream.loaded.has(missing),label+" normal prefetch")
	await walk(n,PackedVector2Array([start,end]),label+" gate opens")

func run() -> void:
	var n:=game()
	for x:int in [64,250,480,700,960,1100,1500]:
		await crossing(n,Vector2(x,26),Vector2(x,-26),"oak-wind "+str(x))
	for y:int in [96,180,244,306,376,480]:
		await crossing(n,Vector2(1510,y),Vector2(1562,y),"oak-forest "+str(y))
	expect(passages.size()==13,"all additional crossing fixtures executed")
	await gate(n,Vector2(640,306),Vector2(480,26),Vector2(480,-26),&"wind","north off-road")
	await gate(n,Vector2(640,306),Vector2(1510,96),Vector2(1562,96),&"forest","east off-road")
	n.player.position=Vector2(26,2)
	if await settle(n):
		var hit:KinematicCollision2D=n.player.move_and_collide(Vector2(-52,0))
		expect(hit!=null and n.player.position.x>0.0,"west exterior cap cannot be crossed")
	expect(n.world_audit().valid,"world accounting unchanged")
	print("CARLOS_THREE_SEAMS_PLAY ",JSON.stringify({"checks":checks,"errors":errors,"passages":passages,"distance":distance,"peak_loaded":peak,"scope":"two additional land joins; original east join tested independently"}))
	n.free()
	quit(0 if errors.is_empty() else 1)
