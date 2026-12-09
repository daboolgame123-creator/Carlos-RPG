extends "res://verify_cave_playthrough.gd"

func secret_test() -> void:
	label="secret"
	metrics={"route":label,"frames":0,"damage_taken":0,"min_hp":8,"attacks":0,"fights":[]}
	var n = game()
	n.player.damaged.connect(func(amount: int) -> void: metrics.damage_taken += amount)
	var canonical: Dictionary = n._snapshot.capture(n)
	expect(n.armory.state.version==5 and n.armory.state.owners[Armory.SECRET_DAGGER]==Armory.CAVE_OWNER,"sealed secret stock")
	expect(not n._reveal_secret() and not n._open_secret_chest() and n._snapshot.capture(n)==canonical,"remote interaction mutated state")
	var prior: Dictionary = canonical.duplicate(true)
	prior.extensions.armory.version=3
	prior.extensions.armory.owners.erase(Armory.SECRET_DAGGER)
	prior.extensions.armory.owners.erase(Armory.WIND_SPEAR)
	prior.extensions.armory.owners[Armory.MINE_AXE]=&"player"
	var expected: Dictionary = canonical.duplicate(true)
	expected.extensions.armory.owners[Armory.MINE_AXE]=&"player"
	var restored = game(prior)
	expect(restored.load_result.ok and restored._snapshot.capture(restored)==expected,"v3 migration lost prior custody")
	restored.free()
	var bad: Dictionary = canonical.duplicate(true)
	bad.extensions.armory.owners[Armory.SECRET_DAGGER]=&"player"
	expect(not n._snapshot.validate(bad).ok,"undiscovered reward accepted")
	n.stream.ensure_region(&"hollow")
	n.player.position=Cave.OUTSIDE_PORTAL
	await frame(n,Vector2.ZERO,false,Vector2.ZERO,true)
	if not expect(live(n),"gate entry"): n.free(); return
	await frame(n)
	if not await route(n,[Vector2(480,400),Vector2(480,366)]): n.free(); return
	if not await fight(n,Cave.GOBLIN_ID): n.free(); return
	if not await route(n,[Vector2(480,400),Vector2(352,400),Vector2(352,336),Vector2(48,336),Vector2(-80,336)]): n.free(); return
	if not await fight(n,Cave.MINE_GOBLIN_ID): n.free(); return
	if not await route(n,[Vector2(-144,336),Vector2(-144,-48),Vector2(-128,-80)]): n.free(); return
	n._update_context()
	n._toggle_atlas()
	expect(not n.atlas._map._known.has(Cave.SECRET_ID) and n.atlas._map._near_place(n.atlas._map._from_world(Cave.SECRET_CHEST))==&"","undiscovered marker visible")
	n.atlas.close()
	expect(not n.stream.loaded[Cave.REGION_ID]._secret_gate.disabled,"gate already open")
	expect(n._near_secret_switch(),"switch unreachable on approach: "+str(n.player.position-Cave.ORIGIN))
	expect(n.combat._blocked(Cave.SECRET_SWITCH,Cave.SECRET_SWITCH+Vector2(0,-96)),"closed gate does not block ray")
	# The generic route driver intentionally steers around obstacles.
	# Press only up to test the actual solid barrier, not steering.
	release_controls()
	Input.action_press(&"move_up")
	Input.action_press(&"run")
	for i in 45:
		n._physics_process(DT)
		metrics.frames += 1
		await physics_frame
	release_controls()
	var stopped: Vector2 = n.player.position-Cave.ORIGIN
	print("CARLOS_SECRET_APPROACH ",JSON.stringify({"local":[stopped.x,stopped.y],"switch_distance":n.player.position.distance_to(Cave.SECRET_SWITCH),"blocked":n.combat._blocked(n.player.position,Cave.SECRET_SWITCH),"near":n._near_secret_switch(),"modal":n._modal_open()}))
	expect(not Cave.secret_position(n.player.position) and stopped.y>=-96.0 and stopped.y<=-84.0 and absf(stopped.x+128.0)<6.0,"closed gate failed to stop straight movement: "+str(stopped))
	expect(n._near_secret_switch(),"switch unreachable after collision: "+str(stopped))
	var blocked: Dictionary = n._snapshot.capture(n)
	blocked.player.position=Cave.SECRET_CHEST
	expect(not n._snapshot.validate(blocked).ok,"undiscovered interior position accepted")
	await frame(n,Vector2.ZERO,false,Vector2.ZERO,true)
	await frame(n)
	expect(Cave.SECRET_ID in n.discovered and n.stream.loaded[Cave.REGION_ID]._secret_gate.disabled,"ordinary E did not reveal gate")
	expect(not n.combat._blocked(Cave.SECRET_SWITCH,Cave.SECRET_SWITCH+Vector2(0,-96)),"open gate still blocks ray")
	n._toggle_atlas()
	expect(n.atlas._map._known.has(Cave.SECRET_ID),"secret absent from atlas")
	n.atlas._map._choose_near(n.atlas._map._from_world(Cave.SECRET_CHEST))
	expect(n.atlas._selected==Cave.SECRET_ID,"secret atlas marker unselectable")
	n.atlas.close()
	if not await route(n,[Vector2(-128,-176),Vector2(-128,-248),Vector2(-144,-248)]): n.free(); return
	var cash: int = n.trade.player[&"copper"]
	var xp: int = n.progression.state.total_xp
	await frame(n,Vector2.ZERO,false,Vector2.ZERO,true)
	expect(n.armory.state.owners[Armory.SECRET_DAGGER]==&"player" and n.stream.loaded[Cave.REGION_ID].secret_chest_opened,"secret claim or art failed")
	expect(n.trade.player[&"copper"]==cash and n.progression.state.total_xp==xp and n.armory.state.equipped==&"starter_sword","secret minted cash/XP or equipped")
	var state: Dictionary = n._snapshot.capture(n)
	expect(not n._open_secret_chest() and n._snapshot.capture(n)==state,"repeat claim changed state")
	expect(n.world_audit().valid and n._snapshot.validate(state).ok,"secret conservation")
	var store = Store.new(n._snapshot.validate,"user://saves/tests/07d4-"+str(Time.get_ticks_usec()))
	expect(store.write(state).ok,"secret save failed")
	var readback: Dictionary = store.read()
	expect(readback.ok and readback.state==state,"secret disk parity")
	if readback.ok:
		n.free(); await process_frame
		n=game(readback.state)
		await physics_frame; await physics_frame
		expect(n.load_result.ok and n._snapshot.capture(n)==state,"secret resume parity")
		expect(n.stream.loaded[Cave.REGION_ID]._secret_gate.disabled and n.stream.loaded[Cave.REGION_ID].secret_chest_opened,"secret resume gate/custody")
		expect(n.armory.secret_chest_opened() and n.world_audit().valid,"secret resume audit")
	if not await route(n,[Vector2(-128,-248),Vector2(-128,-48),Vector2(-144,-48),Vector2(-144,336),Vector2(48,336),Vector2(352,336),Vector2(352,400),Vector2(480,400),Vector2(480,644),Vector2(480,668)]): n.free(); return
	await frame(n,Vector2.ZERO,false,Vector2.ZERO,true)
	expect(n.current_region==&"hollow" and n.armory.state.owners[Armory.SECRET_DAGGER]==&"player","secret escape/custody")
	n.free(); await process_frame

func run() -> void:
	await secret_test()
	release_controls()
	var proof := {"checks":checks,"errors":errors,"godot":Engine.get_version_info().string,"method":"real player movement, collision, attack and E; initial gate fixture only"}
	print("CARLOS_CAVE_SECRET ",JSON.stringify(proof))
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):
			var folder := arg.trim_prefix("--output=")
			DirAccess.make_dir_recursive_absolute(folder)
			var file := FileAccess.open(folder.path_join("secret.json"),FileAccess.WRITE)
			if file!=null: file.store_string(JSON.stringify(proof,"\t"))
	quit(0 if errors.is_empty() else 1)
