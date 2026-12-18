extends "res://verify_cave_guardian.gd"
const Guard = preload("res://player_guard.gd")
const Resources = preload("res://combat_resources.gd")
const SpearPose = preload("res://combat_pose.gd")

func release_controls() -> void:
	for action in [&"guard",&"move_left",&"move_right",&"move_up",&"move_down",&"run"]:
		if InputMap.has_action(action): Input.action_release(action)

func hold(n: Node, heading: Vector2) -> void:
	n.player.facing=heading
	Input.action_press(&"guard")
	await step(n,1)

func timing(rate: int) -> void:
	var n=game()
	n.player.position=Vector2(1000,306)
	n.clock.rate=rate
	await physics_frame; await physics_frame
	expect(not n._snapshot.capture(n).extensions.has(&"guard"),"idle changed legacy contract")
	await hold(n,Vector2.RIGHT)
	expect(n.combat.guard.active() and n.player.sword_guard_direction==Vector2.RIGHT and n.hud._guard_card.visible,"held F guard not shown x"+str(rate))
	var origin: Vector2=n.player.position
	Input.action_press(&"move_left")
	Input.action_press(&"run")
	n._attack_pending=true
	n._attack_direction=Vector2.LEFT
	n._dodge_pending=true
	await step(n,60)
	Input.action_release(&"move_left")
	Input.action_release(&"run")
	expect(absf(n.player.position.x-origin.x+n.progression.walk_speed()*Guard.MOVE_FACTOR)<0.6 and n.player.facing==Vector2.RIGHT,"guard movement factor or facing x"+str(rate))
	expect(n.combat.guard.active() and n.combat.resources.full() and not n.dodge.active() and n.combat._attack_cooldown==0.0,"held guard expired, drained, or allowed overlapping action")
	Input.action_release(&"guard")
	await step(n,1)
	expect(not n.combat.guard.active(),"released guard still active")
	await hold(n,Vector2.LEFT)
	expect(n.combat.guard.active() and n.combat.guard.state.direction==Vector2.LEFT,"immediate re-guard rejected")
	n._open_session_menu()
	expect(not n.combat.guard.active(),"menu left guard held")
	var paused: Dictionary=n._snapshot.capture(n)
	await step(n,10)
	expect(n._snapshot.capture(n)==paused,"pause changed state")
	n._resume_session()
	expect(n.world_audit().valid,"guard changed ledger")
	release_controls(); n.free(); await process_frame

