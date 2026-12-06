extends SceneTree
const Scene = preload("res://game.tscn")
const Cave = preload("res://cave_interior.gd")
const Codec = preload("res://save_codec.gd")
const Store = preload("res://save_store.gd")
const Combat = preload("res://combat.gd")
var checks := 0
var errors: Array[String] = []
var evidence := {"legacy":[],"roundtrips":[],"battle":{}}

func _initialize() -> void: call_deferred("run")
func expect(ok: bool, label: String) -> void:
	checks += 1
	if not ok and errors.size() < 40: errors.append(label)
func game(state := {}) -> Node:
	var n = Scene.instantiate()
	n.boot_mode = &"fresh" if state.is_empty() else &"resume"
	n.incoming_snapshot = state; n.persistence_enabled = false
	root.add_child(n); n.set_process(false); n.set_physics_process(false); n.clock.set_process(false)
	return n
func goblin(n: Node) -> Dictionary:
	for g in n.combat.threats:
		if g.id == Cave.GOBLIN_ID: return g
	return {}
func decoded(name: String) -> Dictionary:
	return Codec.decode(FileAccess.get_file_as_bytes("res://../engineering/evidence/godot07b1/legacy/"+name+".carlos"))
func step(n: Node, frames: int) -> void:
	for i in frames:
		n._physics_process(1.0/60.0)
		await physics_frame

func legacy_cases() -> void:
	for name in ["alive","wounded","dead-uncollected","collected","generation-one"]:
		var old := decoded(name)
		expect(old.ok,"legacy decode "+name)
		if not old.ok: continue
		var original: Dictionary = old.state.duplicate(true)
		var n = game(old.state); var g := goblin(n)
		expect(n.load_result.ok,"legacy load "+name+": "+str(n.load_result))
		if not n.load_result.ok: n.free(); continue
		expect(old.state == original,"migration wrote into source state")
		expect(g.id == original.combat.threats[4].id and g.region == Cave.REGION_ID and g.home == Cave.GOBLIN_HOME and g.position == Cave.GOBLIN_HOME,"legacy unique relocation "+name)
		expect(g.hp == original.combat.threats[4].hp and g.loot == original.combat.threats[4].loot,"health/loot changed "+name)
		var actual: Dictionary = n._snapshot.capture(n)
		var expanded: Dictionary = n._snapshot._upgrade_cave_rewards(n._snapshot._expand_cave_roster(original))
		if expanded.extensions.has(&"recovery"):
			expanded.extensions[&"recovery"] = preload("res://recovery.gd").upgrade_save(expanded.extensions[&"recovery"])
		for key in ["clock","player","trade","residents","economy","caravans","news","world","extensions"]:
			expect(actual[key] == expanded[key],"migration changed "+name+":"+key)
		for i in n.combat.threats.size():
			if i != 4: expect(actual.combat.threats[i] == original.combat.threats[i],"migration changed another monster")
		expect(not is_instance_valid(g.actor),"old surface rendered moved goblin")
		expect(n.world_audit().valid and n._snapshot.validate(actual).ok,"legacy conservation/validation")
		n.player.position = Cave.OUTSIDE_PORTAL; n._interact()
		await physics_frame
		expect(is_instance_valid(g.actor) and g.actor.hp == g.hp,"migrated actor not bound in cave")
		var xp: int = n.progression.state.total_xp
		var iron: int = n.trade.player[&"iron_ore"]
		if g.hp == 0:
			n.player.position = g.position+Vector2(0,28)
			var available: bool = g.loot
			expect(n.combat.collect_loot() == available,"migrated corpse availability")
			expect(n.trade.player[&"iron_ore"] == iron+int(available) and not n.combat.collect_loot(),"migrated loot duplicated/lost")
			expect(n.progression.state.total_xp == xp,"old corpse awarded XP again")
		var once: Dictionary = n._snapshot.capture(n)
		n.free(); await process_frame
		var resumed = game(once)
		expect(resumed.load_result.ok and resumed._snapshot.capture(resumed) == once,"migration repeated on canonical reload")
		evidence.legacy.append({"case":name,"old_hp":original.combat.threats[4].hp,"old_loot":original.combat.threats[4].loot,"generation":original.extensions.lifecycle.lives[Cave.GOBLIN_ID].generation,"xp":xp,"validated":resumed.load_result.ok})
		resumed.free()

func roundtrip(n: Node, label: String) -> Node:
	var state: Dictionary = n._snapshot.capture(n)
	var valid: Dictionary = n._snapshot.validate(state)
	expect(valid.ok,label+" validation: "+valid.error)
	if not valid.ok: return n
	var store = Store.new(n._snapshot.validate,"user://saves/tests/07b1/"+label)
	expect(store.write(state).ok,label+" disk write")
	var readback: Dictionary = store.read()
	expect(readback.ok and readback.state == state,label+" disk parity")
	if not readback.ok: return n
	n.free(); await process_frame
	var restored = game(readback.state)
	expect(restored.load_result.ok and restored._snapshot.capture(restored) == state,label+" exact resume")
	expect(restored.world_audit().valid,label+" resumed resources")
	evidence.roundtrips.append(label)
	return restored

