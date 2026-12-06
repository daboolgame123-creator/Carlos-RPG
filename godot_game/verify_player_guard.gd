extends "res://verify_cave_guardian.gd"
const Guard = preload("res://player_guard.gd")
const Resources = preload("res://combat_resources.gd")

func release_controls() -> void:
	for action in [&"guard",&"move_left",&"move_right",&"move_up",&"move_down",&"run"]:
		Input.action_release(action)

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

func run() -> void:
	release_controls()
	for rate in [1,2,4]: await timing(rate)
	await directional_and_disk()
	await boss()
	await restrictions()
	release_controls()
	var proof := {"checks":checks,"errors":errors,"godot":Engine.get_version_info().string,"method":"held F, no cooldown, movement, directional melee/arrow/road/boss damage, resource penalty and historical migration"}
	print("CARLOS_PLAYER_GUARD ",JSON.stringify(proof))
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):
			var folder := arg.trim_prefix("--output=")
			DirAccess.make_dir_recursive_absolute(folder)
			var file := FileAccess.open(folder.path_join("guard.json"),FileAccess.WRITE)
			if file!=null: file.store_string(JSON.stringify(proof,"\t"))
	quit(0 if errors.is_empty() else 1)