func directional_and_disk() -> void:
	var n=game()
	n.player.position=Vector2(1000,306)
	await physics_frame; await physics_frame
	await hold(n,Vector2.RIGHT)
	var hp: int=n.player.hp
	var r=n.combat.resources
	expect(n.combat.receive_player_hit(1,Vector2.LEFT)==1 and n.player.hp==hp-1 and r.full(),"rear hit incorrectly blocked or charged")
	expect(n.combat.receive_player_hit(2,Vector2.RIGHT)==1 and n.player.hp==hp-2 and n.combat.guard.active() and r.state.stamina==80.0,"heavy directional mitigation/cost")
	expect(n.combat.receive_player_hit(1,Vector2.RIGHT)==0 and n.player.hp==hp-2 and n.combat.guard.active() and r.state.stamina==70.0,"second directional hit required cooldown")
	expect(n.combat.receive_player_hit(1,Vector2.RIGHT,true)==1 and n.player.hp==hp-3 and r.state.stamina==70.0,"unblockable hit incorrectly mitigated or charged")
	var saved: Dictionary=n._snapshot.capture(n)
	expect(not saved.extensions.has(&"guard") and saved.extensions.combat_resources.guard_slow==Resources.GUARD_SLOW_TIME,"held input persisted or recovery penalty missing")
	var legacy: Dictionary=saved.duplicate(true)
	legacy.extensions[&"guard"]={"version":1,"remaining":0.35,"cooldown":1.20,"direction":Vector2.RIGHT}
	legacy.extensions.combat_resources.version=1
	legacy.extensions.combat_resources.erase("guard_slow")
	expect(n._snapshot.validate(legacy).ok,"valid historical timed guard rejected")
	for variant in range(6):
		var bad: Dictionary=legacy.duplicate(true)
		match variant:
			0: bad.extensions.guard.direction=Vector2(2,0)
			1: bad.extensions.guard.remaining=0.36
			2: bad.extensions.guard.cooldown=5.0
			3: bad.extensions.guard.direction=Vector2.ZERO
			4: bad.extensions.guard.cooldown=0.1
			5: bad.extensions.guard.version=2
		expect(not n._snapshot.validate(bad).ok,"forged legacy guard accepted "+str(variant))
	release_controls()
	var old=game(legacy)
	expect(old.load_result.ok and not old.combat.guard.active() and old.combat.resources.state.stamina==70.0 and old.combat.resources.state.guard_slow==0.0,"legacy timed guard was restored or refunded")
	old.free(); await process_frame
	n=await roundtrip(n,"held-guard-resource-penalty")
	r=n.combat.resources
	expect(not n.combat.guard.active() and r.state==saved.extensions.combat_resources,"disk lost penalty or saved held input")
	await hold(n,Vector2.RIGHT)
	# Real incoming arrow, followed by the guild road-hit entry point.
	n.lifecycle.advance(n.clock.hours,n.player.position)
	var target: Vector2=n.player.global_position+Combat.AIM_OFFSET
	n.combat.enemy_shots.append({"owner":&"archer_ridge","generation":0,"position":target+Vector2(12,0),"direction":Vector2.LEFT,"range_left":230.0,"damage":1})
	hp=n.player.hp
	await step(n,2)
	expect(n.combat.enemy_shots.is_empty() and n.player.hp==hp and n.combat.guard.active() and r.state.stamina==60.0,"arrow not paid/deflected while held")
	n.guild._player_hp=hp
	n.guild._hurt_target(&"player",2,n.player.position+Vector2(30,0))
	expect(n.player.hp==hp-1 and n.guild._player_hp==n.player.hp and r.state.stamina==40.0,"guild guard impact cache/cost diverged")
	r.spend_stamina(25.0)
	hp=n.player.hp
	expect(n.combat.receive_player_hit(2,Vector2.RIGHT)==2 and n.player.hp==hp-2 and r.state.stamina==0.0 and n.combat.guard.broken and not n.combat.guard.active(),"unfunded impact did not break guard")
	await step(n,180)
	expect(not n.combat.guard.active() and r.state.stamina>10.0,"broken hold automatically re-raised without release")
	Input.action_release(&"guard"); await step(n,1)
	await hold(n,Vector2.RIGHT)
	expect(n.combat.guard.active(),"funded guard remained locked after release")
	expect(n.world_audit().valid and n._snapshot.validate(n._snapshot.capture(n)).ok,"guard affected economy or save validity")
	release_controls(); n.free(); await process_frame

func boss() -> void:
	var n=game()
	n.stream.ensure_region(&"hollow")
	n.player.position=Cave.OUTSIDE_PORTAL
	n._interact()
	await step(n,2)
	n.player.position=Cave.GUARDIAN_HOME+Vector2(36,0)
	await step(n,1)
	var threat: Dictionary=guardian(n)
	expect(threat.step_clock==1.0 and is_equal_approx(threat.windup,0.70),"guardian sweep fixture")
	await step(n,33)
	var initial: Dictionary=n._snapshot.capture(n)
	var hp: int=n.player.hp
	await step(n,11)
	expect(n.player.hp==hp-2,"standing guardian sweep baseline")
	n.free(); await process_frame
	n=game(initial)
	await physics_frame; await physics_frame
	await hold(n,Vector2.LEFT)
	await step(n,10)
	threat=guardian(n)
	expect(n.player.hp==hp-1 and n.combat.guard.active() and threat.cooldown>0.0 and n.combat.resources.state.stamina<100.0,"actual boss sweep not guarded")
	for i in range(160):
		await step(n,1)
		if threat.windup>0.0: break
	expect(threat.step_clock==2.0 and is_equal_approx(threat.windup,0.90),"slam fixture")
	await step(n,44)
	hp=n.player.hp
	await step(n,12)
	expect(n.player.hp==hp-3,"radial slam incorrectly blocked")
	expect(n._snapshot.validate(n._snapshot.capture(n)).ok and n.world_audit().valid,"boss guard corrupted save")
	release_controls(); n.free(); await process_frame

func restrictions() -> void:
	var n=game()
	n.player.position=Vector2(1000,306)
	n._toggle_atlas()
	await hold(n,Vector2.RIGHT)
	expect(not n.combat.guard.active(),"modal guard")
	release_controls(); n.atlas.close()
	n.armory.attach_legacy(&"sword")
	expect(n.combat.equip(&"bow"),"bow fixture")
	await hold(n,Vector2.RIGHT)
	expect(not n.combat.guard.active() and not n.hud._guard_card.visible,"non-sword guard")
	release_controls(); n.free(); await process_frame

