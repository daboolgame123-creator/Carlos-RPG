extends "res://verify_cave_guardian.gd"
const Controller=preload("res://player_controller.gd")
const Aim=preload("res://player_aim.gd")
var observations: Array[Dictionary]=[]

func axis_event(axis: int,value: float,device:=0) -> InputEventJoypadMotion:
	var event:=InputEventJoypadMotion.new()
	event.axis=axis
	event.axis_value=value
	event.device=device
	return event

func button_event(button: int,pressed: bool,device:=0) -> InputEventJoypadButton:
	var event:=InputEventJoypadButton.new()
	event.button_index=button
	event.pressed=pressed
	event.device=device
	return event

func axis(n: Node,id: int,value: float,device:=0) -> void:
	n._input(axis_event(id,value,device))

func tap(n: Node,id: int,device:=0) -> void:
	n._input(button_event(id,true,device))
	n._input(button_event(id,false,device))

func model() -> void:
	var p:=Controller.new()
	expect(p.radial(Vector2(0.12,0.12))==Vector2.ZERO,"radial drift ignored")
	expect(is_equal_approx(p.radial(Vector2(1,1)).length(),1.0),"diagonal speed capped")
	expect(absf(p.radial(Vector2(0.61,0)).length()-0.5)<0.001,"analog strength rescaled")
	expect(p.radial(Vector2(INF,0))==Vector2.ZERO,"nonfinite rejected")
	p.observe(axis_event(JOY_AXIS_LEFT_X,0.1),true)
	expect(not p.using_pad and p.device==-1,"drift cannot take over")
	p.observe(axis_event(JOY_AXIS_LEFT_X,-0.61),true)
	expect(p.using_pad and p.movement().is_equal_approx(Vector2(-0.5,0)),"analog left movement")
	p.observe(axis_event(JOY_AXIS_RIGHT_Y,-1.0),true)
	expect(p.aim()==Vector2.UP,"independent right aim")
	expect(p.observe(axis_event(JOY_AXIS_TRIGGER_RIGHT,0.54),true)==&"","trigger below threshold")
	expect(p.observe(axis_event(JOY_AXIS_TRIGGER_RIGHT,0.56),true)==&"special","trigger edge")
	expect(p.observe(axis_event(JOY_AXIS_TRIGGER_RIGHT,0.90),true)==&"" and p.observe(axis_event(JOY_AXIS_TRIGGER_RIGHT,0.40),true)==&"","held and noisy trigger")
	p.observe(axis_event(JOY_AXIS_TRIGGER_RIGHT,0.34),true)
	expect(p.observe(axis_event(JOY_AXIS_TRIGGER_RIGHT,0.60),true)==&"special","released trigger rearmed")
	expect(p.observe(button_event(JOY_BUTTON_RIGHT_SHOULDER,true,1),true)==&"","second controller ignored")
	expect(p.observe(button_event(JOY_BUTTON_RIGHT_SHOULDER,true),true)==&"attack","RB rising edge")
	expect(p.observe(button_event(JOY_BUTTON_RIGHT_SHOULDER,true),true)==&"","held RB no repeat")
	p.suspend()
	expect(p.movement()==Vector2.ZERO and p.aim()==Vector2.ZERO,"suspend sticks")
	p.observe(axis_event(JOY_AXIS_LEFT_X,-0.9),true)
	expect(p.movement()==Vector2.ZERO,"held stick blocked until neutral")
	p.observe(axis_event(JOY_AXIS_LEFT_X,0.0),true)
	p.observe(axis_event(JOY_AXIS_LEFT_X,0.61),true)
	expect(p.movement().is_equal_approx(Vector2(0.5,0)),"neutral rearmed")
	expect(p.observe(button_event(JOY_BUTTON_B,true),false)==&"back","modal back")
	expect(p.observe(button_event(JOY_BUTTON_A,true),false)==&"","modal interact blocked")
	expect(p.disconnected(0) and not p.using_pad and p.device==-1 and p.movement()==Vector2.ZERO,"disconnect clears state")
	var a:=Aim.new()
	a.observe_direction(Vector2(0,-0.7))
	expect(a.heading(Transform2D.IDENTITY,Vector2(100,100),Vector2.RIGHT)==Vector2.UP,"stick aim camera independent")
	a.observe(Vector2(130,100))
	expect(not a.directional and a.heading(Transform2D.IDENTITY,Vector2(100,100),Vector2.UP)==Vector2.RIGHT,"pointer takes over")
	a.free()

