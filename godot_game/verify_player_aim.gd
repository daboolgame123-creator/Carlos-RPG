extends "res://verify_cave_guardian.gd"
const Aim=preload("res://player_aim.gd")
var observations: Array[Dictionary]=[]

func point(n: Node,heading: Vector2,click:=false) -> void:
	var at: Vector2=n.get_canvas_transform()*(n.player.position+Combat.AIM_OFFSET+heading*120.0)
	if click:
		var event:=InputEventMouseButton.new()
		event.button_index=MOUSE_BUTTON_LEFT
		event.pressed=true
		event.position=at
		n._unhandled_input(event)
	else:
		var event:=InputEventMouseMotion.new()
		event.position=at
		n._unhandled_input(event)

func key(n: Node,code: int) -> void:
	var event:=InputEventKey.new()
	event.physical_keycode=code
	event.pressed=true
	n._unhandled_input(event)

func release_all() -> void:
	for action in [&"move_left",&"move_right",&"move_up",&"move_down",&"guard",&"run"]:
		Input.action_release(action)

func model() -> void:
	var aim:=Aim.new()
	expect(not aim.active and aim.heading(Transform2D.IDENTITY,Vector2.ZERO,Vector2.LEFT)==Vector2.LEFT,"keyboard-only fallback")
	var canvas:=Transform2D(0.0,Vector2(2,2),0.0,Vector2(100,50))
	aim.observe(canvas*Vector2(30,20))
	expect(aim.heading(canvas,Vector2(10,20),Vector2.DOWN).is_equal_approx(Vector2.RIGHT),"screen to world transform")
	expect(aim.heading(canvas,Vector2(30,20),Vector2.UP)==Vector2.UP,"center deadzone")
	aim.observe(Vector2(INF,1))
	expect(aim.screen_position==canvas*Vector2(30,20),"nonfinite pointer rejected")
	aim.clear()
	expect(not aim.active and not aim.visible,"transient clear")
	aim.free()

func family_check(family: StringName) -> void:
	var n=game()
	n.armory.grant_test_weapons()
	expect(n.combat.equip(family),"owned weapon "+str(family))
	n.player.position=Vector2(1000,306)
	n._activate_player_camera()
	await step(n,2)
	point(n,Vector2.RIGHT)
	Input.action_press(&"move_left")
	var origin: Vector2=n.player.position
	await step(n,5)
	expect(n.player.position.x<origin.x and n.player.facing.dot(Vector2.RIGHT)>0.99 and n._aim.visible,"free retreat aims forward "+str(family))
	point(n,Vector2.RIGHT,true)
	await step(n,1)
	expect(n.combat.committed_heading().dot(Vector2.RIGHT)>0.99 and n.player.facing.dot(Vector2.RIGHT)>0.99,"mouse commitment "+str(family))
	point(n,Vector2.UP)
	await step(n,1)
	expect(n.combat.committed_heading().dot(Vector2.RIGHT)>0.99 and n.player.facing.dot(Vector2.RIGHT)>0.99,"pointer cannot rotate committed stroke "+str(family))
	expect(n._aim.committed and Vector2.from_angle(n._aim.rotation).dot(Vector2.RIGHT)>0.99,"committed cue "+str(family))
	release_all()
	await step(n,180)
	point(n,Vector2.UP); await step(n,1)
	expect(n.player.facing.dot(Vector2.UP)>0.99 and not n._aim.committed,"stationary aim after recovery "+str(family))
	point(n,Vector2.RIGHT)
	Input.action_press(&"move_left")
	key(n,KEY_Q); await step(n,1)
	expect(n.combat.committed_heading().dot(Vector2.RIGHT)>0.99 and n.player.facing.dot(Vector2.RIGHT)>0.99,"Q aims independently "+str(family))
	point(n,Vector2.LEFT); await step(n,2)
	expect(n.combat.committed_heading().dot(Vector2.RIGHT)>0.99,"Q lock "+str(family))
	release_all(); await step(n,220)
	expect(n.world_audit().valid and n._snapshot.validate(n._snapshot.capture(n)).ok,"world and save "+str(family))
	n.free(); await process_frame

