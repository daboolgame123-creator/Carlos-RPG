extends "res://verify_cave_playthrough.gd"
## One uninterrupted ordinary-input adventure, except for an intentional
## save/load checkpoint in the hidden room and a final disk restore.
## Only initial arrival at the surface gate is positioned by the fixture.
const ITEMS := [Armory.MINE_AXE, Armory.SECRET_DAGGER, Armory.CAVE_BLADE]
const ENEMIES := [Cave.GOBLIN_ID,Cave.MINE_GOBLIN_ID,Cave.ARCHER_ID,Cave.DEEP_ARCHER_ID,Cave.GUARDIAN_ID]
var checkpoint_ok := false

func connect_damage(n: Node) -> void:
	n.player.damaged.connect(func(amount: int) -> void: metrics.damage_taken += amount)

func claim(n: Node, id: StringName) -> bool:
	var prior_xp: int = n.progression.state.total_xp
	var prior_cash: int = n.trade.player[&"copper"]
	var prior_iron: int = n.trade.player[&"iron_ore"]
	var equipped: StringName = n.armory.state.equipped
	await frame(n,Vector2.ZERO,false,Vector2.ZERO,true)
	if not expect(n.armory.state.owners[id]==&"player","normal E failed for "+str(id)): return false
	expect(n.progression.state.total_xp==prior_xp and n.trade.player[&"copper"]==prior_cash and n.trade.player[&"iron_ore"]==prior_iron and n.armory.state.equipped==equipped,"cache minted other rewards or auto-equipped "+str(id))
	return expect(n.world_audit().valid,"claim conservation "+str(id))

func west(n: Node) -> bool:
	n.stream.ensure_region(&"hollow")
	n.player.position=Cave.OUTSIDE_PORTAL
	await frame(n,Vector2.ZERO,false,Vector2.ZERO,true)
	if not expect(live(n),"ordinary cave entry"): return false
	await frame(n)
	if not await route(n,[Vector2(480,400),Vector2(480,366)]): return false
	if not await fight(n,Cave.GOBLIN_ID): return false
	if not await route(n,[Vector2(480,400),Vector2(352,400),Vector2(352,350),Vector2(184,350)]): return false
	await frame(n,Vector2.ZERO,false,Vector2.ZERO,true)
	if not expect(Cave.INSCRIPTION_ID in n.discovered,"missing inscription"): return false
	if not await route(n,[Vector2(184,336),Vector2(48,336),Vector2(-80,336)]): return false
	if not await fight(n,Cave.MINE_GOBLIN_ID): return false
	if not await route(n,[Vector2(-168,256),Vector2(-192,248)]): return false
	if not await claim(n,Armory.MINE_AXE): return false
	if not await route(n,[Vector2(-144,336),Vector2(-144,-48),Vector2(-128,-80)]): return false
	n._toggle_atlas()
	expect(not n.atlas._map._known.has(Cave.SECRET_ID),"secret visible early")
	n.atlas.close()
	if not expect(n._near_secret_switch(),"cannot reach secret switch"): return false
	await frame(n,Vector2.ZERO,false,Vector2.ZERO,true)
	await frame(n)
	if not expect(Cave.SECRET_ID in n.discovered and n.stream.loaded[Cave.REGION_ID]._secret_gate.disabled,"secret gate did not open"): return false
	if not await route(n,[Vector2(-128,-176),Vector2(-128,-248),Vector2(-144,-248)]): return false
	if not await claim(n,Armory.SECRET_DAGGER): return false
	n._toggle_atlas()
	expect(n.atlas._map._known.has(Cave.SECRET_ID) and n.atlas._map._known.has(Cave.INSCRIPTION_ID),"combined atlas discovery lost")
	n.atlas.close()
	return expect(Cave.secret_position(n.player.position),"checkpoint is not in secret")

func restore(n: Node, stage: String) -> Node:
	release_controls()
	var state: Dictionary = n._snapshot.capture(n)
	if not expect(n._snapshot.validate(state).ok and n.world_audit().valid,"invalid checkpoint "+stage): return n
	var store = Store.new(n._snapshot.validate,"user://saves/tests/07d7-"+stage+"-"+str(Time.get_ticks_usec()))
	if not expect(store.write(state).ok,"disk write "+stage): return n
	var readback: Dictionary = store.read()
	if not expect(readback.ok and readback.state==state,"disk read parity "+stage): return n
	n.free(); await process_frame
	var resumed = game(readback.state)
	await physics_frame; await physics_frame
	var equal: bool = resumed.load_result.ok and resumed._snapshot.capture(resumed)==state and resumed.world_audit().valid
	expect(equal,"resume mismatch "+stage)
	if stage=="secret":
		checkpoint_ok=equal
		expect(Cave.secret_position(resumed.player.position) and resumed.stream.loaded[Cave.REGION_ID]._secret_gate.disabled and resumed.armory.secret_chest_opened(),"secret resume lost passage/custody")
	connect_damage(resumed)
	return resumed