func tap_hammer_brace(n: Node) -> void:
	var event:=InputEventKey.new()
	event.physical_keycode=KEY_F
	event.pressed=true
	n._unhandled_input(event)
	event.pressed=false
	n._unhandled_input(event)

func hammer_brace(rate: int) -> void:
	release_controls()
	var n=game()
	n.armory.grant_test_weapons()
	expect(n.combat.equip(&"axe"),"owned hammer brace fixture")
	n.player.position=Vector2(1000,306)
	n.player.facing=Vector2.RIGHT
	n.clock.rate=rate
	await step(n,2)
	tap_hammer_brace(n)
	await step(n,1)
	expect(n.combat.guard.bracing() and n.combat.guard.state.direction==Vector2.RIGHT,"tap commits a timed hammer brace x"+str(rate))
	expect(is_equal_approx(n.combat.resources.state.stamina,84.0) and n.combat._attack_cooldown>0.70,"brace paid once at commitment x"+str(rate))
	var pose: Dictionary=n.player.combat_pose()
	expect(pose.action==&"hammer_brace" and pose.has("support_hand") and n.hud._guard_card.visible and n.hud._guard_label.text.contains("اعتراض"),"two handed pose and same defense HUD")
	var origin: Vector2=n.player.position
	Input.action_press(&"move_left")
	await step(n,5)
	Input.action_release(&"move_left")
	expect(absf(n.player.position.x-origin.x+5.0*n.progression.walk_speed()*Guard.BRACE_MOVE_FACTOR/60.0)<0.25 and n.player.facing==Vector2.RIGHT,"brace retains facing and slows walking")
	expect(n.combat.guard.bracing() and not n.combat.can_roll_during_attack() and not n.combat.equip(&"sword"),"no overlap or equip during brace")
	var hp: int=n.player.hp
	n.lifecycle.advance(n.clock.hours,n.player.position)
	var target: Vector2=n.player.global_position+Combat.AIM_OFFSET
	n.combat.enemy_shots.append({"owner":&"archer_ridge","generation":0,"position":target+Vector2(12,0),"direction":Vector2.LEFT,"range_left":230.0,"damage":1})
	await step(n,2)
	expect(n.combat.enemy_shots.is_empty() and n.player.hp==hp-1 and n.combat.guard.bracing(),"real arrow bypasses hammer brace")
	expect(n.combat.receive_player_hit(1,Vector2.LEFT,false,true)==1 and n.combat.guard.bracing(),"rear melee bypasses brace")
	expect(n.combat.receive_player_hit(1,Vector2.RIGHT,true,true)==1 and n.combat.guard.bracing(),"radial/unblockable bypasses brace")
	var received: Array[int]=[0]
	n.player.damaged.connect(func(amount: int) -> void: received[0]+=amount)
	expect(n.combat.receive_player_hit(2,Vector2.RIGHT,false,true)==0 and n.player.hp==hp-3,"one timely frontal melee mitigation")
	expect(received[0]==0 and not n.combat.guard.active() and n.player.hit_feedback.kind==&"armor","physical contact feedback without fabricated HP loss")
	expect(n.combat.receive_player_hit(1,Vector2.RIGHT,false,true)==1 and n.player.hp==hp-4 and received[0]==1,"second contact not protected")
	expect(is_equal_approx(n.combat.resources.state.stamina,84.0),"no duplicate impact payment")
	n.combat.attack(Vector2.RIGHT)
	expect(n.combat._pending_weapon==&"" and not n.combat.begin_special(Vector2.RIGHT) and not n.combat.begin_guard(Vector2.RIGHT),"brace recovery cannot be bypassed by attacking or bracing")
	Input.action_press(&"guard")
	await step(n,60)
	expect(not n.combat.guard.active() and n.combat._attack_cooldown<=0.0,"held key never renews timed brace")
	Input.action_release(&"guard")
	await step(n,120)
	expect(n.combat.resources.full(),"brace stamina naturally recovers")
	# Real LB press/release, with right stick facing the other way.
	n._pad_focus=true
	var axis:=InputEventJoypadMotion.new()
	axis.device=0; axis.axis=JOY_AXIS_RIGHT_X; axis.axis_value=-1.0
	n._input(axis)
	var button:=InputEventJoypadButton.new()
	button.device=0; button.button_index=JOY_BUTTON_LEFT_SHOULDER; button.pressed=true
	n._input(button)
	button.pressed=false
	n._input(button)
	await step(n,1)
	expect(n.combat.guard.bracing() and n.combat.guard.state.direction.dot(Vector2.LEFT)>0.99 and n.hud.controller_mode,"LB tap commits same direction")
	await step(n,17)
	expect(not n.combat.guard.active() and n.combat._attack_cooldown>0.0,"missed brace ends on real 0.30s clock")
	expect(n.combat.receive_player_hit(1,Vector2.LEFT,false,true)==1 and n.player.hp==hp-5,"late hit remains real damage")
	await step(n,60)
	expect(n.combat._attack_cooldown<=0.0 and not n.combat.guard.active(),"recovery ends without another activation")
	expect(n.world_audit().valid and n._snapshot.validate(n._snapshot.capture(n)).ok,"hammer brace preserves world and saves")
	release_controls(); n.free(); await process_frame

