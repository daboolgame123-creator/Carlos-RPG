extends "res://verify_cave_guardian.gd"
const Controller=preload("res://player_controller.gd")
const Aim=preload("res://player_aim.gd")
const Menu=preload("res://controller_menu.gd")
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
	expect(p.observe(button_event(JOY_BUTTON_A,true),false)==&"menu_confirm","modal A is confirm, not interact")
	expect(p.observe(button_event(JOY_BUTTON_DPAD_LEFT,true),false)==&"menu_left","modal direction, not weapon switching")
	expect(p.disconnected(0) and not p.using_pad and p.device==-1 and p.movement()==Vector2.ZERO,"disconnect clears state")
	expect(p.observe(axis_event(JOY_AXIS_LEFT_X,0.5),false)==&"","menu stick partial tilt")
	expect(p.observe(axis_event(JOY_AXIS_LEFT_X,0.8),false)==&"menu_right","left stick menu direction")
	expect(p.observe(axis_event(JOY_AXIS_LEFT_X,1.0),false)==&"","held stick does not repeat")
	p.observe(axis_event(JOY_AXIS_LEFT_X,0.4),false)
	expect(p.observe(axis_event(JOY_AXIS_LEFT_X,0.8),false)==&"","hysteresis avoids jitter")
	p.observe(axis_event(JOY_AXIS_LEFT_X,0.3),false)
	expect(p.observe(axis_event(JOY_AXIS_LEFT_X,-0.8),false)==&"menu_left","neutral rearms menu stick")
	expect(p.observe(axis_event(JOY_AXIS_RIGHT_Y,0.9),false)==&"menu_down","right stick also navigates")
	p.disconnected(0)
	p.observe(axis_event(JOY_AXIS_LEFT_X,0.9),true)
	p.suspend()
	expect(p.observe(axis_event(JOY_AXIS_LEFT_X,1.0),false)==&"","held gameplay stick cannot navigate a new menu")
	p.observe(axis_event(JOY_AXIS_LEFT_X,0.0),false)
	expect(p.observe(axis_event(JOY_AXIS_LEFT_X,0.8),false)==&"menu_right","new menu flick after neutral")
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

func menu_model() -> void:
	var panel:=Control.new()
	panel.size=Vector2(400,250)
	root.add_child(panel)
	var first:=Button.new()
	first.position=Vector2(20,20); first.size=Vector2(80,30); panel.add_child(first)
	var disabled:=Button.new()
	disabled.position=Vector2(120,20); disabled.size=Vector2(80,30); disabled.disabled=true; panel.add_child(disabled)
	var last:=Button.new()
	last.position=Vector2(220,20); last.size=Vector2(80,30); panel.add_child(last)
	var list:=ItemList.new()
	list.position=Vector2(220,80); list.size=Vector2(100,100); panel.add_child(list)
	for title in ["one","blocked","three"]: list.add_item(title)
	list.set_item_disabled(1,true)
	list.select(0)
	var activated: Array[int]=[0,0]
	first.pressed.connect(func() -> void: activated[0]+=1)
	last.pressed.connect(func() -> void: activated[1]+=1)
	var n:=Menu.new()
	await process_frame
	n.sync(panel,first)
	expect(n.current==first and n.ring.visible and disabled not in n.choices(),"enabled scoped selection and visible ring")
	expect(n.move(Vector2.RIGHT) and n.current==last,"direction skips disabled")
	expect(n.confirm() and activated==[0,1],"confirm invokes exactly selected button")
	expect(n.move(Vector2.DOWN) and n.current==list,"direction reaches list")
	expect(n.move(Vector2.DOWN) and list.get_selected_items()==PackedInt32Array([2]),"list skips disabled row")
	expect(n.move(Vector2.UP) and list.get_selected_items()==PackedInt32Array([0]),"list reverse")
	list.hide()
	n.sync(panel)
	expect(n.current!=list and n.ring.visible,"hidden target automatically replaced")
	n._select(last)
	last.disabled=true
	expect(not n.confirm() and activated==[0,1],"confirm never activates a newly substituted control")
	n.sync(panel)
	expect(n.current==first and disabled not in n.choices() and last not in n.choices(),"newly disabled buttons excluded")
	panel.hide(); n.sync(panel)
	expect(n.root==null and n.current==null and n.ring==null,"closed scope clears focus")
	panel.free(); await process_frame

