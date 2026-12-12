extends "res://verify_cave_guardian.gd"
const Pad=preload("res://controller_bindings.gd")
const Feedback=preload("res://operation_feedback.gd")
const Spells=preload("res://spell_cast.gd")
const Journey=preload("res://journey_state.gd")

func key(code: Key) -> void:
	for down in [true,false]:
		var event:=InputEventKey.new()
		event.physical_keycode=code
		event.pressed=down
		root.push_input(event,true)

func click_at(point: Vector2) -> void:
	for down in [true,false]:
		var event:=InputEventMouseButton.new()
		event.button_index=MOUSE_BUTTON_LEFT
		event.position=point
		event.global_position=point
		event.pressed=down
		root.push_input(event,true)

func axis(n: Node,code: JoyAxis,strength: float) -> void:
	var event:=InputEventJoypadMotion.new()
	event.axis=code
	event.axis_value=strength
	n._input(event)

func button(n: Node,code: JoyButton) -> void:
	for down in [true,false]:
		var event:=InputEventJoypadButton.new()
		event.button_index=code
		event.pressed=down
		n._input(event)

func earn_momentum(n: Node) -> Dictionary:
	n.stream.ensure_region(&"forest")
	await physics_frame
	var ordinary_hits:=0
	var contacts_damage:=0
	for id in [&"slime_spring",&"bear_ruins",&"goblin_pass",&"wolf_road"]:
		var target: Dictionary={}
		for enemy in n.combat.threats:
			if enemy.id==id: target=enemy
		if target.is_empty() or not is_instance_valid(target.actor) or target.actor.hp<=0: continue
		var actor: Node=target.actor
		# Legal close approach; generous enemy cooldown isolates input and contact.
		var placed:=false
		for offset in [Vector2(-23,0),Vector2(23,0),Vector2(0,-23),Vector2(0,23)]:
			var spot: Vector2=actor.position+offset
			if n.mount.clear_at(spot,7) and not n.combat._blocked(spot,actor.position):
				n.player.position=spot
				placed=true
				break
		if not placed: continue
		target.cooldown=24.0
		n._camera.reset_smoothing()
		n._camera.force_update_scroll()
		await process_frame
		for i in 9:
			if actor.hp<=0 or n.combat.momentum.ready(): break
			var before: int=actor.hp
			var charge: int=n.combat.momentum.points
			click_at(n.get_canvas_transform()*(actor.position+Combat.AIM_OFFSET))
			await step(n,43)
			if actor.hp<before:
				contacts_damage+=before-actor.hp
				ordinary_hits+=1
				expect(n.combat.momentum.points>charge,"ordinary mouse contact adds momentum")
		if n.combat.momentum.ready(): break
	return {"hits":ordinary_hits,"damage":contacts_damage,"points":n.combat.momentum.points}