func east_until_guardian(n: Node) -> bool:
	if not await route(n,[Vector2(-128,-248),Vector2(-128,-48),Vector2(-144,-48),Vector2(-144,336),Vector2(48,336),Vector2(184,336),Vector2(352,336),Vector2(352,400),Vector2(480,400)]): return false
	if not await wait_safe(n): return false
	if not await route(n,[Vector2(608,400),Vector2(608,304),Vector2(784,304),Vector2(816,336)]): return false
	if not await fight(n,Cave.ARCHER_ID): return false
	if not await route(n,[Vector2(880,304),Vector2(880,248)]): return false
	if not await claim(n,Armory.CAVE_BLADE): return false
	if not await route(n,[Vector2(880,208),Vector2(976,208),Vector2(1008,208),Vector2(1040,352)]): return false
	if not await fight(n,Cave.DEEP_ARCHER_ID): return false
	# Walk the added northern loop rather than retracing the main hall.
	if not await route(n,[Vector2(1120,304),Vector2(1008,144),Vector2(1008,-48),Vector2(976,-48),Vector2(528,-48)]): return false
	if not await wait_safe(n): return false
	# The earned blade is an optional player decision, not injected gear.
	return expect(n.combat.equip(Armory.CAVE_BLADE),"earned sword equip failed")

func east_and_guardian(n: Node) -> bool:
	if not await east_until_guardian(n): return false
	if not await route(n,[Vector2(128,-48),Vector2(128,0)]): return false
	if not await fight(n,Cave.GUARDIAN_ID): return false
	if not await route(n,[Vector2(128,0),Vector2(128,80),Vector2(180,176),Vector2(248,176),Vector2(352,176),Vector2(352,400),Vector2(480,400),Vector2(480,644),Vector2(480,668)]): return false
	await frame(n,Vector2.ZERO,false,Vector2.ZERO,true)
	return expect(n.current_region==&"hollow" and not Cave.contains(n.player.position) and not n.stream.loaded.has(Cave.REGION_ID),"normal exit failed")

func final_state(n: Node) -> bool:
	var ok := true
	ok=expect(n.progression.state.total_xp==440 and n.trade.player[&"iron_ore"]==5,"five encounter reward mismatch") and ok
	for id in ITEMS:
		ok=expect(n.armory.state.owners[id]==&"player","missing reward "+str(id)) and ok
	for id in ENEMIES:
		var t := get_threat(n,id)
		ok=expect(t.hp==0 and not t.loot and n.lifecycle.state.lives[id].generation==0,"enemy reward/death state "+str(id)) and ok
	ok=expect(n.lifecycle.state.lives[Cave.GUARDIAN_ID].due==-1.0,"guardian became renewable") and ok
	ok=expect(Cave.SECRET_ID in n.discovered and Cave.INSCRIPTION_ID in n.discovered and n.armory.state.equipped==Armory.CAVE_BLADE,"discovery/equipment lost") and ok
	ok=expect(n.world_audit().valid,"final conservation") and ok
	return ok

func run() -> void:
	label="complete-expanded-cave"
	metrics={"route":label,"frames":0,"damage_taken":0,"min_hp":8,"attacks":0,"fights":[]}
	var n=game()
	connect_damage(n)
	var start_hour: float=n.clock.hours
	var start_resident: Vector2=n.residents[&"hazem"].position
	var completed: bool=await west(n)
	if completed:
		n=await restore(n,"secret")
		completed=checkpoint_ok
	if completed:
		completed=await east_and_guardian(n)
	if completed:
		expect(metrics.fights.size()==5,"not all five fights were played")
		expect(n.clock.hours>start_hour and n.residents[&"hazem"].position!=start_resident,"surface simulation stopped")
		completed=final_state(n)
	if completed:
		n=await restore(n,"exit")
		completed=final_state(n)
		# Re-enter the real gate from the surface return position, not a teleport.
		await frame(n,Vector2.ZERO,false,Vector2.ZERO,true)
		await frame(n)
		expect(live(n),"return visit refused")
		var cave = n.stream.loaded.get(Cave.REGION_ID)
		expect(is_instance_valid(cave) and cave.chest_opened and cave.mine_cache_opened and cave.secret_chest_opened and cave._secret_gate.disabled,"return visit reset caches or secret")
		completed=final_state(n) and completed
		if live(n):
			if await route(n,[Vector2(480,668)]):
				await frame(n,Vector2.ZERO,false,Vector2.ZERO,true)
				expect(n.current_region==&"hollow","return visit exit failed")
	release_controls()
	metrics.completed=completed and errors.is_empty()
	metrics.checkpoint_restored=checkpoint_ok
	metrics.xp=n.progression.state.total_xp
	metrics.iron=n.trade.player[&"iron_ore"]
	metrics.seconds=float(metrics.frames)/60.0
	metrics.elapsed_world_hours=n.clock.hours-start_hour
	metrics.audit=n.world_audit().valid
	metrics.owned_rewards=0
	for id in ITEMS:
		if n.armory.state.owners[id]==&"player": metrics.owned_rewards+=1
	n.free()
	var proof := {"checks":checks,"errors":errors,"route":metrics,"godot":Engine.get_version_info().string,"method":"normal movement, AI, queued attack and E; initial gate positioning only; disk resume; not human balance"}
	print("CARLOS_CAVE_COMPLETE ",JSON.stringify(proof))
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):
			var folder := arg.trim_prefix("--output=")
			DirAccess.make_dir_recursive_absolute(folder)
			var file := FileAccess.open(folder.path_join("complete.json"),FileAccess.WRITE)
			if file!=null: file.store_string(JSON.stringify(proof,"\t"))
	quit(0 if errors.is_empty() and metrics.completed else 1)
