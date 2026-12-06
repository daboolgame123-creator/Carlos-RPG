extends SceneTree
const Scene = preload("res://game.tscn")
const Cave = preload("res://cave_interior.gd")
const Codec = preload("res://save_codec.gd")
const Store = preload("res://save_store.gd")
const Combat = preload("res://combat.gd")
var checks := 0
var errors: Array[String] = []
func _initialize() -> void: call_deferred("run")
func expect(ok: bool, label: String) -> void:
	checks += 1
	if not ok: errors.append(label)
func game(state := {}) -> Node:
	var n = Scene.instantiate()
	n.boot_mode = &"fresh" if state.is_empty() else &"resume"
	n.incoming_snapshot = state; n.persistence_enabled = false
	root.add_child(n); n.set_process(false); n.set_physics_process(false); n.clock.set_process(false)
	return n
func archer(n: Node) -> Dictionary:
	for threat in n.combat.extra_threats:
		if threat.id == Cave.ARCHER_ID: return threat
	return {}
func step(n: Node, frames: int) -> void:
	for i in frames:
		n._physics_process(1.0/60.0)
		await physics_frame
func diff(a: Variant, b: Variant, path := "") -> String:
	if a is Dictionary and b is Dictionary:
		if a.size() != b.size(): return path + "/size"
		for key in a:
			if not b.has(key): return path + "/missing:" + str(key)
			if a[key] != b[key]: return diff(a[key],b[key],path+"/"+str(key))
	elif a is Array and b is Array:
		if a.size() != b.size(): return path + "/size"
		for i in a.size():
			if a[i] != b[i]: return diff(a[i],b[i],path+"/"+str(i))
	return "" if a == b else "%s [%s => %s]" % [path,str(a),str(b)]

func migration() -> void:
	var old := Codec.decode(FileAccess.get_file_as_bytes("res://../engineering/evidence/godot07b1/legacy/alive.carlos"))
	expect(old.ok,"authentic legacy decode")
	if not old.ok: return
	var original: Dictionary = old.state.duplicate(true)
	var n = game(old.state)
	expect(n.load_result.ok,"legacy apply")
	if n.load_result.ok:
		var current: Dictionary = n._snapshot.capture(n)
		expect(old.state == original,"migration mutated input")
		var expected: Dictionary = n._snapshot._upgrade_cave_rewards(n._snapshot._expand_cave_roster(n._snapshot._relocate_cave_goblin(original)))
		if expected.extensions.has(&"recovery"):
			expected.extensions[&"recovery"] = preload("res://recovery.gd").upgrade_save(expected.extensions[&"recovery"])
		# The old surface fixture includes a pose for the relocated goblin.
		# Its actor is now in an unloaded region, so only that derived view is absent.
		expect(not is_instance_valid(n.combat.threats[4].actor),"legacy goblin still rendered on surface")
		expected.combat.threats[4].pose = {}
		expect(current == expected,"migration changed unrelated state: "+diff(expected,current))
		var threat := archer(n)
		expect(threat.hp == 0 and not threat.loot and n.lifecycle.state.lives[threat.id].generation == -1,"migration created an active life")
		expect(n.progression.state.total_xp == original.extensions.progression.total_xp and n.lifecycle.state.created == original.extensions.lifecycle.created,"migration minted XP or loot")
		expect(n.world_audit().valid and n._snapshot.validate(current).ok,"migration audit/validation")
		n.lifecycle.advance(n.clock.hours,n.player.position)
		expect(threat.hp == 6 and threat.loot and n.lifecycle.state.lives[threat.id].generation == 0,"ordinary first life missing")
		# The same normal tick can activate older dormant surface enemies.
		# Derive all created sources from generation transitions, never assume
		# the archer is the only eligible life in this authentic fixture.
		var expected_created: Dictionary = current.extensions.lifecycle.created.duplicate(true)
		for other in n.combat.all_threats():
			var delta: int = n.lifecycle.state.lives[other.id].generation-current.extensions.lifecycle.lives[other.id].generation
			expect(delta in [0,1],"unexpected generation transition: "+str(other.id))
			var item: StringName = Combat.SPECIES[other.kind].loot
			expected_created[item] += delta
		expect(n.lifecycle.state.created == expected_created and n.world_audit().valid,"new sources not conserved: "+diff(expected_created,n.lifecycle.state.created))
		var once: Dictionary = n.lifecycle.state.created.duplicate(true)
		n.lifecycle.advance(n.clock.hours,n.player.position)
		expect(n.lifecycle.state.created == once and n.world_audit().valid,"same-hour activation duplicated a source")
	n.free(); await process_frame