func run() -> void:
	if OS.get_environment("CARLOS_P7R_TEST")!="1" or DirAccess.dir_exists_absolute(ProjectSettings.globalize_path("user://saves")):
		expect(false,"fresh synthetic user root required")
		print("CARLOS_P7R_PLAYER ",JSON.stringify({"checks":checks,"errors":errors}))
		quit(1)
		return
	var rendered: bool="--render-proof" in OS.get_cmdline_user_args()
	expect(not rendered or DisplayServer.get_name()!="headless","render proof cannot be headless")
	var menu:=Scene.instantiate()
	menu.force_boot_menu=true
	menu.test_persistence_override=true
	root.add_child(menu)
	current_scene=menu
	menu.session_menu._request_new()
	menu.session_menu._name.text="متعلّم الاختبار"
	menu.session_menu._shift(-1)
	menu.session_menu._request_new()
	var n: Node=current_scene
	if n==menu:
		expect(false,"normal menu could not create learner")
		print("CARLOS_P7R_PLAYER ",JSON.stringify({"checks":checks,"errors":errors}))
		quit(1)
		return
	n.set_physics_process(false)
	n.set_process(false)
	expect(n.hero_kit.enabled and n.combat.momentum.enabled and not n.combat.legacy_momentum_contract,"real default momentum")
	expect(n.combat.arcana_enabled and &"ember" in n.combat.enhancements.equipped,"learner receives existing ember without developer tools")
	n._update_context()
	expect(n.hud._arcana_caption.text.contains("X") and n.hud._arcana_caption.text.contains("7"),"keyboard bindings are visible without F8")
	key(KEY_F1)
	expect(n.hud._help_card.visible and n.hud._help_rows[8].text.contains("ترميم"),"F1 shows keyboard help")
	key(KEY_F1)
	expect(not n.hud._toast_card.get_global_rect().intersects(n.hud._health.get_parent().get_global_rect()),"toasts do not cover the resource HUD")
	var mana: float=n.combat.resources.state.mana
	key(KEY_X)
	# Single simulated simulation frame proves rejection before paying.
	n._physics_process(1.0/60.0)
	expect(n.hud._toast.text==Feedback.message(&"full_health") and not n.combat.casting.busy() and n.combat.resources.state.mana==mana,"X at full health: feedback and no cost")
	n.player.hp-=2
	n.combat.resources.state.mana=0.0
	key(KEY_X)
	n._physics_process(1.0/60.0)
	expect(n.hud._toast.text==Feedback.message(&"mana_low") and not n.combat.casting.busy() and n.player.hp==n.player.max_hp-2 and n.combat.resources.state.mana<1.0,"X with insufficient mana: feedback and no heal")
	n.combat.resources.state.mana=mana
	key(KEY_X)
	n._physics_process(1.0/60.0)
	expect(n.combat.casting.preparing() and is_equal_approx(n.combat.resources.state.mana,mana-float(Spells.DATA[&"mend"].mana)),"X pays mana once on accepted cast")
	await step(n,44)
	expect(n.player.hp==n.player.max_hp and not n.combat.casting.busy(),"mend resolves at its contact and recovers")
	key(KEY_7)
	n._physics_process(1.0/60.0)
	expect(n.combat.enhancements.active(&"ember"),"natural keyboard enhancement still works")
	await step(n,370)
	var proof:=await earn_momentum(n)
	expect(proof.hits>=5 and proof.damage>0 and proof.points==100,"earned charge via native mouse attacks")
	n._update_context()
	expect(n.hud._momentum_caption.text.contains("جاهزة") and n.hud._momentum_caption.text.contains("Q"),"full charge presents actual keyboard binding")
	if rendered:
		await RenderingServer.frame_post_draw
		var target:=OS.get_environment("CARLOS_P7R_CAPTURE")
		if not target.is_empty(): expect(root.get_texture().get_image().save_png(target.path_join("momentum-ready.png"))==OK,"read actual ready picture")
	key(KEY_Q)
	n._physics_process(1.0/60.0)
	expect(n.combat.focus_preparing() and n.combat.momentum.points==100,"Q reserves while preparing, does not spend early")
	await step(n,100)
	expect(n.combat.momentum.points==0 and not n.combat.sword_focus_active(),"Q commits and consumes earned momentum")
	var next:=await earn_momentum(n)
	expect(next.points==100,"earn a second charge without assigning it")
	await step(n,340) # ordinary regeneration; no stamina override
	n._pad_focus=true
	axis(n,JOY_AXIS_TRIGGER_RIGHT,0.9)
	axis(n,JOY_AXIS_TRIGGER_RIGHT,0.0)
	n._physics_process(1.0/60.0)
	expect(n._pad.using_pad and n.combat.focus_preparing(),"Xbox RT initiates the same ordinary special")
	await step(n,100)
	expect(n.combat.momentum.points==0,"Xbox special commits and spends charge")
	n.stream.ensure_region(&"oak")
	n.player.position=Journey.POINTS[&"oak"].position
	n._update_context()
	expect(n.hud._hint.text.begins_with("A") and n.hud._hint.text.contains("راحة"),"rest interaction hint reflects controller")
	expect(n.hud._arcana_caption.text.contains(Pad.label_for(n._pad.bindings,&"quick_menu")),"quick arcana binding matches current mapping")
	button(n,JOY_BUTTON_B)
	expect(n.hud._arcana_quick.visible,"Xbox quick menu exposes arcana")
	button(n,JOY_BUTTON_DPAD_UP)
	if n._pad_menu.current==n.hud._arcana_buttons[0]: button(n,JOY_BUTTON_DPAD_RIGHT)
	expect(n._pad_menu.current==n.hud._arcana_buttons[1],"D-pad selects visible mend")
	n.player.hp=mini(n.player.hp,n.player.max_hp-2)
	button(n,JOY_BUTTON_A)
	await step(n,44)
	expect(n.player.hp==n.player.max_hp,"Xbox A casts the selected mend")
	expect(n._pad.bindings==Pad.DEFAULT,"controller mappings remain intact")
	n.free()
	await process_frame
	print("CARLOS_P7R_PLAYER ",JSON.stringify({"checks":checks,"errors":errors,"mouse_first":proof,"mouse_second":next,"rendered":rendered}))
	quit(0 if errors.is_empty() else 1)
