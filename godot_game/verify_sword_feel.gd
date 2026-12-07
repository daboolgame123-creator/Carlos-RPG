extends "res://verify_cave_guardian.gd"
const Combo=preload("res://sword_combo.gd")
const Audio=preload("res://combat_audio.gd")
const Hit=preload("res://hit_feedback.gd")
var observations: Array[Dictionary]=[]

func press(n: Node,code: int) -> void:
	var key:=InputEventKey.new()
	key.physical_keycode=code; key.pressed=true
	n._unhandled_input(key)

func model() -> void:
	for move in [1,2,3]:
		var contact: float=Combo.MOVES[move-1].contact
		expect(Combo.movement_factor(move,0.0)==Combo.MOVES[move-1].speed,"start movement preserved")
		expect(is_equal_approx(Combo.movement_factor(move,contact),Combo.MOVES[move-1].speed),"contact movement")
		expect(is_equal_approx(Combo.movement_factor(move,contact+0.30),1.0),"recovery freedom")
		for direction in [Vector2.RIGHT,Vector2.LEFT,Vector2.UP,Vector2.DOWN]:
			var load:=Combo.sample_pose(move,direction,contact*0.5)
			var impact:=Combo.sample_pose(move,direction,contact)
			expect(load.body.dot(direction)<0.0 and impact.body.dot(direction)>0.0,"visible weight shift")
			expect(Vector2.from_angle(impact.weapon_angle).dot(direction)>0.999,"same contact aim")
	expect(Combo.movement_factor(4,0.99)==0.42,"focused move unchanged")
	var normal:=Audio.make_sample(Audio.SWORD_EDGE)
	var heavy:=Audio.make_sample(Audio.SWORD_FINISH)
	expect(normal.data!=heavy.data and normal.data!=Audio.make_sample(Hit.NORMAL).data and heavy.data!=Audio.make_sample(Hit.HEAVY).data,"distinct sword samples")
	expect(normal.data==Audio.make_sample(Audio.SWORD_EDGE).data,"deterministic edge audio")

func motion(rate: int) -> void:
	var n=game()
	n.player.position=Vector2(1000,306)
	n.clock.rate=rate
	await step(n,2)
	var origin: Vector2=n.player.position
	Input.action_press(&"move_right"); Input.action_press(&"run")
	press(n,KEY_SPACE); await step(n,5)
	var contact_position: Vector2=n.player.position
	expect(is_equal_approx(n.combat.resources.state.stamina,92.0),"normal cost once")
	expect(n.combat.sword_combo.state.move==1 and not n.player.sword_contact_visible(),"empty swing must not hold")
	expect(absf(contact_position.x-origin.x-5.0*108.0*0.78/60.0)<0.15,"precontact motion unchanged")
	await step(n,7)
	var recovery_position: Vector2=n.player.position
	Input.action_release(&"move_right"); Input.action_release(&"run")
	expect(recovery_position.x-contact_position.x>7.0*108.0*0.78/60.0+0.5 and not n.player.running,"recovery movement freer without sprint")
	expect(is_equal_approx(n.combat.resources.state.stamina,92.0),"no sprint charge")
	expect(n.combat.sword_combo.state.elapsed>=0.19 and n.combat.sword_combo.state.elapsed<=0.21,"action clock independent of world rate")
	observations.append({"rate":rate,"early_movement":contact_position.x-origin.x,"recovery_movement":recovery_position.x-contact_position.x})
	n.free(); await process_frame

func contact() -> void:
	var n=game()
	n.stream.ensure_region(&"hollow")
	n.player.position=Cave.OUTSIDE_PORTAL
	n._interact(); await step(n,2)
	var goblin: Dictionary=n.combat.threats[4]
	expect(is_instance_valid(goblin.actor),"goblin active")
	if not is_instance_valid(goblin.actor): n.free(); return
	# Stationary fixture isolates presentation from AI; real active goblin
	# and contact geometry are used. The separate preview uses live AI.
	n.combat.road_claims[goblin.id]=1
	n.player.position=goblin.actor.position-Vector2(30,0)
	n.player.facing=Vector2.RIGHT
	n._update_context()
	await physics_frame; await physics_frame
	var target: Vector2=goblin.actor.position
	var hp: int=goblin.hp
	var events: int=n.combat.hit_audio.events
	n.combat.attack(Vector2.RIGHT)
	n.combat.tick(0.05)
	expect(goblin.hp==hp and not n.player.sword_contact_visible() and n.combat.hit_audio.events==events,"windup produced contact")
	n.combat.tick(0.04)
	expect(goblin.hp==hp-2 and n.player.sword_contact_visible(),"actual contact hold")
	expect(goblin.actor.hit_feedback.sword_reaction and goblin.actor.render_goblin_pose().angle>goblin.actor.goblin_pose().angle,"goblin body lean")
	expect(n.combat.hit_audio.events==events+1 and n.combat.hit_audio.last_sample==Audio.SWORD_EDGE,"one layered contact cue")
	var contact_pose: Dictionary=n.player.render_combat_pose()
	var elapsed: float=n.combat.sword_combo.state.elapsed
	var old_progress: float=n.player.sword_visual_progress()
	n.combat.tick(1.0/60.0)
	expect(n.player.render_combat_pose()==contact_pose and n.player.sword_visual_progress()==old_progress,"visual pose did not hold")
	expect(n.combat.sword_combo.state.elapsed>elapsed and goblin.hp==hp-2 and goblin.actor.position==target and Engine.time_scale==1.0,"hold changed gameplay clock or collision")
	var saved: Dictionary=n._snapshot.capture(n)
	expect(n._snapshot.validate(saved).ok,"contact save invalid")
	n=await roundtrip(n,"feel-01a-contact")
	goblin=n.combat.threats[4]
	n.combat.road_claims[goblin.id]=1
	expect(n._snapshot.capture(n)==saved and not n.player.sword_contact_visible(),"transient presentation entered saved state")
	for i in 20: n.combat.tick(1.0/60.0)
	expect(goblin.hp==hp-2 and not n.combat.sword_combo.active() and n.combat.resources.state.stamina==92.0,"restore replayed damage/cost")
	n.combat.attack(Vector2.LEFT); n.combat.tick(0.10)
	expect(not n.player.sword_contact_visible() and goblin.hp==hp-2,"miss created impact")
	n.combat._clear_attacks()
	expect(not n.player.sword_contact_visible() and n.world_audit().valid,"clear or ledger failure")
	observations.append({"confirmed_damage":hp-goblin.hp,"normal_hold_seconds":2.0/60.0,"engine_time_scale":Engine.time_scale,"save_exact":true})
	n.free(); await process_frame

func run() -> void:
	model()
	for rate in [1,2,4]: await motion(rate)
	await contact()
	var proof: Dictionary={"checks":checks,"errors":errors,"observations":observations,"method":"normal sword pilot; true contact, movement, audio identity, visual hold vs authority, goblin reaction and disk restore; human feel acceptance pending","godot":Engine.get_version_info().string}
	print("CARLOS_SWORD_FEEL ",JSON.stringify(proof))
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):
			var folder:=arg.trim_prefix("--output=")
			DirAccess.make_dir_recursive_absolute(folder)
			var file:=FileAccess.open(folder.path_join("sword-feel.json"),FileAccess.WRITE)
			if file!=null: file.store_string(JSON.stringify(proof,"\t"))
	quit(0 if errors.is_empty() else 1)
