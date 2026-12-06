extends "res://verify_cave_guardian.gd"
const Guard = preload("res://player_guard.gd")

func release_movement() -> void:
	for action in [&"move_left",&"move_right",&"move_up",&"move_down",&"run"]:
		Input.action_release(action)

func press(n: Node, keycode := KEY_F) -> void:
	var key := InputEventKey.new()
	key.physical_keycode=keycode
	key.pressed=true
	n._unhandled_input(key)

func direction_guard(n: Node, direction: Vector2) -> void:
	release_movement()
	if direction.x<0.0: Input.action_press(&"move_left")
	if direction.x>0.0: Input.action_press(&"move_right")
	if direction.y<0.0: Input.action_press(&"move_up")
	if direction.y>0.0: Input.action_press(&"move_down")
	press(n)
	await step(n,1)
	release_movement()

func timing(rate: int) -> void:
	var n=game()
	n.player.position=Vector2(1000,306)
	n.clock.rate=rate
	await physics_frame; await physics_frame
	expect(not n._snapshot.capture(n).extensions.has(&"guard"),"idle changed legacy contract")
	var origin: Vector2=n.player.position
	await direction_guard(n,Vector2.RIGHT)
	expect(n.combat.guard.active() and n.player.sword_guard_direction==Vector2.RIGHT and n.hud._guard_card.visible,"F guard not shown x"+str(rate))
	Input.action_press(&"move_left")
	n._attack_pending=true
	n._attack_direction=Vector2.LEFT
	press(n,KEY_V)
	await step(n,20)
	release_movement()
	expect(n.player.position==origin and n.player.facing==Vector2.RIGHT,"guard moved or turned x"+str(rate))
	expect(not n.dodge.active() and n.combat._attack_cooldown==0.0 and n.combat._pending_weapon==&"","simultaneous actions")
	expect(not n.combat.guard.active() and absf(n.combat.guard.state.cooldown-0.85)<0.00001,"window or real cooldown x"+str(rate))
	press(n)
	await step(n,1)
	expect(not n.combat.guard.active(),"repeat bypassed cooldown")
	n._open_session_menu()
	var paused: Dictionary=n._snapshot.capture(n)
	await step(n,10)
	expect(n._snapshot.capture(n)==paused,"pause advanced guard")
	n._resume_session()
	await step(n,50)
	expect(n.combat.guard.state==Guard.idle() and not n._snapshot.capture(n).extensions.has(&"guard") and n.hud._guard_bar.value==1.0,"cooldown not canonical")
	expect(n.world_audit().valid,"guard changed economic ledger")
	n.free(); await process_frame