func kill_with_sword(n: Node) -> void:
	for attempt in 10:
		var g := goblin(n)
		if g.hp == 0: break
		n.player.position = g.actor.global_position+Vector2(0,26)
		n.combat.attack(Vector2.UP)
		await step(n,27)
	expect(goblin(n).hp == 0,"sword fight did not kill")

func battle() -> void:
	var n = game()
	n.stream.ensure_region(&"hollow"); n.player.position = Cave.OUTSIDE_PORTAL; n._interact()
	await step(n,120)
	var g := goblin(n)
	expect(n.player.hp == 8 and g.hp == 7 and not g.engaged and g.position == Cave.GOBLIN_HOME,"entry not safe")
	expect(n.combat.threats.size() == 8 and n.combat.extra_threats.size() == 6,"unexpected monster roster")
	expect(is_instance_valid(g.actor._warning_overlay) and g.actor._warning_overlay.material.light_mode == CanvasItemMaterial.LIGHT_MODE_UNSHADED,"cave tell contrast material")
	n.player.position = g.position+Vector2(0,38)
	await step(n,1)
	expect(is_equal_approx(g.windup,0.44),"goblin tell duration changed")
	var aim: Vector2 = g.aim
	n = await roundtrip(n,"windup")
	g = goblin(n)
	expect(g.aim == aim and g.windup > 0 and g.actor._warn_time > 0,"saved warning lost")
	# Side-step after the locked tell; its direction may not follow the dodge.
	n.player.position = g.actor.position+Vector2(38,0)
	var hp: int = n.player.hp
	await step(n,20)
	expect(g.aim == aim,"locked tell tracked player")
	await step(n,8)
	expect(n.player.hp == hp,"side dodge was hit")
	# Stay in the next tell to prove damage remains authoritative and finite.
	n.player.position = g.actor.position+Vector2(0,38)
	for tick in 100:
		await step(n,1)
		if g.windup > 0: break
	expect(g.windup > 0,"second warning missing")
	var attack: Dictionary=n.combat.goblin_profile(g.step_clock)
	# Hold the committed attack's actual direction and range for its impact.
	n.player.position=g.actor.position+g.aim*30.0
	await step(n,ceili(attack.tell*60.0)+2)
	expect(n.player.hp == hp-attack.damage,"standing in goblin swing did not deal announced damage")
	n.player.position = g.actor.position+Vector2(0,26)
	n.combat.attack(Vector2.UP)
	expect(g.hp==7,"native sword damaged before contact")
	await step(n,5)
	expect(g.hp < 7 and g.hp > 0,"native sword did not wound")
	n = await roundtrip(n,"wounded")
	var wounded_hp: int = goblin(n).hp
	n.player.position = Cave.ORIGIN+Vector2(480,668); n._interact()
	expect(not Cave.contains(n.player.position) and not is_instance_valid(goblin(n).actor),"wounded retreat carried monster")
	n._interact()
	expect(Cave.contains(n.player.position) and goblin(n).hp == wounded_hp,"re-entry healed wounded goblin")
	await kill_with_sword(n)
	g = goblin(n)
	expect(n.progression.state.total_xp == 70 and n.progression.state.masteries[&"sword"].xp == 70,"XP/mastery incorrect after7 damage")
	n = await roundtrip(n,"dead-uncollected")
	g = goblin(n)
	n.player.position = g.position+Vector2(0,28); n._interact()
	expect(n.trade.player[&"iron_ore"] == 1 and not g.loot,"E loot transfer failed")
	n._interact()
	expect(n.trade.player[&"iron_ore"] == 1 and n.progression.state.total_xp == 70,"repeat loot/XP")
	n = await roundtrip(n,"collected")
	# Passage back toward the gate exits the existing leash; no forced reset or heal.
	n.player.position = Cave.ARRIVAL
	for tick in 14412: n._world_step(1.0/60.0,0.0)
	g = goblin(n)
	expect(g.hp == 0 and n.lifecycle.state.lives[g.id].generation == 0,"respawned near player inside cave")
	n.player.position = Cave.ORIGIN+Vector2(480,668); n._interact()
	expect(not Cave.contains(n.player.position) and not is_instance_valid(g.actor),"exit carried monster to surface")
	n._world_step(1.0/60.0,0.0)
	expect(g.hp == 7 and g.loot and n.lifecycle.state.lives[g.id].generation == 1,"due generation did not respawn offscreen")
	expect(n.progression.state.total_xp == 70 and n.trade.player[&"iron_ore"] == 1,"respawn awarded resources/XP directly")
	var created: Dictionary = n.lifecycle.state.created.duplicate()
	for tick in 10: n.lifecycle.advance(n.clock.hours,n.player.position)
	expect(n.lifecycle.state.created == created,"due tick minted duplicate source")
	n = await roundtrip(n,"generation-one")
	n._interact()
	expect(Cave.contains(n.player.position),"re-entry after respawn failed")
	await kill_with_sword(n)
	g = goblin(n); n.player.position = g.position+Vector2(0,28); n._interact(); n._interact()
	expect(n.trade.player[&"iron_ore"] == 2 and n.progression.state.total_xp == 140,"second generation reward not once-only")
	expect(n.world_audit().valid and n.world_audit().explained[&"copper"] == 624,"battle broke conservation")
	evidence.battle={"kills":2,"collected_iron":n.trade.player[&"iron_ore"],"xp":n.progression.state.total_xp,"generation":n.lifecycle.state.lives[g.id].generation,"created":n.lifecycle.state.created.duplicate(),"discarded":n.lifecycle.state.discarded.duplicate(),"audit":n.world_audit()}
	n.free()

