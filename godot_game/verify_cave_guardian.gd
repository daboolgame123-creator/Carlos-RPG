extends SceneTree
const Scene = preload("res://game.tscn")
const Cave = preload("res://cave_interior.gd")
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
func guardian(n: Node) -> Dictionary:
	for threat in n.combat.extra_threats:
		if threat.id == Cave.GUARDIAN_ID: return threat
	return {}
func step(n: Node, frames: int) -> void:
	for i in frames:
		n._physics_process(1.0/60.0)
		await physics_frame
func walk(n: Node, target: Vector2) -> void:
	for i in range(480):
		var offset: Vector2 = target-n.player.position
		if offset.length() < 2.5: break
		n.player.drive(offset.normalized(),minf(n.progression.walk_speed(),offset.length()*60),1.0/60.0)
		await physics_frame
	expect(n.player.position.distance_to(target)<3.0,"physical route blocked: "+str(target))
func roundtrip(n: Node, label: String) -> Node:
	var state: Dictionary = n._snapshot.capture(n)
	var valid: Dictionary = n._snapshot.validate(state)
	expect(valid.ok,label+" save validation: "+str(valid.get("error","")))
	if not valid.ok: return n
	var store = Store.new(n._snapshot.validate,"user://saves/tests/07b5-"+label)
	var written: Dictionary = store.write(state)
	var readback: Dictionary = store.read()
	expect(written.ok and readback.ok and readback.state==state,label+" disk parity")
	if not readback.ok: return n
	n.free(); await process_frame
	var restored = game(readback.state)
	expect(restored.load_result.ok and restored._snapshot.capture(restored)==state,label+" resume parity")
	return restored

