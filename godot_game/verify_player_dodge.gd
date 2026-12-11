extends "res://verify_cave_guardian.gd"
const Dodge = preload("res://player_dodge.gd")
const Horse = preload("res://mount.gd")

func press(n: Node, mouse := false) -> void:
	var event: InputEvent
	if mouse:
		var button := InputEventMouseButton.new()
		button.button_index=MOUSE_BUTTON_RIGHT
		button.pressed=true
		event=button
	else:
		var key := InputEventKey.new()
		key.physical_keycode=KEY_V
		key.pressed=true
		event=key
	n._unhandled_input(event)

func release_movement() -> void:
	for action in [&"move_left",&"move_right",&"move_up",&"move_down",&"run"]:
		Input.action_release(action)

func speed_test(rate: int) -> void:
	var n=game()
	# Release only after game._ready() binds the actual actions.
	release_movement()
	n.player.position=Vector2(1000,306)
	n.clock.rate=rate
	await physics_frame; await physics_frame
	var origin: Vector2=n.player.position
	expect(not n._snapshot.capture(n).extensions.has(&"dodge"),"idle changes canonical save")
	Input.action_press(&"move_right")
	press(n,rate==2)
	await step(n,1)
	expect(n.dodge.active() and n.player.dodging,"input did not start dodge x"+str(rate))
	release_movement()
	Input.action_press(&"move_left")
	n._attack_pending=true
	n._attack_direction=Vector2.LEFT
	n._interact_pending=true
	await step(n,11)
	release_movement()
	var distance: float=n.player.position.x-origin.x
	expect(absf(distance-68.0)<0.6 and absf(n.player.position.y-origin.y)<0.5,"distance/direction x"+str(rate)+": "+str(distance))
	expect(not n.dodge.active() and absf(n.dodge.state.cooldown-Dodge.GAP)<0.00001,"real hidden separation x"+str(rate))
	expect(n.combat._attack_cooldown==0.0 and n.combat._pending_weapon==&"" and n.progression.state.total_xp==0,"attack during dodge")
	expect(not n.hud._dodge_label.text.contains("استعادة") and not n.hud._dodge_label.get_parent().get_children().any(func(child): return child is ProgressBar),"hidden gap displayed as timer")
	var stopped: Vector2=n.player.position
	press(n,true)
	await step(n,1)
	expect(n.player.position==stopped and not n.dodge.active(),"spam bypassed cooldown")
	n._open_session_menu()
	var paused: Dictionary=n._snapshot.capture(n)
	press(n)
	await step(n,4)
	expect(n._snapshot.capture(n)==paused,"pause advanced dodge/world")
	n._resume_session()
	await step(n,4)
	expect(n.dodge.state==Dodge.idle() and not n._snapshot.capture(n).extensions.has(&"dodge"),"hidden gap did not expire canonically")
	expect(n.world_audit().valid,"dodge changed economic ledger")
	print("CARLOS_DODGE_RATE ",JSON.stringify({"rate":rate,"distance":distance,"hidden_gap_after_motion":Dodge.GAP}))
	n.free(); await process_frame

func save_test() -> void:
	var n=game()
	n.player.position=Vector2(1000,306)
	await physics_frame; await physics_frame
	Input.action_press(&"move_right")
	press(n)
	await step(n,5)
	release_movement()
	var state: Dictionary=n._snapshot.capture(n)
	expect(state.extensions.has(&"dodge") and n._snapshot.validate(state).ok,"active save invalid")
	for mode in range(6):
		var bad: Dictionary=state.duplicate(true)
		match mode:
			0: bad.extensions.dodge.direction=Vector2(2,0)
			1: bad.extensions.dodge.cooldown=10.0
			2: bad.extensions.dodge.remaining=0.21
			3: bad.extensions.dodge.direction=Vector2.ZERO
			4: bad.extensions.dodge.cooldown=0.1
			5: bad.extensions.dodge.version=99
		expect(not n._snapshot.validate(bad).ok,"forged dodge accepted "+str(mode))
	var legacy: Dictionary=state.duplicate(true)
	legacy.extensions.dodge.version=1
	legacy.extensions.dodge.cooldown=legacy.extensions.dodge.remaining+0.70
	expect(n._snapshot.validate(legacy).ok,"old active roll rejected")
	var migrated=game(legacy)
	expect(migrated.load_result.ok and migrated.dodge.active() and is_equal_approx(migrated.dodge.state.remaining,state.extensions.dodge.remaining) and is_equal_approx(migrated.dodge.state.cooldown,state.extensions.dodge.cooldown) and migrated.combat.resources.state==n.combat.resources.state,"legacy roll migration changed motion or stamina")
	migrated.free(); await process_frame
	var origin: Vector2=n.player.position
	n=await roundtrip(n,"active-dodge")
	await physics_frame; await physics_frame
	expect(n.player.dodging and n.dodge.active(),"resume lost active visual/action")
	# Health damage is still applied during a dodge; no immunity added.
	var hp: int=n.player.hp
	n.player.hurt(1)
	expect(n.player.hp==hp-1,"dodge gave damage immunity")
	await step(n,7)
	expect(absf(n.player.position.x-origin.x-7.0*Dodge.SPEED/60.0)<0.6 and not n.dodge.active(),"resume did not finish exact travel")
	var cooling: Dictionary=n._snapshot.capture(n)
	n=await roundtrip(n,"cooling-dodge")
	expect(n._snapshot.capture(n)==cooling and not n.dodge.active(),"cooldown reload changed action")
	press(n)
	await step(n,1)
	expect(not n.dodge.active(),"reload bypassed cooldown")
	await step(n,4)
	expect(not n._snapshot.capture(n).extensions.has(&"dodge"),"idle extension not omitted")
	var old: Dictionary=n._snapshot.capture(n)
	n=await roundtrip(n,"no-dodge-extension")
	expect(n._snapshot.capture(n)==old and n.dodge.state==Dodge.idle(),"prior save acquired action state")
	n.free(); await process_frame

