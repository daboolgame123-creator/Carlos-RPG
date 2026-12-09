extends "res://world/verify_wind_connections.gd"

func run() -> void:
	var n:=game()
	n.player.position=Vector2(1490,-270)
	await settle(n)
	var tests:Array[Dictionary]=[]
	for y in [-480,-390,-330,-270,-210,-120]:
		n.player.position=Vector2(1510,y)
		if not await settle(n): break
		var a:Vector2=n.player.position
		var ok:=await walk(n,PackedVector2Array([a,Vector2(1562,y)]),"east crossing "+str(y))
		if ok: ok=await walk(n,PackedVector2Array([Vector2(1562,y),a]),"west crossing "+str(y))
		tests.append({"y":y,"ok":ok})
	expect(tests.size()==6,"all seam samples attempted")
	# ensure_region(wind) is a no-op when wind is already mounted.
	# Deliberately move away and let the real streamer unload willow first.
	# The next fixture placement does not tick streaming until after the
	# physical gate probe. This models the unavailable-neighbor condition.
	n.player.position=Vector2(640,-411)
	var isolated: bool=await settle(n)
	isolated=isolated and n.stream.loaded.has(&"wind") and not n.stream.loaded.has(&"willow")
	expect(isolated,"unloaded neighbor fixture")
	if isolated:
		n.player.position=Vector2(1510,-330)
		n.stream._update_gates()
		await physics_frame
		await physics_frame
		var hit:KinematicCollision2D=n.player.move_and_collide(Vector2(52,0))
		expect(hit!=null and n.player.position.x<1536 and not n.stream.loaded.has(&"willow"),"unloaded neighbor gate still blocks")
		n.player.position=Vector2(1510,-330)
		if await settle(n):
			expect(n.stream.loaded.has(&"willow"),"neighbor loaded after request")
			expect(await walk(n,PackedVector2Array([Vector2(1510,-330),Vector2(1562,-330)]),"gate removed after load"),"loaded neighbor traversable")
	expect(n.world_audit().valid,"world audit")
	print("CARLOS_OPEN_SEAM_TEST ",JSON.stringify({"checks":checks,"errors":errors,"crossings":tests,"distance":distance,"peak_loaded":peak}))
	n.free()
	quit(0 if errors.is_empty() else 1)
