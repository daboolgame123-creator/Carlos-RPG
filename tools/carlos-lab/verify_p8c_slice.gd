extends "res://verify_cave_playthrough.gd"
## Fresh isolated profile, ordinary movement/interaction/combat and real save.
## The separate retained canonical pair gate tests optional group response.
const Landmarks = preload("res://world/p8c_slice_landmark.gd")
const RouteArt = preload("res://world/hollow_waytrail.gd")
const TrailOrigin := Vector2(1536, 576)

func frame(n: Node, desired := Vector2.ZERO, sprint := false, aim := Vector2.ZERO, interact := false) -> void:
	# The production streamer normally polls in _process, disabled in the
	# deterministic driver. Keep that actual poll, rather than mounting or
	# teleporting just before entry to a new region.
	n.stream.update_position(n.player.position)
	if not n.stream._requested.is_empty() and int(metrics.frames) % 16 == 0: OS.delay_msec(2)
	await super.frame(n,desired,sprint,aim,interact)

func live(n: Node) -> bool:
	return n.player.hp > 0 and not n.session_menu.is_open()

func key_press(n: Node, key: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.pressed = true
	n._unhandled_input(event)
	await frame(n)

func walk_surface(n: Node, points: Array) -> bool:
	for goal: Vector2 in points:
		var reached := false
		for i in 660:
			if not live(n): break
			var offset: Vector2 = goal-n.player.position
			if offset.length() < 4.0:
				reached = n.stream.contains_loaded_point(n.player.position)
				break
			# Defend with the ordinary attack path when a native encounter
			# has entered striking range; neither choose spawns nor grant HP.
			var aim := Vector2.ZERO
			for t in n.combat.all_threats():
				if not t.engaged or t.hp <= 0 or not is_instance_valid(t.actor): continue
				var toward: Vector2 = t.actor.position-n.player.position
				if toward.length() < 34.0 and not n.combat._blocked(n.player.position, t.actor.position):
					aim = toward
					break
			await frame(n, offset, false, aim)
		if not expect(reached, "surface route to %s stopped at %s (hp %d, scenes %s)" % [goal,n.player.position,n.player.hp,n.stream.loaded.keys()]): return false
	return true

func calm(n: Node, recover := false) -> bool:
	for i in 1200:
		if not live(n): break
		if not n._player_in_combat() and (not recover or n.player.hp == n.player.max_hp): return true
		var aim := Vector2.ZERO
		for t in n.combat.all_threats():
			if not t.engaged or t.hp <= 0 or not is_instance_valid(t.actor): continue
			var toward: Vector2=t.actor.position-n.player.position
			if toward.length() < 34.0 and not n.combat._blocked(n.player.position,t.actor.position):
				aim=toward; break
		await frame(n, Vector2.ZERO, false, aim)
	return expect(false, "site did not calm at " + str(n.player.position))

func finish() -> void:
	print("P8C_SLICE ",JSON.stringify({"checks":checks,"errors":errors,"metrics":metrics,"godot":Engine.get_version_info().string}))
	quit(0 if errors.is_empty() else 1)

func fight_ruins_bear(n: Node, bear: Dictionary) -> bool:
	var hide_before: int = n.trade.player[&"hide"]
	var ticks := 0
	var tells := 0
	var warning := false
	for i in 900:
		if not live(n) or bear.hp <= 0: break
		var toward: Vector2 = bear.actor.position-n.player.position
		var gap := toward.length()
		var aim := toward if gap < 34.0 else Vector2.ZERO
		var direction := toward if gap > 27.0 else Vector2.ZERO
		if bear.windup > 0.0:
			if not warning: tells += 1
			direction = -toward
			aim = Vector2.ZERO
		warning = bear.windup > 0.0
		await frame(n,direction,false,aim)
		ticks += 1
	if not expect(live(n) and bear.hp==0 and tells>0,"won original solo site with warnings"): return false
	for i in 240:
		if n.combat.has_loot_nearby() and not n.combat.sword_focus_active(): break
		await frame(n,bear.position-n.player.position if not n.combat.has_loot_nearby() else Vector2.ZERO)
	await key_press(n,KEY_E)
	metrics.ruins_bear={"ticks":ticks,"tells":tells,"xp":n.progression.state.total_xp}
	return expect(not bear.loot and n.trade.player[&"hide"]==hide_before+1,"ordinary E yielded one bear hide")

func surface(n: Node) -> bool:
	if not await walk_surface(n,[Vector2(495,306),Vector2(715,302),Vector2(994,312),Vector2(1216,302),Vector2(1472,306),
		Vector2(1536,306),Vector2(1600,306),Vector2(1732,300),Vector2(1876,305),Vector2(2036,306),
		Vector2(2036,375)]): return false
	var bear := get_threat(n,&"bear_ruins")
	if not expect(is_instance_valid(bear.actor) and bear.home == Vector2(2036,424),"ruins uses the original native bear"): return false
	if not await fight_ruins_bear(n,bear): return false
	if not await walk_surface(n,[Vector2(2036,430),Landmarks.RUINS.position]): return false
	if not await calm(n): return false
	expect(Landmarks.RUINS_ID not in n.discovered and Landmarks.POOL_ID not in n.discovered,"proximity is not secret discovery")
	expect(n._hint.contains(Landmarks.RUINS.name),"ruins interaction gives visible Arabic hint")
	await key_press(n,KEY_E)
	expect(Landmarks.RUINS_ID in n.discovered and Landmarks.POOL_ID not in n.discovered,"ordinary E revealed only the ruins clue")
	if not await walk_surface(n,[Vector2(2036,576),Vector2(2036,684),Vector2(1990,740),
		Vector2(1865,753),Vector2(1775,823)]): return false
	var shortcut: Array = []
	for center: Vector2 in RouteArt.CENTERLINE: shortcut.append(TrailOrigin+center)
	if not await walk_surface(n,shortcut): return false
	metrics.shortcut_landed = [n.player.position.x,n.player.position.y]
	if not await walk_surface(n,[Vector2(1945,922),Vector2(2030,893),Vector2(2074,808),
		Vector2(2150,876),Vector2(2312,908),Landmarks.POOL.position]): return false
	if not await calm(n,true): return false
	expect(not n.combat.arcana_enabled,"non-mage reached the water without developer grants")
	expect(n._hint.contains(Landmarks.POOL.name),"pool has its own discoverable Arabic prompt")
	var before: Dictionary = n._snapshot.capture(n)
	await key_press(n,KEY_E)
	expect(n.combat.arcana_enabled and n.combat.enhancements.equipped == [&"ember"],"natural spell and enhancement unlock")
	expect(n.adventure_bag.state.finds.get(&"river_votive",0)==1 and Landmarks.POOL_ID in n.discovered,"quiet place yielded exactly one keepsake")
	expect(n.progression.state==before.extensions.progression and n.trade.player==before.trade.player,"quiet reward emits no combat XP/material payout")
	await key_press(n,KEY_E)
	expect(n.adventure_bag.state.finds.get(&"river_votive",0)==1,"same-session duplicate pickup refused")
	var good: Dictionary = n._snapshot.capture(n)
	expect(n._snapshot.validate(good).ok,"new snapshot valid")
	var fake := good.duplicate(true)
	fake.world.discovered.erase(Landmarks.POOL_ID)
	expect(n._snapshot.validate(fake).get("error","")=="SNAPSHOT_RIVER_DISCOVERY_INVALID","unlinked item refused")
	fake = good.duplicate(true)
	fake.extensions.adventure_bag.finds.erase(&"river_votive")
	expect(n._snapshot.validate(fake).get("error","")=="SNAPSHOT_RIVER_DISCOVERY_INVALID","unlinked discovery refused")
	fake = good.duplicate(true)
	fake.extensions.adventure_bag.finds[&"river_votive"]=2
	expect(not n._snapshot.validate(fake).ok,"stacking unique reward in snapshot refused")
	for row: Dictionary in n._journal_rows()[3]:
		if row.name == Landmarks.POOL.name: metrics.quiet_in_journal = true
	expect(metrics.get("quiet_in_journal",false),"native journal exposes the visited quiet place")
	return true

func cave(n: Node) -> bool:
	if not await walk_surface(n,[Vector2(2312,908),Vector2(2466,882),Cave.OUTSIDE_PORTAL]): return false
	await key_press(n, KEY_E)
	if not expect(Cave.contains(n.player.position),"real E entered cave from surface"): return false
	await frame(n)
	if not await route(n,[Vector2(480,400),Vector2(480,366)]): return false
	if not await fight(n,Cave.GOBLIN_ID): return false
	if not await route(n,[Vector2(480,400),Vector2(608,400),Vector2(608,304),Vector2(784,304),Vector2(816,336)]): return false
	if not await fight(n,Cave.ARCHER_ID): return false
	if not await route(n,[Vector2(880,304),Vector2(880,248)]): return false
	await key_press(n,KEY_E)
	if not expect(n.armory.state.owners[Armory.CAVE_BLADE]==&"player","equipped-grade weapon acquired from ordinary cave chest"): return false
	if not await wait_safe(n): return false
	expect(n.combat.equip(Armory.CAVE_BLADE),"earned cave weapon equips without F8")
	if not await route(n,[Vector2(880,304),Vector2(808,304),Vector2(608,304),Vector2(480,400),Vector2(352,400),Vector2(352,350)]): return false
	if not await wait_safe(n): return false
	if not await route(n,[Vector2(352,176),Vector2(248,176)]): return false
	if not await fight(n,Cave.GUARDIAN_ID): return false
	expect(n.journey.state.kills[Cave.GUARDIAN_ID].amount > 0 and not n.journey.state.sources.has(&"guardian"), "guardian souls belong to the defeated life, not corpse interaction")
	if not await route(n,[Vector2(208,184),Vector2(352,176),Vector2(352,400),Vector2(480,400),Vector2(480,644),Vector2(480,668)]): return false
	await key_press(n,KEY_E)
	return expect(not Cave.contains(n.player.position) and n.current_region==&"hollow","returned to the same surface through ordinary input")

func run() -> void:
	label="P8C"
	if DirAccess.dir_exists_absolute(ProjectSettings.globalize_path("user://saves")):
		expect(false,"fresh isolated Godot user root required")
		finish()
		return
	metrics={"frames":0,"damage_taken":0,"min_hp":8,"attacks":0,"fights":[]}
	var n = Scene.instantiate()
	n.boot_mode = &"fresh"
	n.character_id = "91111111111111111111111111111111"
	n.test_persistence_override = true
	n.persistence_enabled = true
	root.add_child(n)
	n.set_process(false); n.set_physics_process(false); n.clock.set_process(false)
	n.player.damaged.connect(func(amount: int) -> void: metrics.damage_taken += amount)
	n.combat.player_attacked.connect(func() -> void: metrics.attacks += 1)
	var ok := await surface(n)
	if ok:
		release_controls()
		var saved: Dictionary=n.save_now()
		var disk: Dictionary=n._save_store.read()
		expect(saved.ok and disk.ok and disk.get("state",{}) == n._snapshot.capture(n),"isolated profile disk parity")
		if saved.ok and disk.ok:
			var restored = n._replace_session(&"resume", disk.state, "اختبار", n.character_id)
			if expect(is_instance_valid(restored),"same profile resumed"):
				n=restored
				n.set_process(false); n.set_physics_process(false); n.clock.set_process(false)
				n.player.damaged.connect(func(amount: int) -> void: metrics.damage_taken += amount)
				n.combat.player_attacked.connect(func() -> void: metrics.attacks += 1)
				await physics_frame
				expect(n._snapshot.capture(n)==disk.state,"exact world restored from disk")
				await key_press(n,KEY_E)
				expect(n.adventure_bag.state.finds.get(&"river_votive",0)==1 and n.combat.arcana_enabled,"reload does not reissue reward")
		ok = await cave(n)
	expect(ok and n.world_audit().valid,"full native surface and Guardian adventure conserved accounting")
	release_controls()
	n.queue_free()
	await process_frame
	finish()