func hammer_brace_disk() -> void:
	var n=game()
	n.armory.grant_test_weapons()
	expect(n.combat.equip(&"axe"),"disk brace fixture")
	n.player.position=Vector2(1000,306)
	n.player.facing=Vector2.RIGHT
	await step(n,2)
	tap_hammer_brace(n)
	await step(n,1)
	var saved: Dictionary=n._snapshot.capture(n)
	expect(n.combat.guard.bracing() and not saved.extensions.has(&"guard") and is_equal_approx(saved.extensions.combat_resources.stamina,84.0),"transient brace not persisted; paid cost remains")
	n=await roundtrip(n,"hammer-brace-cost-recovery")
	expect(not n.combat.guard.active() and is_equal_approx(n.combat._attack_cooldown,saved.combat.attack_cooldown) and n.combat.resources.state==saved.extensions.combat_resources,"load retires window without refunding recovery or stamina")
	expect(not n.combat.begin_guard(Vector2.RIGHT),"load cannot re-arm while recovering")
	await step(n,180)
	n.combat.resources.state.stamina=15.0
	tap_hammer_brace(n)
	await step(n,1)
	expect(not n.combat.guard.active() and n.combat._attack_cooldown==0.0 and n.combat.last_error==&"stamina_low" and n.combat.resources.state.stamina>=15.0,"unfunded brace rejected without cost")
	release_controls(); n.free(); await process_frame

func hammer_brace_boss() -> void:
	var n=game()
	n.armory.grant_test_weapons()
	expect(n.combat.equip(&"axe"),"hammer boss fixture")
	n.stream.ensure_region(&"hollow")
	n.player.position=Cave.OUTSIDE_PORTAL
	n._interact()
	await step(n,2)
	n.player.position=Cave.GUARDIAN_HOME+Vector2(36,0)
	await step(n,1)
	var threat: Dictionary=guardian(n)
	expect(threat.step_clock==1.0 and is_equal_approx(threat.windup,0.70),"native sweep fixture")
	await step(n,33)
	var hp: int=n.player.hp
	var enemy_hp: int=threat.hp
	n.player.facing=Vector2.LEFT
	tap_hammer_brace(n)
	await step(n,1)
	expect(n.combat.guard.bracing(),"timed brace before native impact")
	await step(n,10)
	expect(n.player.hp==hp and not n.combat.guard.active() and threat.cooldown>0.0 and threat.hp==enemy_hp,"real guardian sweep intercepted without enemy damage or stun")
	for i in range(160):
		await step(n,1)
		if threat.windup>0.0: break
	expect(threat.step_clock==2.0 and is_equal_approx(threat.windup,0.90),"native radial slam fixture")
	await step(n,44)
	n.player.facing=Vector2.LEFT
	tap_hammer_brace(n)
	await step(n,1)
	expect(n.combat.guard.bracing(),"brace before native radial impact")
	await step(n,12)
	expect(n.player.hp==hp-3,"guardian radial slam still bypasses hammer")
	expect(n.world_audit().valid and n._snapshot.validate(n._snapshot.capture(n)).ok,"boss brace preserves world and saves")
	release_controls(); n.free(); await process_frame