func menu_play() -> void:
	var n=game()
	n._pad_focus=true
	n.clock.hours=7.7
	n.player.position=Vector2(354,274)
	n.residents[&"salma"].unbind()
	n.residents[&"salma"].position=n.residents[&"salma"].definition.route[-1]
	n.residents[&"salma"]._waypoint=n.residents[&"salma"].definition.route.size()-1
	var before_copper: int=n.trade.player[&"copper"]
	var merchant_copper: int=n.trade.villages[&"oak"].merchant_copper
	tap(n,JOY_BUTTON_Y)
	expect(n.equipment.is_open() and n._pad_menu.root==n.equipment._overlay and n._pad_menu.current==n.equipment._items,"Y opens focused inventory")
	expect(n._pad_menu.ring.visible and n.equipment._equip_button not in n._pad_menu.choices(),"current equipped button disabled")
	tap(n,JOY_BUTTON_DPAD_UP)
	expect(n._pad_menu.current==n.equipment._tabs[&"oak"],"direction from owned list reaches merchant tab")
	tap(n,JOY_BUTTON_A)
	expect(n.equipment._owner==&"oak" and n.trade.player[&"copper"]==before_copper,"tab confirm does not buy")
	n.equipment.select_item(&"oak_sword")
	expect(not n.equipment._buy_button.disabled,"legal item purchase available")
	# Focus fixture is deliberate; all activation still enters via native A.
	n._pad_menu._select(n.equipment._buy_button)
	n._input(button_event(JOY_BUTTON_A,true))
	expect(n.armory.state.owners[&"oak_sword"]==&"player" and n.trade.player[&"copper"]==before_copper-12 and n.trade.villages[&"oak"].merchant_copper==merchant_copper+12,"controller uses actual purchase and finite ledger")
	var cash: int=n.trade.player[&"copper"]
	n._input(button_event(JOY_BUTTON_A,true))
	n._input(button_event(JOY_BUTTON_A,false))
	expect(n.trade.player[&"copper"]==cash and n.economy.ledger[-1].details.item==&"oak_sword","held confirm no duplicate transaction")
	n._pad_menu._select(n.equipment._tabs[&"player"])
	tap(n,JOY_BUTTON_A)
	expect(n.equipment._owner==&"player","owned tab")
	n._pad_menu._select(n.equipment._items)
	var old: StringName=n.armory.state.equipped
	if n.equipment._selected!=&"oak_sword":
		tap(n,JOY_BUTTON_DPAD_DOWN)
	expect(n.equipment._selected==&"oak_sword" and n.armory.state.equipped==old,"selecting item does not equip automatically")
	n._pad_menu._select(n.equipment._equip_button)
	tap(n,JOY_BUTTON_A)
	expect(n.armory.state.equipped==&"oak_sword","explicit equip uses existing callback")
	tap(n,JOY_BUTTON_B)
	expect(not n.equipment.is_open() and n._pad_menu.root==null,"B closes inventory and clears selection")
	tap(n,JOY_BUTTON_BACK)
	expect(n.atlas.is_open() and n._pad_menu.root==n.atlas._overlay,"atlas focus isolated")
	expect(n.hud._speed_button not in n._pad_menu.choices(),"hidden HUD cannot receive menu confirmation")
	if n.atlas._picker.item_count>0 and not n.atlas._picker.is_item_disabled(0):
		n._pad_menu._select(n.atlas._picker)
		tap(n,JOY_BUTTON_A)
		expect(n.atlas._selected!=&"","atlas selection callback")
	tap(n,JOY_BUTTON_B)
	tap(n,JOY_BUTTON_DPAD_UP)
	expect(n.progression_panel.is_open() and n._pad_menu.root==n.progression_panel._overlay,"progression scoped")
	expect(n.progression_panel._confirm not in n._pad_menu.choices(),"no points without selection cannot confirm")
	tap(n,JOY_BUTTON_B)
	tap(n,JOY_BUTTON_DPAD_DOWN)
	expect(n.mount_panel.is_open() and n._pad_menu.root==n.mount_panel._overlay,"horse panel scoped")
	tap(n,JOY_BUTTON_B)
	tap(n,JOY_BUTTON_B)
	expect(n._pad_quick and n._modal_open() and n._pad_menu.root==n.hud._chrome,"B opens HUD command navigation")
	var origin: Vector2=n.player.position
	axis(n,JOY_AXIS_LEFT_X,1.0)
	tap(n,JOY_BUTTON_RIGHT_SHOULDER)
	await step(n,2)
	expect(n.player.position.distance_to(origin)<0.1 and n.combat._attack_cooldown<=0.0,"HUD focus suppresses combat and movement")
	axis(n,JOY_AXIS_LEFT_X,0.0)
	var rate: int=n.clock.rate
	n._pad_menu._select(n.hud._speed_button)
	tap(n,JOY_BUTTON_A)
	expect(n.clock.rate!=rate and n._pad_quick,"HUD speed uses original action")
	n._pad_menu._select(n.hud._dock_buttons[&"equipment"])
	tap(n,JOY_BUTTON_A)
	expect(n.equipment.is_open() and not n._pad_quick and n._pad_menu.root==n.equipment._overlay,"HUD to modal transfers scope")
	tap(n,JOY_BUTTON_B)
	tap(n,JOY_BUTTON_START)
	expect(n.session_menu.is_open() and n._pad_menu.current==n.session_menu._resume,"pause defaults to safe resume")
	tap(n,JOY_BUTTON_A)
	expect(not n.session_menu.is_open() and n._pad_menu.root==null,"A resumes, does not interact")
	tap(n,JOY_BUTTON_B)
	var saved: Dictionary=n._snapshot.capture(n)
	expect(n._snapshot.validate(saved).ok and n.world_audit().valid,"menu navigation preserves save and world ledger")
	n=await roundtrip(n,"controller-menu")
	expect(not n._pad.using_pad and not n._pad_quick and n._pad_menu.root==null and n._snapshot.capture(n)==saved,"UI focus not persisted")
	n.free(); await process_frame