func boundaries_and_rejection() -> void:
	var n = game()
	n.stream.ensure_region(&"hollow"); n.player.position = Cave.OUTSIDE_PORTAL
	n.combat._pending_weapon = &"sword"; n.combat._pending_time = 0.2
	n._attack_pending = true; n._attack_direction = Vector2.UP
	var shot = load("res://projectile.gd").new(); n.combat.add_child(shot)
	shot.position = n.player.position; n.combat._shots.append(shot)
	n.combat.enemy_shots.append({"owner":&"archer_ridge","generation":0,"position":Vector2(2656,850),"direction":Vector2.DOWN,"range_left":200.0,"damage":1})
	n._interact()
	expect(n.combat._shots.is_empty() and n.combat.enemy_shots.is_empty() and n.combat._pending_weapon == &"" and n.player.swing == 0 and not n._attack_pending,"portal retained pending attacks/shots")
	n.combat._pending_weapon = &"axe"; n.combat._pending_time = 0.3
	n._attack_pending = true
	n.combat.enemy_shots.append({"owner":&"archer_ridge","generation":0,"position":Cave.ARRIVAL,"direction":Vector2.DOWN,"range_left":200.0,"damage":1})
	n.player.position = Cave.ORIGIN+Vector2(480,668); n._interact()
	expect(not Cave.contains(n.player.position) and n.combat._pending_weapon == &"" and n.combat.enemy_shots.is_empty() and not n._attack_pending,"outgoing portal retained attacks")
	n._interact()
	var g := goblin(n); var hp: int = g.hp
	expect(not n.combat.damage_threat(g,g.actor,2,&"sword",Cave.OUTSIDE_PORTAL) and g.hp == hp,"cross-space damage accepted")
	n.player.position = Cave.OUTSIDE_PORTAL
	expect(not n.combat._impact(g,g.actor,n.combat.SPECIES[g.kind]) and n.player.hp == 8,"cross-space goblin impact")
	n.player.position = Cave.ARRIVAL
	var good: Dictionary = n._snapshot.capture(n)
	for mode in ["region","home","hp","clone","generation","xp","mixed-shot"]:
		var bad := good.duplicate(true)
		match mode:
			"region": bad.combat.threats[4].region = &"hollow"
			"home": bad.combat.threats[4].home += Vector2(1,0)
			"hp": bad.combat.threats[4].hp = 8
			"clone": bad.combat.threats.append(bad.combat.threats[4].duplicate(true))
			"generation": bad.extensions.lifecycle.lives[Cave.GOBLIN_ID].generation += 1
			"xp": bad.extensions.progression.total_xp += 70
			"mixed-shot": bad.combat.shots.append({"position":Cave.OUTSIDE_PORTAL,"direction":Vector2.UP,"speed":340.0,"range_left":30.0,"damage":2,"finished":false})
		expect(not n._snapshot.apply_validated(n,bad).ok and n._snapshot.capture(n) == good,"forged save mutated world: "+mode)
	n._attack_pending = true; n._attack_direction = Vector2.UP
	n._return_to_village()
	expect(n.player.position == n.SPAWN and not is_instance_valid(g.actor) and n.combat.enemy_shots.is_empty() and not n._attack_pending and n._attack_direction == Vector2.ZERO,"defeat return leaked cave combat")
	n.free()

func expired_uncollected() -> void:
	var old := decoded("dead-uncollected")
	var n = game(old.state)
	n.player.position = n.SPAWN; n.stream.ensure_region(&"oak")
	for tick in 14412: n._world_step(1.0/60.0,0.0)
	var g := goblin(n)
	expect(n.lifecycle.state.lives[g.id].generation == 1 and g.hp == 7,"uncollected corpse respawn")
	expect(n.lifecycle.state.discarded[&"iron_ore"] == 1 and n.trade.player[&"iron_ore"] == 0,"old loot not expired exactly once")
	expect(n.progression.state.total_xp == 70 and n.world_audit().valid,"expiry duplicated XP/resources")
	n.free()

func run() -> void:
	await legacy_cases(); await battle(); boundaries_and_rejection(); expired_uncollected()
	evidence.checks = checks; evidence.errors = errors; evidence.godot = Engine.get_version_info().string
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):
			var folder := arg.trim_prefix("--output="); DirAccess.make_dir_recursive_absolute(folder)
			var file := FileAccess.open(folder.path_join("combat.json"),FileAccess.WRITE)
			file.store_string(JSON.stringify(evidence,"\t"))
	print("CARLOS_CAVE_COMBAT ",JSON.stringify(evidence)); quit(0 if errors.is_empty() else 1)
