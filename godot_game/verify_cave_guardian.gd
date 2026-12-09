extends SceneTree
const Scene = preload("res://game.tscn")
const Cave = preload("res://cave_interior.gd")
const Store = preload("res://save_store.gd")
const Combat = preload("res://combat.gd")
const Guardian=preload("res://guardian_tactics.gd")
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

func verify_cue_geometry(base: Dictionary) -> void:
	for mode: float in [Guardian.SWEEP,Guardian.SLAM,Guardian.FOLLOWUP,Guardian.LEGACY_THRUST,Guardian.CHARGE]:
		var profile:=Guardian.profile(mode,base)
		var aim:=Vector2(3,4).normalized()
		var travel:=Guardian.CHARGE_SPEED*Guardian.CHARGE_TIME if mode==Guardian.CHARGE else 0.0
		var points:=Guardian.cue_points(mode,aim,profile.reach,profile.cone,travel)
		var within:=true
		var farthest:=0.0
		for point in points:
			if mode==Guardian.CHARGE:
				within=within and point.distance_to(Guardian.cue_anchor(mode,point,aim,travel))<=Guardian.CHARGE_RADIUS+0.001
				farthest=maxf(farthest,point.dot(aim))
			else:
				within=within and point.length()<=float(profile.reach)+0.001 and point.normalized().dot(aim)>=float(profile.cone)-0.001
				farthest=maxf(farthest,point.length())
		var extent:=travel+Guardian.CHARGE_RADIUS if mode==Guardian.CHARGE else float(profile.reach)
		expect(points.size()>=12 and within and is_equal_approx(farthest,extent),"cue footprint mismatch: "+str(mode))
	var short_points:=Guardian.cue_points(Guardian.CHARGE,Vector2.RIGHT,96.0,0.94,18.0)
	var max_x:=0.0
	for point in short_points: max_x=maxf(max_x,point.x)
	expect(is_equal_approx(max_x,18.0+Guardian.CHARGE_RADIUS),"wall-truncated cue still advertises full charge")