func run() -> void:
	var n = game()
	var initial: Dictionary = n._snapshot.capture(n)
	expect(Cave.contains_floor(Cave.GUARDIAN_HOME),"guardian home outside floor")
	expect(Cave.GUARDIAN_HOME.distance_to(Cave.ARRIVAL)>400.0 and Cave.GUARDIAN_HOME.distance_to(Cave.GOBLIN_HOME)>300.0,"entry or original goblin too close")
	# Exact pre-boss 07B4 contract, with all prior state unchanged.
	var prior: Dictionary = initial.duplicate(true)
	# The pre-guardian roster has the first three extras only.
	for id in [Cave.GUARDIAN_ID,Cave.MINE_GOBLIN_ID,Cave.DEEP_ARCHER_ID]:
		prior.extensions.lifecycle.lives.erase(id)
		prior.extensions.progression.encounters.erase(id)
	prior.extensions.lifecycle.extra.resize(3)
	expect(n._snapshot.validate(prior).ok,"07B4 roster rejected")
	var migrated = game(prior)
	expect(migrated.load_result.ok and migrated._snapshot.capture(migrated)==initial,"append-only boss migration mismatch")
	expect(not prior.extensions.lifecycle.lives.has(Cave.GUARDIAN_ID),"migration mutated caller")
	migrated.free(); await process_frame
	var threat := guardian(n)
	expect(threat.hp==0 and not threat.loot and n.lifecycle.state.lives[threat.id].generation==-1,"boss rewarded/activated on load")
	n.lifecycle.advance(n.clock.hours,n.player.position)
	expect(threat.hp==18 and threat.loot and n.lifecycle.state.lives[threat.id].generation==0 and n.world_audit().valid,"finite opening source invalid")
	var premature: Dictionary = n._snapshot.capture(n)
	for record in premature.extensions.lifecycle.extra:
		if record.id==Cave.GUARDIAN_ID: record.step_clock=3.0
	expect(not n._snapshot.validate(premature).ok,"full-health guardian accepted escalated mode")
	n.stream.ensure_region(&"hollow"); n.player.position = Cave.OUTSIDE_PORTAL
	n._interact(); await step(n,120)
	expect(n.player.hp==8 and not threat.engaged and is_instance_valid(threat.actor),"unsafe entry")
	expect(threat.actor._warning_overlay.material.light_mode==CanvasItemMaterial.LIGHT_MODE_UNSHADED,"boss tell unlit")
	# Physical access from the established hall to the annex, with the
	# ordinary AI paused for this geometry check.
	await walk(n,Cave.ORIGIN+Vector2(480,400))
	await walk(n,Cave.ORIGIN+Vector2(352,400))
	await walk(n,Cave.ORIGIN+Vector2(352,176))
	await walk(n,Cave.ORIGIN+Vector2(224,176))
	await walk(n,Cave.ORIGIN+Vector2(180,176))
	n.player.position = Cave.GUARDIAN_HOME+Vector2(36,0)
	await step(n,1)
	expect(threat.step_clock==1.0 and is_equal_approx(threat.windup,0.70) and threat.aim.x>0.9,"first sweep tell")
	expect(threat.actor.warning_range==54.0 and threat.actor.warning_cone==0.40,"sweep geometry")
	var aim: Vector2 = threat.aim
	var hp: int = n.player.hp
	Input.action_press(&"move_down")
	await step(n,36)
	Input.action_release(&"move_down")
	expect(threat.aim==aim,"sweep retargeted during tell")
	await step(n,8)
	expect(n.player.hp==hp and threat.cooldown>0.0,"physical dodge failed")
	var recovery_position: Vector2 = threat.position
	n.player.position = threat.position+Vector2(36,0)
	await step(n,15)
	expect(threat.position==recovery_position and threat.windup==0.0 and threat.cooldown>0.0,"recovery chased or attacked")
	for i in range(100):
		await step(n,1)
		if threat.windup>0.0: break
	expect(threat.step_clock==2.0 and is_equal_approx(threat.windup,0.90),"second slam tell")
	expect(threat.actor.warning_range==63.0 and threat.actor.warning_cone==-1.0,"slam visual geometry")
	n = await roundtrip(n,"slam-windup")
	threat = guardian(n)
	expect(threat.step_clock==2.0 and threat.actor.warning_range==63.0 and threat.actor.warning_cone==-1.0 and threat.windup>0.0,"resume lost locked slam")
	await step(n,56)
	expect(n.player.hp==hp-3,"standing within slam damage incorrect")
	# Real sword input wounds the boss; native settlement below isolates
	# permanent reward tests from human timing/balance.
	n.player.position = threat.position+Vector2(28,0)
	n.combat.attack(Vector2.LEFT)
	expect(threat.hp==18,"native sword damaged before contact")
	await step(n,5)
	expect(threat.hp==16,"native sword hit failed")
	var wounded: int = threat.hp
	n.player.position = Cave.ORIGIN+Vector2(480,668); n._interact()
	expect(not Cave.contains(n.player.position) and not is_instance_valid(threat.actor),"retreat carried boss")
	n._interact()
	await physics_frame
	expect(threat.hp==wounded and is_instance_valid(threat.actor),"retreat healed/lost boss")
	# Use ordinary authoritative damage to isolate the phase threshold,
	# not a raw HP write. Reward settlement and actual normal-input
	# adventures are tested independently.
	expect(n.combat.damage_threat(threat,threat.actor,4,&"sword") and threat.hp==12,"escalation threshold")
	n.player.position=threat.position+Vector2(0,-72)
	for i in range(180):
		await step(n,1)
		if threat.windup>0.0 and threat.step_clock==3.0: break
	expect(threat.step_clock==3.0 and is_equal_approx(threat.windup,0.90),"escalated thrust tell missing")
	expect(threat.actor.warning_range==96.0 and threat.actor.warning_cone==0.94 and threat.aim.y < -0.9,"long narrow warning geometry")
	var third_state: Dictionary = n._snapshot.capture(n)
	var third_hp: int = n.player.hp
	var third_aim: Vector2 = threat.aim
	n=await roundtrip(n,"thrust-windup")
	threat=guardian(n)
	expect(threat.step_clock==3.0 and threat.actor.warning_range==96.0 and threat.aim==third_aim,"third tell not restored")
	await step(n,56)
	expect(n.player.hp==third_hp-2 and threat.cooldown>0.0,"standing in thrust did not take two damage")
	# Replay the same stored warning using a different, real player input.
	n.free(); await process_frame
	n=game(third_state)
	threat=guardian(n)
	expect(n.load_result.ok and n._snapshot.capture(n)==third_state,"third tell branch reload")
	await physics_frame
	Input.action_press(&"move_right")
	await step(n,32)
	Input.action_release(&"move_right")
	expect(threat.aim==third_aim,"thrust tracked lateral dodge")
	await step(n,24)
	expect(n.player.hp==third_hp and threat.cooldown>0.0,"lateral thrust dodge failed")
	var thrust_recovery: Vector2 = threat.position
	await step(n,10)
	expect(threat.position==thrust_recovery and threat.cooldown>0.0,"thrust recovery chased")
	wounded=threat.hp
	n.player.position = threat.position+Vector2(28,0)
	var before_xp: int = n.progression.state.total_xp
	var before_iron: int = n.trade.player[&"iron_ore"]
	expect(n.combat.damage_threat(threat,threat.actor,wounded,&"sword") and threat.hp==0,"boss death settlement")
	expect(n.progression.state.total_xp==before_xp+180 and n.lifecycle.state.lives[threat.id].due==-1.0,"boss XP or finite deadline")
	expect(n.combat.collect_loot() and not n.combat.collect_loot() and n.trade.player[&"iron_ore"]==before_iron+1,"boss loot not once-only")
	expect(not n.combat.damage_threat(threat,threat.actor,1,&"sword") and n.progression.state.total_xp==before_xp+180,"repeat boss death rewarded XP")
	var dead: Dictionary = n._snapshot.capture(n)
	var forged: Dictionary = dead.duplicate(true)
	forged.extensions.lifecycle.lives[Cave.GUARDIAN_ID].generation = 1
	expect(not n._snapshot.validate(forged).ok,"forged second guardian life accepted")
	forged = dead.duplicate(true)
	var found_guardian := false
	for record in forged.extensions.lifecycle.extra:
		if record.id == Cave.GUARDIAN_ID:
			record.step_clock = 4.0
			found_guardian = true
			break
	expect(found_guardian,"guardian absent from forged fixture")
	expect(not n._snapshot.validate(forged).ok,"invalid guardian move accepted")
	n = await roundtrip(n,"defeated")
	threat = guardian(n)
	expect(threat.hp==0 and not threat.loot and n.lifecycle.state.lives[threat.id].generation==0,"death not retained")
	n.player.position = Cave.ORIGIN+Vector2(480,668); n._interact()
	for i in range(15000): n._world_step(1.0/60.0,0.0)
	expect(threat.hp==0 and not threat.loot and n.lifecycle.state.lives[threat.id].generation==0,"boss respawned after ordinary deadline")
	n._interact(); await physics_frame
	expect(is_instance_valid(threat.actor) and threat.actor.hp==0 and not threat.actor.loot_visible,"boss corpse lost or loot returned")
	expect(n.progression.state.total_xp==before_xp+180 and n.world_audit().valid,"repeat reward or conservation failure")
	n.free()
	var proof := {"checks":checks,"errors":errors,"godot":Engine.get_version_info().string}
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):
			var folder := arg.trim_prefix("--output=")
			DirAccess.make_dir_recursive_absolute(folder)
			var file := FileAccess.open(folder.path_join("guardian.json"),FileAccess.WRITE)
			if file != null: file.store_string(JSON.stringify(proof,"\t"))
	print("CARLOS_CAVE_GUARDIAN ",JSON.stringify(proof))
	quit(0 if errors.is_empty() else 1)
