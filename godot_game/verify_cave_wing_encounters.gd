extends "res://verify_cave_playthrough.gd"
## Reuse the normal movement/attack/E driver, not direct damage or grants.
const CodecWing = preload("res://save_codec.gd")
const WingIds := [Cave.MINE_GOBLIN_ID,Cave.DEEP_ARCHER_ID]

func migration() -> void:
	label = "07D1 compatibility"
	var n = game()
	var canonical: Dictionary = n._snapshot.capture(n)
	var previous: Dictionary = canonical.duplicate(true)
	for record in previous.extensions.lifecycle.extra.slice(4):
		previous.extensions.lifecycle.lives.erase(record.id)
		previous.extensions.progression.encounters.erase(record.id)
	previous.extensions.lifecycle.extra.resize(4)
	expect(n._snapshot.validate(previous).ok,"exact 07D1 prefix refused")
	var before: Dictionary = previous.duplicate(true)
	var restored = game(previous)
	expect(restored.load_result.ok and restored._snapshot.capture(restored)==canonical,"append-only migration changed prior world")
	expect(previous==before,"caller state mutated")
	for id in WingIds:
		var t := get_threat(restored,id)
		expect(t.hp==0 and not t.loot and restored.lifecycle.state.lives[id].generation==-1,"load created living enemy")
	expect(restored.progression.state.total_xp==0 and restored.lifecycle.state.created==canonical.extensions.lifecycle.created,"load invented reward/source")
	expect(restored.world_audit().valid,"migrated conservation")
	var forged: Dictionary = previous.duplicate(true)
	forged.extensions.lifecycle.extra.append(canonical.extensions.lifecycle.extra[4].duplicate(true))
	forged.extensions.lifecycle.lives[WingIds[0]]=canonical.extensions.lifecycle.lives[WingIds[0]].duplicate(true)
	forged.extensions.progression.encounters[WingIds[0]]=canonical.extensions.progression.encounters[WingIds[0]].duplicate(true)
	expect(not restored._snapshot.validate(forged).ok,"unreleased partial roster accepted")
	n.free(); restored.free(); await process_frame