func run() -> void:
	var base: Dictionary=Combat.SPECIES[&"guardian"]
	verify_cue_geometry(base)
	expect(Guardian.choose(Guardian.SWEEP,18,36.0)==Guardian.SLAM and Guardian.choose(Guardian.SLAM,12,72.0)==Guardian.CHARGE,"phase transition selection")
	expect(Guardian.choose(Guardian.CHARGE,12,36.0)==Guardian.FOLLOWUP and Guardian.choose(Guardian.CHARGE,12,80.0)==Guardian.SLAM,"no consecutive charge")
	var fixture: Dictionary={"step_clock":Guardian.CHARGE,"hp":12,"windup":0.0,"cooldown":0.0,"lunge":0.2,"engaged":true}
	expect(Guardian.valid(fixture,base),"valid active charge rejected")
	fixture.lunge=0.41
	expect(not Guardian.valid(fixture,base),"excess charge accepted")
	fixture.lunge=0.2; fixture.hp=18
	expect(not Guardian.valid(fixture,base),"full-health charge accepted")
	fixture.hp=12; fixture.cooldown=0.2
	expect(not Guardian.valid(fixture,base),"charge with simultaneous recovery accepted")
	fixture.cooldown=0.0; fixture.engaged=false
	expect(not Guardian.valid(fixture,base),"unengaged active charge accepted")
	var n = game()
	var initial: Dictionary = n._snapshot.capture(n)
	expect(Cave.contains_floor(Cave.GUARDIAN_HOME),"guardian home outside floor")
	expect(Cave.GUARDIAN_HOME.distance_to(Cave.ARRIVAL)>400.0 and Cave.GUARDIAN_HOME.distance_to(Cave.GOBLIN_HOME)>300.0,"entry or original goblin too close")
	# Exact pre-boss 07B4 contract, with all prior state unchanged.
	var prior: Dictionary = initial.duplicate(true)
	# The pre-guardian roster has the first three extras only.
	for record in prior.extensions.lifecycle.extra.slice(3):
		prior.extensions.lifecycle.lives.erase(record.id)
		prior.extensions.progression.encounters.erase(record.id)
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
	expect(not threat.actor.uses_ground_warning(),"boss still uses geometric floor tell")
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
	expect(threat.actor.warning_range==54.0 and threat.actor.warning_cone==0.40 and threat.actor.guardian_pose().action==&"prepare","sweep geometry/physical tell")
	expect(threat.actor.guardian_cue_active(),"sweep footprint cue missing")
	var aim: Vector2 = threat.aim
	var hp: int = n.player.hp
	Input.action_press(&"move_down")
	await step(n,36)
	Input.action_release(&"move_down")
	expect(threat.aim==aim and threat.actor.guardian_cue_active(),"sweep retargeted or lost cue during tell")
	await step(n,8)
	expect(n.player.hp==hp and threat.cooldown>0.0,"physical dodge failed")
	expect(not threat.actor.guardian_cue_active() and threat.actor.guardian_cue_points.is_empty(),"sweep warning persisted after impact")
	var recovery_position: Vector2 = threat.position
	n.player.position = threat.position+Vector2(36,0)
	await step(n,15)
	expect(threat.position==recovery_position and threat.windup==0.0 and threat.cooldown>0.0,"recovery chased or attacked")
	for i in range(100):
		await step(n,1)
		if threat.windup>0.0: break
	expect(threat.step_clock==2.0 and is_equal_approx(threat.windup,0.90),"second slam tell")
	expect(threat.actor.warning_range==63.0 and threat.actor.warning_cone==-1.0 and threat.actor.guardian_pose().action==&"prepare","slam visual geometry")
	expect(threat.actor.guardian_cue_active(),"slam footprint cue missing")
	n = await roundtrip(n,"slam-windup")
	threat = guardian(n)
	expect(threat.step_clock==2.0 and threat.actor.warning_range==63.0 and threat.actor.warning_cone==-1.0 and threat.windup>0.0,"resume lost locked slam")
	await step(n,1)
	expect(threat.actor.guardian_cue_active(),"restored slam did not rebuild derived footprint")
	await step(n,55)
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
		if threat.windup>0.0 and threat.step_clock==Guardian.CHARGE: break
	expect(threat.step_clock==Guardian.CHARGE and is_equal_approx(threat.windup,0.90),"escalated charge tell missing")
	expect(threat.actor.warning_range==96.0 and threat.actor.warning_cone==0.94 and threat.aim.y < -0.9 and threat.actor.guardian_pose().action==&"prepare","charge geometry/physical tell")
	expect(threat.actor.guardian_cue_active() and is_equal_approx(threat.actor.guardian_cue_travel,72.0),"open charge cue missing or wrong travel")
	var third_state: Dictionary = n._snapshot.capture(n)
	var third_hp: int = n.player.hp
	var third_aim: Vector2 = threat.aim
	var charge_origin: Vector2=threat.position
	# Prior 07B5 mode 3 is still a valid already-committed thrust.
	var legacy: Dictionary=third_state.duplicate(true)
	for record in legacy.extensions.lifecycle.extra:
		if record.id==Cave.GUARDIAN_ID: record.step_clock=Guardian.LEGACY_THRUST
	expect(n._snapshot.validate(legacy).ok,"historical thrust rejected")
	var old=game(legacy)
	expect(old.load_result.ok and old._snapshot.capture(old)==legacy,"historical thrust resume changed state")
	old.free(); await process_frame
	n=await roundtrip(n,"charge-windup")
	threat=guardian(n)
	expect(threat.step_clock==Guardian.CHARGE and threat.actor.warning_range==96.0 and threat.aim==third_aim,"charge tell not restored")
	await step(n,1)
	expect(threat.actor.guardian_cue_active() and is_equal_approx(threat.actor.guardian_cue_travel,72.0),"restored charge cue lost")
	await step(n,53)
	expect(not threat.actor.guardian_cue_active(),"charge cue persisted into movement")
	expect(threat.lunge>0.0 and threat.windup==0.0 and threat.position==charge_origin and threat.actor.guardian_pose().action==&"charge","charge did not start after committed tell")
	await step(n,6)
	expect(threat.position.distance_to(charge_origin)>10.0 and threat.lunge>0.0 and n.player.hp==third_hp,"charge motion/early damage")
	var moving_pose: Dictionary=threat.actor.guardian_pose()
	n=await roundtrip(n,"charge-moving")
	threat=guardian(n)
	expect(threat.actor.guardian_pose()==moving_pose and threat.aim==third_aim,"moving charge visual resume")
	await step(n,24)
	expect(n.player.hp==third_hp-2 and threat.cooldown>0.0 and threat.lunge==0.0,"standing charge contact not exactly two damage")
	var contact_hp: int=n.player.hp
	await step(n,15)
	expect(n.player.hp==contact_hp,"charge damaged twice during recovery")
	# Replay the same tell with a real lateral movement. No teleports or
	# invulnerability on the active path; the fixture only chooses start.
	n.free(); await process_frame
	n=game(third_state)
	threat=guardian(n)
	expect(n.load_result.ok and n._snapshot.capture(n)==third_state,"charge tell branch reload")
	await physics_frame
	Input.action_press(&"move_right")
	await step(n,32)
	Input.action_release(&"move_right")
	expect(threat.aim==third_aim,"charge tracked lateral dodge")
	await step(n,46)
	expect(n.player.hp==third_hp and threat.cooldown>0.0 and threat.lunge==0.0,"lateral charge dodge failed")
	var recovery: Vector2=threat.position
	var traveled: float=recovery.distance_to(charge_origin)
	expect(traveled>=60.0 and traveled<=72.5 and (recovery-charge_origin).normalized().dot(third_aim)>0.999,"charge not physical/bounded/locked")
	await step(n,16)
	expect(threat.position==recovery and threat.cooldown>0.0 and threat.actor.guardian_pose().action==&"recover","charge recovery chased or pose lost")
	print("CARLOS_GUARDIAN_CHARGE ",JSON.stringify({"distance":traveled,"standing_damage":2,"lateral_damage":third_hp-n.player.hp,"recovery":Guardian.CHARGE_RECOVERY}))
	# A wall introduced after commitment must stop the same real motion.
	n.free(); await process_frame
	n=game(third_state)
	threat=guardian(n)
	var wall:=StaticBody2D.new()
	wall.collision_layer=1; wall.collision_mask=0
	wall.position=charge_origin+third_aim*36.0
	var shape:=RectangleShape2D.new()
	shape.size=Vector2(80,6)
	var collider:=CollisionShape2D.new()
	collider.shape=shape
	wall.add_child(collider)
	n.add_child(wall)
	await physics_frame; await physics_frame
	await step(n,1)
	expect(threat.actor.guardian_cue_active() and threat.actor.guardian_cue_travel>6.0 and threat.actor.guardian_cue_travel<30.0,"wall did not clip charge preview")
	for i in range(90):
		await step(n,1)
		if threat.cooldown>0.0: break
	var stopped: Vector2=threat.position
	expect(stopped.distance_to(charge_origin)>6.0 and stopped.distance_to(charge_origin)<30.0 and threat.lunge==0.0 and threat.cooldown>0.0 and n.player.hp==third_hp,"charge went through a wall or damaged through it")
	await step(n,20)
	expect(threat.position==stopped and threat.cooldown>0.0 and threat.actor.guardian_pose().action==&"recover","wall collision skipped recovery lock")
	n.free(); await process_frame
	n=game(third_state)
	threat=guardian(n)
	n.player.position=charge_origin+Vector2(60,-72)
	await step(n,79)
	# Follow-up is chosen only after charge recovery, never an immediate
	# chained rush. Move into close range after the missed charge.
	n.player.position=threat.position+Vector2(36,0)
	for i in range(90):
		await step(n,1)
		if threat.windup>0.0: break
	expect(threat.step_clock==Guardian.FOLLOWUP and threat.windup>0.0 and threat.actor.guardian_pose().action==&"prepare","phase two follow-up missing")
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
			record.step_clock = 99.0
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