func retreat_and_save(rate: int) -> void:
	var n=game()
	n.armory.grant_test_weapons()
	expect(n.combat.equip(&"spear"),"spear kit")
	n.stream.ensure_region(&"hollow")
	n.player.position=Cave.OUTSIDE_PORTAL
	n._interact(); await step(n,2)
	n.clock.rate=rate
	var enemy: Dictionary=n.combat.threats[4]
	n.player.position=enemy.actor.position+Vector2(0,32)
	n._activate_player_camera()
	n.combat.test_enemy_motion=true
	n.combat.test_enemy_attacks=true
	n.combat.test_enemy_survive=true
	var hp: int=enemy.hp
	var origin: Vector2=n.player.position
	point(n,Vector2.UP)
	Input.action_press(&"move_down")
	key(n,KEY_Q)
	await step(n,17)
	release_all()
	expect(enemy.hp==hp-1 and n.player.position.y>origin.y and n.combat.special.state.direction.dot(Vector2.UP)>0.99,"retreat and hit enemy with Q x"+str(rate))
	expect(n.player.facing.dot(Vector2.UP)>0.99 and n._aim.visible,"real retreat visual facing")
	if rate==1:
		var saved: Dictionary=n._snapshot.capture(n)
		n=await roundtrip(n,"aim-flurry")
		enemy=n.combat.threats[4]
		expect(not n._aim.active and not n._aim.visible and n._snapshot.capture(n)==saved,"pointer not persisted")
		n.combat.test_enemy_motion=true
		n.combat.test_enemy_attacks=true
		n.combat.test_enemy_survive=true
		point(n,Vector2.RIGHT)
	await step(n,19)
	expect(enemy.hp<=hp-4 and n.combat.spear_focus_recovering() and n.player.facing.dot(Vector2.UP)>0.99,"saved Q contacts retain aim x"+str(rate))
	await step(n,200)
	expect(n.world_audit().valid,"retreat did not alter ledger")
	observations.append({"rate":rate,"hp_after":enemy.hp,"retreat_distance":n.player.position.distance_to(origin)})
	n.free(); await process_frame

func guard_roll_menu() -> void:
	var n=game()
	n.player.position=Vector2(1000,306)
	n._activate_player_camera()
	await step(n,2)
	point(n,Vector2.RIGHT)
	Input.action_press(&"move_left")
	Input.action_press(&"guard")
	await step(n,2)
	expect(n.combat.guard.active() and n.combat.guard.state.direction.dot(Vector2.RIGHT)>0.99 and n.player.facing.dot(Vector2.RIGHT)>0.99,"guard aims opposite travel")
	point(n,Vector2.UP); await step(n,1)
	expect(n.combat.guard.state.direction.dot(Vector2.RIGHT)>0.99,"held guard initial heading")
	Input.action_release(&"guard"); await step(n,1)
	key(n,KEY_V); await step(n,1)
	expect(n.dodge.active() and n.dodge.state.direction.dot(Vector2.LEFT)>0.99 and n.player.facing.dot(Vector2.LEFT)>0.99,"dodge follows movement not pointer")
	release_all(); await step(n,75)
	point(n,Vector2.RIGHT); await step(n,1)
	n._open_session_menu()
	expect(not n._aim.visible and not n._aim.active,"pause clears marker and input")
	n._resume_session()
	await step(n,1)
	expect(not n._aim.active,"no stale pointer after menu")
	point(n,Vector2.RIGHT); await step(n,1)
	n._notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	expect(not n._aim.active and not n._aim.visible,"focus loss clears input")
	n.free(); await process_frame

func run() -> void:
	model()
	for family in [&"sword",&"axe",&"spear",&"bow",&"dagger"]: await family_check(family)
	for rate in [1,2,4]: await retreat_and_save(rate)
	await guard_roll_menu()
	var proof: Dictionary={"checks":checks,"errors":errors,"observations":observations,"method":"real pointer and key event commitment, all five weapon families, retreat with Q and save parity, guard and movement dodge, modal/focus boundaries"}
	print("CARLOS_PLAYER_AIM ",JSON.stringify(proof))
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):
			var folder:=arg.trim_prefix("--output=")
			DirAccess.make_dir_recursive_absolute(folder)
			var file:=FileAccess.open(folder.path_join("aim.json"),FileAccess.WRITE)
			if file!=null: file.store_string(JSON.stringify(proof,"\t"))
	quit(0 if errors.is_empty() else 1)