func run() -> void:
	await migration()
	var n = game()
	expect(Cave.contains_floor(Cave.ARCHER_HOME),"archer home not floor")
	expect(Cave.ARRIVAL.distance_to(Cave.ARCHER_HOME) > 400.0,"entry too close to archer")
	n.lifecycle.advance(n.clock.hours,n.player.position)
	var threat := archer(n)
	expect(threat.hp == 6 and threat.loot and not is_instance_valid(threat.actor),"offscreen generation failed")
	n.stream.ensure_region(&"hollow"); n.player.position = Cave.OUTSIDE_PORTAL
	n._interact()
	await step(n,120)
	expect(n.player.hp == 8 and not threat.engaged and is_instance_valid(threat.actor),"entry not safe")
	expect(is_instance_valid(threat.actor._warning_overlay) and threat.actor.physical_archer and not threat.actor.uses_ground_warning(),"cave archer did not use the physical bow tell")
	# Fixture positions the player in the eastern chamber to exercise the
	# actual archer AI, locked warning and projectile movement.
	n.player.position = Cave.ORIGIN+Vector2(848,270)
	for tick in 60:
		await step(n,1)
		if threat.windup > 0: break
	expect(threat.windup > 0 and threat.aim.y < -0.9 and threat.actor.archer_pose().action==&"archer_draw","archer did not aim/draw at player")
	var aim: Vector2 = threat.aim
	var hp: int = n.player.hp
	for tick in 45:
		await step(n,1)
		if not n.combat.enemy_shots.is_empty(): break
	expect(not n.combat.enemy_shots.is_empty(),"archer did not release projectile")
	if not n.combat.enemy_shots.is_empty():
		var shot: Dictionary = n.combat.enemy_shots[0]
		expect(shot.owner == Cave.ARCHER_ID and shot.direction == aim and Cave.contains(shot.position),"wrong projectile owner/space/aim")
		var airborne: Dictionary = n._snapshot.capture(n)
		expect(n._snapshot.validate(airborne).ok,"valid airborne arrow rejected")
		var forged: Dictionary = airborne.duplicate(true)
		forged.extensions.lifecycle.enemy_shots[0].position = Cave.OUTSIDE_PORTAL
		expect(not n._snapshot.validate(forged).ok,"cross-space archer shot accepted")
		forged = airborne.duplicate(true)
		forged.extensions.lifecycle.enemy_shots[0].owner = &"archer_ridge"
		expect(not n._snapshot.validate(forged).ok,"surface archer impersonated cave projectile")
		var store = Store.new(n._snapshot.validate,"user://saves/tests/07b3-airborne")
		var written: Dictionary = store.write(airborne)
		var readback: Dictionary = store.read()
		expect(written.ok and readback.ok and readback.state == airborne,"airborne disk parity")
		if readback.ok:
			n.free(); await process_frame
			n = game(readback.state); threat = archer(n)
			expect(n.load_result.ok and n._snapshot.capture(n)==airborne,"airborne resume parity")
	n.player.position = Cave.ORIGIN+Vector2(880,270)
	await step(n,40)
	expect(n.player.hp == hp,"side-step was hit by locked arrow")
	# Leave during the next tell or projectile; no attack may cross the gate.
	n.player.position = Cave.ORIGIN+Vector2(480,668)
	n._interact()
	expect(not Cave.contains(n.player.position) and n.combat.enemy_shots.is_empty() and not is_instance_valid(threat.actor),"retreat leaked combat")
	n._interact()
	await step(n,2)
	expect(Cave.contains(n.player.position) and threat.hp == 6,"return reset or lost archer")
	# Native damage settlement and resource transfer, isolated from the timing
	# of the actual AI check above.
	n.player.position = threat.position+Vector2(0,-24)
	var before_xp: int = n.progression.state.total_xp
	var before_iron: int = n.trade.player[&"iron_ore"]
	expect(n.combat.damage_threat(threat,threat.actor,6,&"sword"),"damage did not settle")
	expect(threat.hp == 0 and n.progression.state.total_xp == before_xp+60,"archer kill XP")
	expect(n.combat.collect_loot() and not n.combat.collect_loot(),"archer loot repeated/lost")
	expect(n.trade.player[&"iron_ore"] == before_iron+1 and n.world_audit().valid,"archer loot conservation")
	var saved: Dictionary = n._snapshot.capture(n)
	expect(n._snapshot.validate(saved).ok,"archer death save invalid")
	n.free(); await process_frame
	var restored = game(saved)
	expect(restored.load_result.ok and restored._snapshot.capture(restored)==saved,"archer death resume changed state")
	expect(archer(restored).hp==0 and not archer(restored).loot,"archer resurrected or loot reappeared")
	restored.free()
	var proof := {"checks":checks,"errors":errors,"godot":Engine.get_version_info().string}
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):
			var directory := arg.trim_prefix("--output=")
			DirAccess.make_dir_recursive_absolute(directory)
			var file := FileAccess.open(directory.path_join("archer.json"),FileAccess.WRITE)
			if file != null: file.store_string(JSON.stringify(proof,"\t"))
	print("CARLOS_CAVE_ARCHER ",JSON.stringify(proof))
	quit(0 if errors.is_empty() else 1)
