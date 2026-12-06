extends SceneTree
const Scene = preload("res://game.tscn")
const Cave = preload("res://cave_interior.gd")
const Codec = preload("res://save_codec.gd")
const Store = preload("res://save_store.gd")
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
		expect(current == n._snapshot._expand_cave_roster(n._snapshot._relocate_cave_goblin(original)),"migration changed unrelated state")
		var threat := archer(n)
		expect(threat.hp == 0 and not threat.loot and n.lifecycle.state.lives[threat.id].generation == -1,"migration created an active life")
		expect(n.progression.state.total_xp == original.extensions.progression.total_xp and n.lifecycle.state.created == original.extensions.lifecycle.created,"migration minted XP or loot")
		expect(n.world_audit().valid and n._snapshot.validate(current).ok,"migration audit/validation")
		n.lifecycle.advance(n.clock.hours,n.player.position)
		expect(threat.hp == 6 and threat.loot and n.lifecycle.state.lives[threat.id].generation == 0,"ordinary first life missing")
		expect(n.lifecycle.state.created[&"iron_ore"] == original.extensions.lifecycle.created[&"iron_ore"]+1 and n.world_audit().valid,"new source not conserved")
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
	expect(is_instance_valid(threat.actor._warning_overlay),"cave archer tell lacks contrast")
	# Fixture positions the player in the eastern chamber to exercise the
	# actual archer AI, locked warning and projectile movement.
	n.player.position = Cave.ORIGIN+Vector2(848,270)
	for tick in 60:
		await step(n,1)
		if threat.windup > 0: break
	expect(threat.windup > 0 and threat.aim.y < -0.9,"archer did not aim at player")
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