func directional_and_disk() -> void:
	var n=game()
	n.player.position=Vector2(1000,306)
	await physics_frame; await physics_frame
	await direction_guard(n,Vector2.RIGHT)
	var active: Dictionary=n._snapshot.capture(n)
	expect(n._snapshot.validate(active).ok,"active snapshot rejected")
	for variant in range(7):
		var bad: Dictionary=active.duplicate(true)
		match variant:
			0: bad.extensions.guard.direction=Vector2(2,0)
			1: bad.extensions.guard.remaining=0.36
			2: bad.extensions.guard.cooldown=5.0
			3: bad.extensions.guard.direction=Vector2.ZERO
			4: bad.extensions.guard.cooldown=0.1
			5: bad.extensions.guard.version=2
			6: bad.extensions.dodge={"version":1,"remaining":0.2,"cooldown":0.9,"direction":Vector2.RIGHT}
		expect(not n._snapshot.validate(bad).ok,"forged guard accepted "+str(variant))
	n=await roundtrip(n,"active-guard")
	expect(n.combat.guard.active() and n.player.sword_guard_direction==Vector2.RIGHT,"resume lost direction")
	var hp: int=n.player.hp
	expect(n.combat.receive_player_hit(1,Vector2.LEFT)==1 and n.player.hp==hp-1 and n.combat.guard.active(),"rear incorrectly blocked")
	expect(n.combat.receive_player_hit(2,Vector2.RIGHT)==1 and n.player.hp==hp-2 and not n.combat.guard.active(),"front not reduced/consumed")
	expect(n.combat.receive_player_hit(1,Vector2.RIGHT)==1 and n.player.hp==hp-3,"second hit protected")
	n=await roundtrip(n,"cooling-guard")
	press(n)
	await step(n,1)
	expect(not n.combat.guard.active(),"reload reset cooldown")
	await step(n,72)
	expect(n.combat.guard.state==Guard.idle(),"guard did not recover")
	# Exercise the same arrow stepper used by archers. The shot originates
	# immediately outside the body and travels across its ordinary hit radius.
	await direction_guard(n,Vector2.RIGHT)
	n.lifecycle.advance(n.clock.hours,n.player.position)
	var target: Vector2=n.player.global_position+Combat.AIM_OFFSET
	n.combat.enemy_shots.append({"owner":&"archer_ridge","generation":0,"position":target+Vector2(12,0),"direction":Vector2.LEFT,"range_left":230.0,"damage":1})
	hp=n.player.hp
	await step(n,2)
	expect(n.combat.enemy_shots.is_empty() and n.player.hp==hp and not n.combat.guard.active(),"incoming arrow not deflected")
	await step(n,72)
	await direction_guard(n,Vector2.RIGHT)
	# The guild must keep its local player-health cache equal to the actual
	# authoritative HP after a directional road impact.
	hp=n.player.hp
	n.guild._player_hp=hp
	n.guild._hurt_target(&"player",2,n.player.position+Vector2(30,0))
	expect(n.player.hp==hp-1 and n.guild._player_hp==n.player.hp and not n.combat.guard.active(),"guild damage cache diverged")
	await step(n,72)
	n.player.hurt(1)
	hp=n.player.hp
	await direction_guard(n,Vector2.RIGHT)
	expect(n.combat.receive_player_hit(1,Vector2.RIGHT,true)==1 and n.player.hp==hp-1 and n.combat.guard.active(),"unblockable damage reduced")
	expect(n.world_audit().valid,"guard affected rewards or economy")
	n.free(); await process_frame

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
	await direction_guard(n,Vector2.LEFT)
	await step(n,10)
	threat=guardian(n)
	expect(n.player.hp==hp-1 and not n.combat.guard.active() and threat.cooldown>0.0,"actual boss sweep not guarded")
	print("CARLOS_GUARD_SWEEP ",JSON.stringify({"standing_damage":2,"guard_damage":hp-n.player.hp}))
	for i in range(160):
		await step(n,1)
		if threat.windup>0.0: break
	expect(threat.step_clock==2.0 and is_equal_approx(threat.windup,0.90),"slam fixture")
	await step(n,44)
	hp=n.player.hp
	await direction_guard(n,Vector2.LEFT)
	await step(n,12)
	expect(n.player.hp==hp-3,"radial slam incorrectly blocked")
	expect(n._snapshot.validate(n._snapshot.capture(n)).ok and n.world_audit().valid,"boss guard corrupted save")
	n.free(); await process_frame

func restrictions() -> void:
	var n=game()
	n.player.position=Vector2(1000,306)
	n._toggle_atlas()
	press(n)
	await step(n,1)
	expect(not n.combat.guard.active(),"modal guard")
	n.atlas.close()
	# Same public weapon equip route used by equipment; basic legacy bow
	# is introduced only by a directed fixture, never the game.
	n.armory.attach_legacy(&"sword")
	expect(n.combat.equip(&"bow"),"bow fixture")
	press(n)
	await step(n,1)
	expect(not n.combat.guard.active() and not n.hud._guard_card.visible,"non-sword guard")
	n.free(); await process_frame

func run() -> void:
	release_movement()
	for rate in [1,2,4]: await timing(rate)
	await directional_and_disk()
	await boss()
	await restrictions()
	release_movement()
	var proof := {"checks":checks,"errors":errors,"godot":Engine.get_version_info().string,"method":"F input, directional actual melee/arrow/road damage, pause and disk resume"}
	print("CARLOS_PLAYER_GUARD ",JSON.stringify(proof))
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):
			var folder := arg.trim_prefix("--output=")
			DirAccess.make_dir_recursive_absolute(folder)
			var file := FileAccess.open(folder.path_join("guard.json"),FileAccess.WRITE)
			if file!=null: file.store_string(JSON.stringify(proof,"\t"))
	quit(0 if errors.is_empty() else 1)