func startup_menu() -> void:
	var holder:=Node.new()
	root.add_child(holder)
	var n=Scene.instantiate()
	n.force_boot_menu=true
	n.persistence_enabled=false
	n.save_directory="user://saves/tests/pad-startup-%d"%OS.get_process_id()
	holder.add_child(n)
	n.set_process(false); n.set_physics_process(false); n.clock.set_process(false)
	n._pad_focus=true
	expect(n.session_menu.is_open() and not n.session_started,"real startup main menu")
	# A acquires the visible default, then the next A selects New.
	tap(n,JOY_BUTTON_A)
	expect(n._pad_menu.current==n.session_menu._new and not n.session_menu._confirm_new and not n._quitting,"first A only acquires safe menu focus")
	tap(n,JOY_BUTTON_A)
	expect(n.session_menu._confirm_new and n._pad_menu.current==n.session_menu._new and n.session_menu._name.visible,"first New confirmation keeps selection")
	expect(n.session_menu._quit.text=="رجوع" and not n.session_menu._continue.visible and not n.session_menu._tools.visible,"name step has no exit or other session commands")
	axis(n,JOY_AXIS_LEFT_Y,0.9)
	expect(n._pad_menu.current==n.session_menu._quit,"analog stick navigates to safe cancel")
	axis(n,JOY_AXIS_LEFT_Y,0.0)
	tap(n,JOY_BUTTON_A)
	expect(not n.session_menu._confirm_new and n.session_menu.is_open() and not n._quitting,"cancel creation never exits")
	n._pad_menu._select(n.session_menu._quit)
	tap(n,JOY_BUTTON_A)
	expect(n.session_menu._pad_exit_armed and not n._quitting,"one A on exit cannot quit")
	tap(n,JOY_BUTTON_B)
	expect(not n.session_menu._pad_exit_armed and not n._quitting,"B cancels pending exit")
	n._pad_menu._select(n.session_menu._new)
	tap(n,JOY_BUTTON_A)
	n.session_menu._name.text="كارلوس"
	# Actual viewport input dispatch; both callbacks must unwind before
	# the old scene is replaced. Repeated pressed event cannot queue twice.
	root.push_input(button_event(JOY_BUTTON_A,true))
	expect(n._pad_session_pending and n.is_inside_tree(),"controller New deferred during viewport input")
	root.push_input(button_event(JOY_BUTTON_A,true))
	root.push_input(button_event(JOY_BUTTON_A,false))
	await process_frame
	await process_frame
	expect(holder.get_child_count()==1,"one replacement world")
	var replacement: Node=holder.get_child(0)
	expect(replacement!=n and replacement.session_started and replacement.load_result.ok and not replacement.session_menu.is_open(),"controller creates playable world, never quits")
	if replacement==n:
		holder.free(); await process_frame; return
	replacement.set_process(false); replacement.set_physics_process(false); replacement.clock.set_process(false)
	replacement._pad_focus=true
	tap(replacement,JOY_BUTTON_START)
	expect(replacement.session_menu.is_open(),"controller pause after new game")
	replacement._pad_menu._select(replacement.session_menu._tools)
	tap(replacement,JOY_BUTTON_A)
	expect(replacement.developer_panel.is_open() and replacement._pad_menu.root==replacement.developer_panel._overlay and not replacement.session_menu.is_open(),"F8 available through pause menu")
	tap(replacement,JOY_BUTTON_B)
	expect(not replacement.developer_panel.is_open() and replacement.session_started and replacement.world_audit().valid,"return to valid game from tools")
	holder.free(); await process_frame

func run() -> void:
	model()
	await startup_menu()
	await menu_model()
	await menu_play()
	for family in [&"sword",&"axe",&"spear",&"bow",&"dagger"]: await family_check(family)
	await boundaries()
	for rate in [1,2,4]: await cave_and_save(rate)
	var proof: Dictionary={"checks":checks,"errors":errors,"observations":observations,"method":"synthetic native Joypad events routed through gameplay input; analog deadzone, all five families, trigger edges, mode switching, focus and disconnect, pause and save; real modal focus, disabled controls, item lists, owned transactions and HUD navigation; not hardware acceptance"}
	print("CARLOS_PLAYER_CONTROLLER ",JSON.stringify(proof))
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):
			var folder:=arg.trim_prefix("--output=")
			DirAccess.make_dir_recursive_absolute(folder)
			var file:=FileAccess.open(folder.path_join("controller.json"),FileAccess.WRITE)
			if file!=null: file.store_string(JSON.stringify(proof,"\t"))
	quit(0 if errors.is_empty() else 1)