func wing_route(n: Node) -> bool:
	n.stream.ensure_region(&"hollow")
	n.player.position=Cave.OUTSIDE_PORTAL
	await frame(n,Vector2.ZERO,false,Vector2.ZERO,true)
	if not expect(live(n),"real gate entry"): return false
	await frame(n)
	for id in WingIds:
		var t := get_threat(n,id)
		expect(t.hp==Combat.SPECIES[t.kind].hp and t.loot and is_instance_valid(t.actor),"new wing life not activated")
		expect(n.lifecycle.state.lives[id].generation==0 and not t.engaged,"new encounter threatens arrival")
		expect(Cave.contains_floor(t.home),"new home is solid")
	if not await route(n,[Vector2(480,400),Vector2(480,366)]): return false
	if not await fight(n,Cave.GOBLIN_ID): return false
	if not await route(n,[Vector2(480,400),Vector2(352,400),Vector2(352,336),Vector2(48,336),Vector2(-80,336)]): return false
	if not await fight(n,Cave.MINE_GOBLIN_ID): return false
	if not await route(n,[Vector2(-168,256),Vector2(-192,248)]): return false
	n._update_context()
	expect(not n.stream.loaded[Cave.REGION_ID].mine_cache_opened and n._hint.contains("المنجم"),"sealed mine cache art/prompt missing")
	var prior_cash: int = n.trade.player[&"copper"]
	var prior_xp: int = n.progression.state.total_xp
	var prior_equipped: StringName = n.armory.state.equipped
	await frame(n,Vector2.ZERO,false,Vector2.ZERO,true)
	expect(n.armory.state.owners[Armory.MINE_AXE]==&"player" and n.stream.loaded[Cave.REGION_ID].mine_cache_opened,"ordinary E failed to claim miner axe")
	expect(n.trade.player[&"copper"]==prior_cash and n.progression.state.total_xp==prior_xp and n.armory.state.equipped==prior_equipped,"claim minted cash/XP or auto-equipped")
	var claimed: Dictionary = n._snapshot.capture(n)
	expect(not n._open_mine_cache() and n._snapshot.capture(n)==claimed,"repeat cache claim changed state")
	expect(n.world_audit().valid and n._snapshot.validate(claimed).ok,"mine reward conservation")
	if not await route(n,[Vector2(-144,336),Vector2(48,336),Vector2(184,336),Vector2(352,336),Vector2(352,400),Vector2(480,400)]): return false
	if not await wait_safe(n): return false
	if not await route(n,[Vector2(608,400),Vector2(608,304),Vector2(784,304),Vector2(816,336)]): return false
	if not await fight(n,Cave.ARCHER_ID): return false
	if not await route(n,[Vector2(880,304),Vector2(880,208),Vector2(976,208),Vector2(1008,208),Vector2(1040,352)]): return false
	# Remain in the ordinary firing range until the new archer launches.
	# An actual arrow is needed to test owner and space validation.
	var launched := false
	for i in range(120):
		for shot in n.combat.enemy_shots:
			if shot.owner==Cave.DEEP_ARCHER_ID: launched=true
		if launched: break
		await frame(n)
	if not expect(launched and live(n),"deep archer did not launch a real arrow"): return false
	var airborne: Dictionary = n._snapshot.capture(n)
	expect(n._snapshot.validate(airborne).ok,"valid new archer shot refused")
	for mode in ["surface","non-archer"]:
		var bad: Dictionary = airborne.duplicate(true)
		for shot in bad.extensions.lifecycle.enemy_shots:
			if shot.owner != Cave.DEEP_ARCHER_ID: continue
			if mode=="surface": shot.position=Cave.OUTSIDE_PORTAL
			else: shot.owner=Cave.MINE_GOBLIN_ID
		expect(not n._snapshot.validate(bad).ok,"forged new archer shot accepted: "+mode)
	if not await fight(n,Cave.DEEP_ARCHER_ID): return false
	if not await route(n,[Vector2(1120,304),Vector2(1008,208),Vector2(880,208),Vector2(880,304),Vector2(608,304),Vector2(608,400),Vector2(480,400),Vector2(480,644),Vector2(480,668)]): return false
	await frame(n,Vector2.ZERO,false,Vector2.ZERO,true)
	return expect(n.current_region==&"hollow" and not Cave.contains(n.player.position),"ordinary exit failed")