func family_check(family: StringName) -> void:
	var n=game()
	n._pad_focus=true
	n.armory.grant_test_weapons()
	expect(n.combat.equip(family),"owned "+str(family))
	n.player.position=Vector2(1000,306)
	n._activate_player_camera()
	await step(n,2)
	axis(n,JOY_AXIS_RIGHT_X,1.0)
	axis(n,JOY_AXIS_LEFT_X,-0.61)
	var origin: Vector2=n.player.position
	await step(n,5)
	expect(absf(origin.x-n.player.position.x-5.0*n.progression.walk_speed()*0.5/60.0)<0.2,"analog retreat "+str(family))
	expect(n.player.facing.dot(Vector2.RIGHT)>0.99 and n._aim.visible and n.hud.controller_mode,"stick aim "+str(family))
	axis(n,JOY_AXIS_RIGHT_X,0.0)
	tap(n,JOY_BUTTON_RIGHT_SHOULDER)
	await step(n,1)
	expect(n.combat.committed_heading().dot(Vector2.RIGHT)>0.99 and n._aim.committed,"RB locked aim "+str(family))
	axis(n,JOY_AXIS_RIGHT_Y,-1.0)
	await step(n,1)
	expect(n.combat.committed_heading().dot(Vector2.RIGHT)>0.99,"cannot redirect committed attack "+str(family))
	axis(n,JOY_AXIS_LEFT_X,0.0)
	await step(n,180)
	expect(n.player.facing.dot(Vector2.UP)>0.99,"new aim after recovery "+str(family))
	axis(n,JOY_AXIS_RIGHT_Y,0.0)
	axis(n,JOY_AXIS_RIGHT_X,1.0)
	axis(n,JOY_AXIS_LEFT_X,-1.0)
	axis(n,JOY_AXIS_TRIGGER_RIGHT,0.8)
	await step(n,1)
	expect(n.combat.committed_heading().dot(Vector2.RIGHT)>0.99 and n.combat.special.state.cooldown>0.0,"RT ability "+str(family))
	var paid: float=n.combat.resources.state.stamina
	axis(n,JOY_AXIS_TRIGGER_RIGHT,0.95)
	await step(n,1)
	expect(is_equal_approx(n.combat.resources.state.stamina,paid),"held trigger no extra cost "+str(family))
	axis(n,JOY_AXIS_LEFT_X,0.0)
	axis(n,JOY_AXIS_RIGHT_X,0.0)
	await step(n,220)
	expect(n.combat.special.state.cooldown<=0.0 and n.combat.can_switch_weapon(),"no auto ability after cooldown "+str(family))
	axis(n,JOY_AXIS_TRIGGER_RIGHT,0.0)
	expect(n.world_audit().valid and n._snapshot.validate(n._snapshot.capture(n)).ok,"world and save "+str(family))
	n.free(); await process_frame

func boundaries() -> void:
	var n=game()
	n._pad_focus=true
	n.armory.grant_test_weapons()
	n.combat.equip(&"sword")
	n.player.position=Vector2(1000,306)
	n._activate_player_camera()
	await step(n,2)
	axis(n,JOY_AXIS_RIGHT_X,1.0)
	axis(n,JOY_AXIS_LEFT_X,-1.0)
	n._input(button_event(JOY_BUTTON_LEFT_SHOULDER,true))
	await step(n,2)
	expect(n.combat.guard.active() and n.combat.guard.state.direction.dot(Vector2.RIGHT)>0.99,"LB guard")
	n._input(button_event(JOY_BUTTON_LEFT_SHOULDER,false))
	await step(n,1)
	expect(not n.combat.guard.active(),"LB release")
	axis(n,JOY_AXIS_TRIGGER_LEFT,1.0)
	await step(n,1)
	expect(n.dodge.active() and n.dodge.state.direction.dot(Vector2.LEFT)>0.99,"LT dodge follows movement")
	axis(n,JOY_AXIS_TRIGGER_LEFT,0.0)
	axis(n,JOY_AXIS_LEFT_X,0.0)
	await step(n,180)
	var origin: Vector2=n.player.position
	axis(n,JOY_AXIS_LEFT_X,1.0)
	n._input(button_event(JOY_BUTTON_LEFT_STICK,true))
	await step(n,6)
	expect(absf(n.player.position.x-origin.x-n.progression.run_speed()*0.1)<0.3 and n.player.running,"L3 analog sprint")
	n._input(button_event(JOY_BUTTON_LEFT_STICK,false))
	tap(n,JOY_BUTTON_START)
	expect(n.session_menu.is_open() and n._pad.movement()==Vector2.ZERO and not n._aim.visible,"Menu pauses and clears intent")
	tap(n,JOY_BUTTON_RIGHT_SHOULDER)
	axis(n,JOY_AXIS_TRIGGER_RIGHT,0.8)
	tap(n,JOY_BUTTON_B)
	expect(not n.session_menu.is_open(),"B resumes")
	origin=n.player.position
	await step(n,2)
	expect(n.player.position.distance_to(origin)<0.1 and not n.combat.special.active() and n.combat._attack_cooldown<=0.0,"held input no movement or attack after resume")
	axis(n,JOY_AXIS_LEFT_X,0.0)
	axis(n,JOY_AXIS_RIGHT_X,0.0)
	axis(n,JOY_AXIS_TRIGGER_RIGHT,0.0)
	tap(n,JOY_BUTTON_DPAD_RIGHT)
	expect(n.combat.weapon_id==&"axe","owned family cycle")
	tap(n,JOY_BUTTON_DPAD_LEFT)
	expect(n.combat.weapon_id==&"sword","reverse family cycle")
	tap(n,JOY_BUTTON_Y)
	expect(n.equipment.is_open(),"Y inventory")
	tap(n,JOY_BUTTON_B)
	expect(not n.equipment.is_open(),"B closes inventory")
	tap(n,JOY_BUTTON_BACK)
	expect(n.atlas.is_open(),"View map")
	tap(n,JOY_BUTTON_B)
	expect(not n.atlas.is_open(),"B closes map")
	axis(n,JOY_AXIS_RIGHT_X,1.0)
	axis(n,JOY_AXIS_LEFT_X,1.0)
	n._joy_connection_changed(0,false)
	origin=n.player.position
	await step(n,2)
	expect(not n._pad.using_pad and not n._aim.visible and not n.hud.controller_mode and n.player.position.distance_to(origin)<0.1,"disconnect stops movement and prompts")
	axis(n,JOY_AXIS_RIGHT_Y,-1.0,1)
	expect(n._pad.device==1 and n._pad.using_pad,"new controller recognized")
	var mouse:=InputEventMouseMotion.new()
	mouse.relative=Vector2(8,0)
	mouse.position=n.get_canvas_transform()*(n.player.position+Combat.AIM_OFFSET+Vector2(120,0))
	n._input(mouse)
	await step(n,1)
	expect(not n._pad.using_pad and not n._aim.directional and n.player.facing.dot(Vector2.RIGHT)>0.99,"mouse takes over")
	axis(n,JOY_AXIS_RIGHT_Y,0.0,1)
	axis(n,JOY_AXIS_RIGHT_Y,-1.0,1)
	n._notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	axis(n,JOY_AXIS_TRIGGER_RIGHT,1.0,1)
	await step(n,1)
	expect(not n.combat.special.active() and not n._aim.visible and not n._pad_focus,"unfocused controller blocked")
	n._notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_IN)
	n.free(); await process_frame