func spear_intercept_model() -> void:
	var g:=Guard.new()
	expect(g.begin_intercept(Vector2.RIGHT) and g.intercepting() and not g.bracing() and g.movement_factor()==0.0,"distinct planted spear stance")
	expect(not g.begin_brace(Vector2.LEFT),"timed stances cannot overlap")
	var motion:=Vector2.LEFT*2.0
	expect(Guard.intercept_contact(Vector2.RIGHT,Vector2(54,0),motion,70.0),"front advancing body inside spear tip")
	expect(not Guard.intercept_contact(Vector2.RIGHT,Vector2(56,0),motion,70.0),"no invisible extended reach")
	expect(not Guard.intercept_contact(Vector2.RIGHT,Vector2(54,0),motion,50.0),"respects equipped shorter reach")
	expect(not Guard.intercept_contact(Vector2.RIGHT,Vector2(30,15),motion,70.0),"narrow direction rejects flank")
	expect(not Guard.intercept_contact(Vector2.RIGHT,Vector2(-30,0),Vector2.RIGHT,70.0),"rear charge rejected")
	expect(not Guard.intercept_contact(Vector2.RIGHT,Vector2(30,0),Vector2.ZERO,70.0),"stationary threat rejected")
	expect(not Guard.intercept_contact(Vector2.RIGHT,Vector2(30,0),Vector2.RIGHT,70.0),"retreat rejected")
	expect(not Guard.intercept_contact(Vector2.RIGHT,Vector2(30,0),Vector2.DOWN,70.0),"sideways motion rejected")
	expect(not Guard.intercept_contact(Vector2.RIGHT,Vector2(INF,0),motion,70.0),"invalid geometry rejected")
	g.advance(0.35)
	expect(g.intercepting(),"window remains before deadline")
	g.advance(0.01)
	expect(not g.active() and not g.intercepting() and g.timed_family==&"","intercept expires and clears family")

# Pure visual samples for every facing; all motion is in the pose,
# never an extension of the actual guard collision or duration.
func spear_intercept_animation() -> void:
	for i in range(8):
		var d:=Vector2.from_angle(float(i)*TAU/8.0)
		var start:=SpearPose.spear_intercept(d,0.0)
		var plant:=SpearPose.spear_intercept(d,0.30)
		var end:=SpearPose.spear_intercept(d,1.0)
		var contact:=SpearPose.spear_intercept_contact(d,0.0)
		var rebound:=SpearPose.spear_intercept_contact(d,0.38)
		var settled:=SpearPose.spear_intercept_contact(d,1.0)
		expect((Vector2(plant.hand)-Vector2(start.hand)).dot(d)>3.9,"visible shaft forward plant "+str(i))
		expect((Vector2(rebound.hand)-Vector2(contact.hand)).dot(d)>7.9,"visible contact compression and rebound "+str(i))
		expect(Vector2(end.hand).distance_to(Vector2(settled.hand))<0.001 and Vector2(settled.body).length()<0.001,"both phases settle to carry "+str(i))
		for frame in range(21):
			var t:=float(frame)/20.0
			for pose: Dictionary in [SpearPose.spear_intercept(d,t),SpearPose.spear_intercept_contact(d,t)]:
				var shaft:=Vector2.from_angle(float(pose.weapon_angle))
				var front: Vector2=pose.hand
				var back: Vector2=pose.support_hand
				expect(front.is_finite() and back.is_finite() and Vector2(pose.body).is_finite() and Vector2(pose.scale).is_finite() and not pose.roll,"finite upright spear pose "+str(i))
				expect((front-back).distance_to(shaft*8.0)<0.001 and shaft.dot(d)>=cos(0.11),"both hands follow actual shaft within bounded flex "+str(i))