func rapid_rolls() -> void:
	var n=game()
	n.player.position=Vector2(1000,306)
	await physics_frame; await physics_frame
	var resources=n.combat.resources
	for attempt in 5:
		var origin: Vector2=n.player.position
		var action: StringName=&"move_right" if attempt%2==0 else &"move_left"
		Input.action_press(action)
		press(n,attempt%2==1)
		await step(n,1)
		Input.action_release(action)
		expect(n.dodge.active() and is_equal_approx(resources.state.stamina,100.0-18.0*(attempt+1)),"rapid roll failed or double charged "+str(attempt))
		press(n,true)
		await step(n,11)
		expect(not n.dodge.active() and absf(n.player.position.distance_to(origin)-68.0)<0.6,"overlapping input extended or shortened roll")
		press(n)
		await step(n,1)
		expect(not n.dodge.active() and is_equal_approx(resources.state.stamina,100.0-18.0*(attempt+1)),"gap accepted duplicate charge")
		await step(n,4)
		expect(n.dodge.state==Dodge.idle(),"gap longer than five 60Hz frames")
	var before: Vector2=n.player.position
	press(n); await step(n,1)
	expect(not n.dodge.active() and n.player.position==before and is_equal_approx(resources.state.stamina,10.0),"sixth unfunded roll accepted")
	await step(n,100)
	expect(resources.state.stamina>18.0,"stamina failed to recover")
	press(n); await step(n,1)
	expect(n.dodge.active(),"funded roll not available after recovery")
	expect(n.world_audit().valid and n._snapshot.validate(n._snapshot.capture(n)).ok,"rapid roll save or ledger")
	n.free(); await process_frame

func gate_and_guardian() -> void:
	var n=game()
	n.stream.ensure_region(&"hollow")
	n.player.position=Cave.OUTSIDE_PORTAL
	n._interact()
	await step(n,2)
	expect(Cave.contains(n.player.position),"cave fixture entry")
	n.player.position=Cave.ORIGIN+Vector2(480,668)
	await physics_frame
	Input.action_press(&"move_down")
	press(n,true)
	n._interact_pending=true
	await step(n,12)
	release_movement()
	expect(Cave.contains(n.player.position) and n.player.position.y<=Cave.ORIGIN.y+675.5,"dash passed closed gate or interacted")
	await step(n,44)
	n.player.position=Cave.GUARDIAN_HOME+Vector2(36,0)
	await step(n,1)
	var threat: Dictionary=guardian(n)
	expect(threat.step_clock==1.0 and is_equal_approx(threat.windup,0.70),"guardian sweep fixture")
	await step(n,33)
	var before: Dictionary=n._snapshot.capture(n)
	var hp: int=n.player.hp
	await step(n,11)
	expect(n.player.hp==hp-2,"standing baseline missed sweep")
	n.free(); await process_frame
	n=game(before)
	await physics_frame; await physics_frame
	Input.action_press(&"move_down")
	press(n)
	await step(n,12)
	release_movement()
	expect(n.player.hp==hp and guardian(n).cooldown>0.0,"timed physical dodge failed")
	expect(n.world_audit().valid and n._snapshot.validate(n._snapshot.capture(n)).ok,"cave dodge save invalid")
	n.free(); await process_frame

func restrictions() -> void:
	var n=game()
	n.player.position=Vector2(1000,306)
	n._toggle_atlas()
	press(n)
	await step(n,1)
	expect(not n.dodge.active(),"modal dodge")
	n.atlas.close()
	n.player.position=n.economy.player_site(&"mine")
	n.economy.set_player_presence(n.player.position)
	expect(n.economy.begin_player_work(&"mine",n.clock.hours),"work fixture")
	press(n)
	await step(n,1)
	expect(not n.dodge.active() and not n.economy.player_job.is_empty(),"dodge interrupted funded work")
	n.economy.cancel_player_work()
	# Same conserved purchase fixture used by verify_mount.
	n.player.position=Vector2(354,274)
	n.residents[&"salma"].unbind()
	n.residents[&"salma"].position=Vector2(354,274)
	n.trade.villages[&"oak"].merchant_copper-=4
	n.trade.player[&"copper"]+=4
	expect(n.mount.buy(),"horse purchase fixture")
	n.player.position=Horse.HOME+Vector2(-28,0)
	await physics_frame; await physics_frame
	expect(n.mount.toggle(),"mount fixture")
	press(n,true)
	await step(n,1)
	expect(n.mount.state.mounted and not n.dodge.active(),"mounted dodge")
	n.free(); await process_frame

func run() -> void:
	for rate in [1,2,4]: await speed_test(rate)
	await save_test()
	await rapid_rolls()
	await gate_and_guardian()
	await restrictions()
	release_movement()
	var proof := {"checks":checks,"errors":errors,"godot":Engine.get_version_info().string,"method":"real mouse/key event, ordinary physics, save store, physical sweep comparison"}
	print("CARLOS_PLAYER_DODGE ",JSON.stringify(proof))
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):
			var folder := arg.trim_prefix("--output=")
			DirAccess.make_dir_recursive_absolute(folder)
			var file := FileAccess.open(folder.path_join("dodge.json"),FileAccess.WRITE)
			if file!=null: file.store_string(JSON.stringify(proof,"\t"))
	quit(0 if errors.is_empty() else 1)