func mine_contract() -> void:
	label="mine ownership"
	var n = game()
	var canonical: Dictionary = n._snapshot.capture(n)
	expect(Cave.contains_floor(Cave.MINE_CACHE_POINT),"cache outside floor")
	expect(n.armory.state.version==5 and n.armory.state.owners[Armory.MINE_AXE]==Armory.CAVE_OWNER,"new cache not sealed")
	expect(not n._open_mine_cache() and not n.combat.equip(Armory.MINE_AXE) and n._snapshot.capture(n)==canonical,"remote access or equip allowed")
	var prior: Dictionary = canonical.duplicate(true)
	prior.extensions.armory.version=2
	prior.extensions.armory.owners.erase(Armory.MINE_AXE)
	prior.extensions.armory.owners.erase(Armory.SECRET_DAGGER)
	prior.extensions.armory.owners.erase(Armory.WIND_SPEAR)
	# Previously earned sword must remain owned and equipped on migration.
	prior.extensions.armory.owners[Armory.CAVE_BLADE]=&"player"
	prior.extensions.armory.equipped=Armory.CAVE_BLADE
	var expected: Dictionary = canonical.duplicate(true)
	expected.extensions.armory.owners[Armory.CAVE_BLADE]=&"player"
	expected.extensions.armory.equipped=Armory.CAVE_BLADE
	var unchanged: Dictionary = prior.duplicate(true)
	expect(n._snapshot.validate(prior).ok,"v2 ownership refused")
	var restored = game(prior)
	expect(restored.load_result.ok and restored._snapshot.capture(restored)==expected and prior==unchanged,"v2 migration changed old equipment or other state")
	restored.free()
	var forged: Dictionary = canonical.duplicate(true)
	forged.extensions.armory.owners.erase(Armory.MINE_AXE)
	expect(not n._snapshot.validate(forged).ok,"missing v3 cache accepted")
	forged=canonical.duplicate(true)
	forged.extensions.armory.owners[Armory.MINE_AXE]=&"unknown"
	expect(not n._snapshot.validate(forged).ok,"invalid custody accepted")
	# Lock checks use a positioned test fixture; the actual claim is tested
	# separately using the ordinary movement, combat and interaction path.
	n.stream.ensure_region(&"hollow")
	n.player.position=Cave.OUTSIDE_PORTAL
	n._interact()
	n.player.position=Cave.MINE_CACHE_POINT+Vector2(0,24)
	n._update_context()
	await physics_frame
	var locked: Dictionary = n._snapshot.capture(n)
	expect(not n._open_mine_cache() and n._snapshot.capture(n)==locked,"dormant guard allowed reward")
	n.player.position=n.SPAWN
	n.lifecycle.advance(n.clock.hours,n.player.position)
	n.player.position=Cave.MINE_CACHE_POINT+Vector2(0,24)
	n._update_context()
	await physics_frame
	locked=n._snapshot.capture(n)
	expect(not n._open_mine_cache() and n._snapshot.capture(n)==locked,"living guard allowed reward")
	n.free(); await process_frame

func run() -> void:
	await migration()
	await mine_contract()
	label="expanded-wings"
	metrics={"route":label,"frames":0,"damage_taken":0,"min_hp":8,"attacks":0,"fights":[]}
	var n = game()
	n.player.damaged.connect(func(amount: int) -> void: metrics.damage_taken += amount)
	var completed: bool = await wing_route(n)
	release_controls()
	metrics.completed=completed
	metrics.xp=n.progression.state.total_xp
	metrics.iron=n.trade.player[&"iron_ore"]
	metrics.seconds=float(metrics.frames)/60.0
	metrics.audit=n.world_audit().valid
	if completed:
		expect(metrics.xp==260 and metrics.iron==4 and metrics.audit,"wing reward/conservation mismatch")
		expect(n.armory.state.owners[Armory.MINE_AXE]==&"player","mine axe lost after exit")
		for id in WingIds:
			var t := get_threat(n,id)
			expect(t.hp==0 and not t.loot,"new enemy death/custody mismatch")
		var state: Dictionary = n._snapshot.capture(n)
		var store = Store.new(n._snapshot.validate,"user://saves/tests/07d2-"+str(Time.get_ticks_usec()))
		expect(store.write(state).ok,"wing exit save refused")
		var readback: Dictionary = store.read()
		expect(readback.ok and readback.state==state,"wing disk parity")
		if readback.ok:
			n.free(); await process_frame
			n=game(readback.state)
			expect(n.load_result.ok and n._snapshot.capture(n)==state and n.world_audit().valid,"wing resume changed state")
			expect(n.armory.mine_cache_opened() and n.armory.state.owners[Armory.MINE_AXE]==&"player","mine custody lost after resume")
	n.free()
	var proof := {"checks":checks,"errors":errors,"route":metrics,"godot":Engine.get_version_info().string,"method":"ordinary movement, AI, queued attacks and E; initial gate positioning only"}
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):
			var folder := arg.trim_prefix("--output=")
			DirAccess.make_dir_recursive_absolute(folder)
			var file := FileAccess.open(folder.path_join("wings.json"),FileAccess.WRITE)
			if file!=null: file.store_string(JSON.stringify(proof,"\t"))
	print("CARLOS_CAVE_WINGS ",JSON.stringify(proof))
	quit(0 if errors.is_empty() else 1)