func spear_intercept_input(rate: int) -> void:
	release_controls()
	var n=game()
	n.armory.grant_test_weapons()
	expect(n.combat.equip(&"spear"),"owned spear for defense")
	n.player.position=Vector2(1000,306)
	n.player.facing=Vector2.RIGHT
	n.clock.rate=rate
	await step(n,2)
	tap_hammer_brace(n)
	await step(n,1)
	expect(n.combat.guard.intercepting() and n.combat.guard.state.direction==Vector2.RIGHT and n.hud._guard_card.visible,"F tap sets spear stance x"+str(rate))
	expect(is_equal_approx(n.combat.resources.state.stamina,88.0) and n.combat._attack_cooldown>0.65,"spear commitment cost x"+str(rate))
	var pose: Dictionary=n.player.combat_pose()
	expect(pose.action==&"spear_intercept" and pose.has("support_hand") and is_zero_approx(float(pose.weapon_angle)),"planted forward spear pose")
	var origin: Vector2=n.player.position
	Input.action_press(&"move_left")
	await step(n,5)
	Input.action_release(&"move_left")
	expect(n.player.position.distance_to(origin)<0.2 and n.player.facing==Vector2.RIGHT,"planted feet and locked aim")
	var planted: Dictionary=n.player.combat_pose()
	expect(planted.action==&"spear_intercept" and Vector2(planted.hand).distance_to(Vector2(pose.hand))>3.0 and n.combat.guard.intercepting(),"actual guard clock advances shaft animation x"+str(rate))
	expect(n.player.hit_feedback.spear_intercept_aim==Vector2.ZERO,"preparation never fabricates a contact")
	expect(not n.combat.can_roll_during_attack() and not n.combat.equip(&"axe") and not n.combat.begin_special(Vector2.RIGHT),"no overlap during intercept")
	var hp: int=n.player.hp
	expect(n.combat.receive_player_hit(1,Vector2.RIGHT,false,true)==1 and n.combat.guard.intercepting(),"spear is not ordinary melee damage reduction")
	n.lifecycle.advance(n.clock.hours,n.player.position)
	var target: Vector2=n.player.global_position+Combat.AIM_OFFSET
	n.combat.enemy_shots.append({"owner":&"archer_ridge","generation":0,"position":target+Vector2(12,0),"direction":Vector2.LEFT,"range_left":230.0,"damage":1})
	await step(n,2)
	expect(n.combat.enemy_shots.is_empty() and n.player.hp==hp-2 and n.combat.guard.intercepting(),"incoming arrow does not become an intercept")
	if rate==1:
		var saved: Dictionary=n._snapshot.capture(n)
		expect(not saved.extensions.has(&"guard"),"intercept is transient")
		n=await roundtrip(n,"spear-intercept-recovery")
		expect(not n.combat.guard.active() and n.combat.resources.state==saved.extensions.combat_resources and is_equal_approx(n.combat._attack_cooldown,saved.combat.attack_cooldown),"save retains paid stamina and recovery, not active window")
	Input.action_press(&"guard")
	await step(n,60)
	expect(not n.combat.guard.active() and n.combat._attack_cooldown<=0.0,"holding cannot rearm spear")
	Input.action_release(&"guard")
	await step(n,120)
	expect(n.combat.resources.full(),"spear cost naturally recovers")
	n._pad_focus=true
	var axis:=InputEventJoypadMotion.new()
	axis.device=0; axis.axis=JOY_AXIS_RIGHT_X; axis.axis_value=-1.0
	n._input(axis)
	var button:=InputEventJoypadButton.new()
	button.device=0; button.button_index=JOY_BUTTON_LEFT_SHOULDER; button.pressed=true
	n._input(button)
	button.pressed=false
	n._input(button)
	await step(n,1)
	expect(n.combat.guard.intercepting() and n.combat.guard.state.direction.dot(Vector2.LEFT)>0.99 and n.hud.controller_mode,"LB tap commits same planted stance")
	await step(n,21)
	expect(not n.combat.guard.active() and n.combat._attack_cooldown>0.0,"0.36s window independent of world speed")
	await step(n,60)
	expect(n.combat._attack_cooldown<=0.0 and not n.combat.guard.active() and n.world_audit().valid and n._snapshot.validate(n._snapshot.capture(n)).ok,"ordinary recovery and save contract")
	expect(n.player.combat_pose().action==&"idle" and n.player.hit_feedback.spear_intercept_aim==Vector2.ZERO,"missed intercept settles with no fabricated contact")
	release_controls(); n.free(); await process_frame

func run() -> void:
	release_controls()
	spear_intercept_model()
	spear_intercept_animation()
	for rate in [1,2,4]: await spear_intercept_input(rate)
	for rate in [1,2,4]: await timing(rate)
	await directional_and_disk()
	await boss()
	await restrictions()
	for rate in [1,2,4]: await hammer_brace(rate)
	await hammer_brace_disk()
	await hammer_brace_boss()
	release_controls()
	var proof := {"checks":checks,"errors":errors,"godot":Engine.get_version_info().string,"method":"unchanged held sword F and timed hammer brace; spear planted F/LB, pure tip/approach geometry, ordinary hit and arrow bypass, transient window and paid recovery through disk and x1/x2/x4"}
	print("CARLOS_PLAYER_GUARD ",JSON.stringify(proof))
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):
			var folder := arg.trim_prefix("--output=")
			DirAccess.make_dir_recursive_absolute(folder)
			var file := FileAccess.open(folder.path_join("guard.json"),FileAccess.WRITE)
			if file!=null: file.store_string(JSON.stringify(proof,"\t"))
	quit(0 if errors.is_empty() else 1)