func cave_and_save(rate: int) -> void:
	var n=game()
	n._pad_focus=true
	n.armory.grant_test_weapons()
	expect(n.combat.equip(&"spear"),"spear fixture")
	n.stream.ensure_region(&"hollow")
	n.player.position=Cave.OUTSIDE_PORTAL
	tap(n,JOY_BUTTON_A)
	await step(n,2)
	expect(Cave.contains(n.player.position),"A cave entry")
	n.clock.rate=rate
	var enemy: Dictionary=n.combat.threats[4]
	n.player.position=enemy.actor.position+Vector2(0,32)
	n._activate_player_camera()
	n.combat.test_enemy_motion=true; n.combat.test_enemy_attacks=true; n.combat.test_enemy_survive=true
	var hp: int=enemy.hp
	axis(n,JOY_AXIS_RIGHT_Y,-1.0)
	axis(n,JOY_AXIS_LEFT_Y,1.0)
	var origin: Vector2=n.player.position
	axis(n,JOY_AXIS_TRIGGER_RIGHT,0.9)
	await step(n,22)
	expect(enemy.hp==hp-1 and n.player.position.y>origin.y and n.player.facing.dot(Vector2.UP)>0.99,"controller retreat and real contact x"+str(rate))
	axis(n,JOY_AXIS_LEFT_Y,0.0)
	axis(n,JOY_AXIS_TRIGGER_RIGHT,0.0)
	if rate==1:
		var saved: Dictionary=n._snapshot.capture(n)
		n=await roundtrip(n,"controller-mid-spear")
		enemy=n.combat.threats[4]
		n.combat.test_enemy_motion=true; n.combat.test_enemy_attacks=true; n.combat.test_enemy_survive=true
		expect(n._snapshot.capture(n)==saved and not n._pad.using_pad and not n._aim.active,"input state not saved, actual commitment retained")
	await step(n,25)
	expect(enemy.hp<=hp-4 and n.combat.spear_focus_recovering(),"remaining contacts x"+str(rate))
	await step(n,200)
	expect(n.world_audit().valid,"cave ledger x"+str(rate))
	observations.append({"rate":rate,"retreat_distance":n.player.position.distance_to(origin),"damage":hp-enemy.hp})
	n.free(); await process_frame

func run() -> void:
	model()
	for family in [&"sword",&"axe",&"spear",&"bow",&"dagger"]: await family_check(family)
	await boundaries()
	for rate in [1,2,4]: await cave_and_save(rate)
	var proof: Dictionary={"checks":checks,"errors":errors,"observations":observations,"method":"synthetic native Joypad events routed through gameplay input; analog deadzone, all five families, trigger edges, mode switching, focus and disconnect, pause and save; not hardware acceptance"}
	print("CARLOS_PLAYER_CONTROLLER ",JSON.stringify(proof))
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):
			var folder:=arg.trim_prefix("--output=")
			DirAccess.make_dir_recursive_absolute(folder)
			var file:=FileAccess.open(folder.path_join("controller.json"),FileAccess.WRITE)
			if file!=null: file.store_string(JSON.stringify(proof,"\t"))
	quit(0 if errors.is_empty() else 1)
