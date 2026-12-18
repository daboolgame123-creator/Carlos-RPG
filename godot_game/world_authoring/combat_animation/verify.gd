extends SceneTree
const Lab = preload("lab.tscn")
const Combo = preload("res://sword_combo.gd")
const View = preload("view.gd")
const DT := 1.0/60.0
var lab
var checks := 0
var errors: Array[String] = []
var samples: Array[Dictionary] = []

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: errors.append(label)

func frames(count: int, delta := DT) -> void:
	for i in count:
		await physics_frame
		lab.step(delta)

func key(code: Key, down := true) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = down
	root.push_input(event, true)

func mouse(aim: Vector2) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	event.position = lab.world.get_canvas_transform() * (lab.world.player.position+Vector2(0,-12)+aim*40.0)
	root.push_input(event, true)

func pad_axis(axis: JoyAxis, value: float) -> void:
	var event := InputEventJoypadMotion.new()
	event.axis = axis
	event.axis_value = value
	root.push_input(event, true)

func pad_strike() -> void:
	var event := InputEventJoypadButton.new()
	event.button_index = JOY_BUTTON_RIGHT_SHOULDER
	event.pressed = true
	root.push_input(event, true)

func trace() -> Array:
	var combat = lab.world.combat
	return [lab.world.player.position,lab.world.player.hp,lab.dummy.hp,
		combat.resources.state.stamina,combat.sword_combo.state.duplicate(),lab.world.dodge.state.duplicate(),
		lab.impact.get("tick",-1),lab.impact.get("hp_loss",0)]

func test_strikes(tier: int, candidate: bool) -> Array:
	lab.reset()
	lab.set_candidate(candidate)
	lab.world._set_slice_quality(tier)
	await frames(2)
	var result := []
	var combo = lab.world.combat.sword_combo
	var hp: int = lab.dummy.hp
	var stam: float = lab.world.combat.resources.state.stamina
	key(KEY_SPACE)
	await frames(1)
	check(lab.model.label==&"windup" and combo.state.move==1 and lab.dummy.hp == hp, "windup preserves target HP")
	check(is_equal_approx(lab.world.combat.resources.state.stamina, stam-Combo.cost(1)), "commitment charges stamina")
	var count := 0
	var queued := false
	var stamp := -1
	var elapsed_before := 0.0
	for i in 140:
		if not combo.active(): break
		var move: int = combo.state.move
		var elapsed: float = combo.state.elapsed
		var period: float = combo.state.period
		var before: int = lab.dummy.hp
		if combo.buffer_open() and not queued:
			var funds: float = lab.world.combat.resources.state.stamina
			key(KEY_SPACE)
			queued = true
			check(is_equal_approx(lab.world.combat.resources.state.stamina,funds),"intent is not a second spend")
		if i==1:
			key(KEY_V)
		await frames(1)
		result.append(trace())
		if i==1:
			check(not lab.world.dodge.active(), "windup roll rejected")
		if combo.state.move != move:
			queued = false
		if lab.dummy.hp < before:
			count += 1
			check(lab.impact.tick == lab.tick and lab.model.cell == View.STRIKE, "HP and release use same tick")
			check(lab.impact.hp_loss == before-lab.dummy.hp, "resolved actual HP loss")
			var planned := Combo.contact_time(move,period)
			check(elapsed<planned and elapsed+DT>=planned-0.00001, "cross authoritative instant")
			check(lab.model.grip.x.normalized().dot(lab.impact.aim)>0.999, "exact blade direction")
			stamp = lab.tick
			elapsed_before = elapsed
			if tier==2 and candidate:
				samples.append({"move":move,"contact_ms":planned*1000.0,"step_end_ms":(elapsed_before+DT)*1000.0,
					"tick":stamp,"damage":lab.impact.get("hp_loss",0)})
		elif stamp>=0 and lab.tick > stamp and combo.active() and combo.phase() == &"recovery":
			check(lab.model.label==&"recovery","recovery does not replay contact")
	check(count==3 and not combo.active(), "one hit per stroke, three strokes")
	check(lab.model.label==&"ready","ready after recovery")
	return result

func focus_mouse_and_motion() -> void:
	lab.reset()
	await frames(2)
	var hp: int = lab.dummy.hp
	var old: Vector2 = lab.world.player.position
	mouse(Vector2.RIGHT)
	Input.action_press(&"move_up")
	await frames(2)
	Input.action_release(&"move_up")
	check(lab.world.player.position.y < old.y and lab.world.combat.sword_combo.state.aim.dot(Vector2.RIGHT) > 0.995, "mouse aim while translating up")
	var motion := InputEventMouseMotion.new()
	motion.position = lab.world.get_canvas_transform() * (lab.world.player.position + Vector2(-100,-12))
	motion.relative = Vector2(-80,0)
	root.push_input(motion, true)
	await frames(9)
	check(lab.impact.aim.dot(Vector2.RIGHT)>0.995 and lab.dummy.hp<hp, "changed cursor does not re-aim committed hit")
	lab.reset()
	await frames(2)
	hp = lab.dummy.hp
	key(KEY_Q)
	await frames(1)
	var combo = lab.world.combat.sword_combo
	check(combo.state.move==Combo.FOCUS and lab.model.cell==View.LOAD and hp==lab.dummy.hp,"focused windup")
	var period: float = combo.state.period
	var stamp := -1
	var previous := 0.0
	for i in 72:
		var elapsed: float = combo.state.elapsed
		await frames(1)
		if lab.dummy.hp < hp and stamp == -1:
			stamp = lab.tick
			previous = elapsed
			check(lab.impact.tick==stamp and lab.model.cell==View.STRIKE and lab.impact.cone==0.0, "focus half-disc on damage tick")
			check(lab.model.grip.x.normalized().dot(lab.impact.aim)>0.999,"focus blade pose")
	check(stamp>=0 and lab.impact.tick==stamp,"focus exactly one contact")
	var planned := Combo.contact_time(Combo.FOCUS,period)
	check(previous<planned and previous+DT>=planned-0.00001, "exact focus boundary")
	samples.append({"move":4,"contact_ms":planned*1000.0,"step_end_ms":(previous+DT)*1000.0,
		"tick":stamp,"damage":lab.impact.hp_loss})

func defense_and_cancel() -> void:
	lab.reset()
	await frames(2)
	key(KEY_SPACE)
	await frames(1)
	var combo = lab.world.combat.sword_combo
	var hp: int = lab.world.player.hp
	lab.world.combat.receive_player_hit(2,Vector2.RIGHT,false,true,99)
	await frames(1)
	check(lab.world.player.hp<hp and not combo.active() and lab.model.label==&"hurt","real balance interruption shows hurt")
	await frames(25)
	check(lab.impact.is_empty() and lab.dummy.hp==40,"interrupted windup never hits")
	lab.reset()
	await frames(2)
	key(KEY_SPACE)
	await frames(1)
	combo = lab.world.combat.sword_combo
	for i in 55:
		if combo.can_roll_cancel() or not combo.active(): break
		await frames(1)
	var stamp: int = lab.impact.get("tick",-1)
	var cost: float = lab.world.combat.resources.state.stamina
	key(KEY_V)
	await frames(1)
	check(lab.world.dodge.active() and not combo.active() and lab.model.label==&"roll","accepted late recovery roll")
	check(lab.world.combat.resources.state.stamina<cost and lab.impact.tick==stamp,"roll spends once, contact stays resolved")
	hp = lab.world.player.hp
	lab.world.combat.receive_player_hit(1,Vector2.LEFT,false,true)
	check(lab.world.player.hp==hp-1,"no added roll immunity")
	await frames(24)
	check(not lab.world.dodge.active() and lab.model.label==&"ready","roll ends in ready")
	lab.reset()
	await frames(2)
	Input.action_press(&"guard")
	await frames(1)
	hp = lab.world.player.hp
	check(lab.world.combat.guard.active() and lab.model.label==&"guard","held native guard")
	check(lab.world.combat.receive_player_hit(1,Vector2.RIGHT,false,true)==0 and lab.world.player.hp==hp,"front guard reduces damage")
	check(lab.world.combat.receive_player_hit(1,Vector2.LEFT,false,true)==1,"rear damage preserved")
	Input.action_release(&"guard")
	await frames(1)
	check(not lab.world.combat.guard.active() and lab.model.label==&"hurt","guard release reveals hurt")
	lab.world.combat.receive_player_hit(99,Vector2.LEFT,true,true)
	check(lab.death_tick==lab.tick and lab.get_node("Overlay/Defeat").left>0.0,"zero actual HP starts fall")
	await frames(1)
	check(lab.world.player.hp==lab.world.player.max_hp and lab.world.player.position!=lab.START, "normal production return after death")
	await frames(22)
	check(not is_instance_valid(lab.dummy.actor) and not is_instance_valid(lab.post_ink),"streamed post art released on return")
	lab.world.stream.ensure_region(&"forest")
	lab.world.player.position = lab.START
	lab.world.player.reset_physics_interpolation()
	await frames(2)
	check(is_instance_valid(lab.post_ink) and lab.post_ink.get_parent()==lab.dummy.actor,
		"streamed post art and observer reattached on re-entry")

func slow_and_whiff() -> void:
	lab.reset()
	await frames(2)
	key(KEY_F10)
	key(KEY_SPACE)
	var half_tick := DT * Engine.time_scale
	var start: int = lab.tick
	for i in 40:
		await frames(1, half_tick)
		if not lab.impact.is_empty(): break
	check(lab.impact.get("tick",-1)-start==20 and lab.impact.get("hp_loss",0)==2,
		"same 80 ms contact and damage at quarter playback")
	# Exercise the frame-consumption path independently of the headless driver.
	lab.has_renderer = true
	lab.step(half_tick)
	check(lab.model.label==&"impact" and lab.impact.tick < lab.tick,
		"release survives a render missed by one physics tick")
	lab._presented()
	lab.step(half_tick)
	check(lab.model.label==&"recovery" and lab.visual_contact().is_empty(),
		"presenting consumes the release without extending gameplay")
	lab.has_renderer = false
	key(KEY_F10)
	lab.reset()
	await frames(2)
	mouse(Vector2.LEFT)
	await frames(9)
	check(lab.impact.get("hp_loss",-1)==0 and lab.dummy.hp==40 and lab.wolf.hp==6,
		"empty swing emits a release but no damage behind the sword")

func controller_and_wolf() -> void:
	lab.reset()
	await frames(2)
	lab.world._pad_focus = true
	pad_axis(JOY_AXIS_RIGHT_X, 1.0)
	pad_strike()
	await frames(1)
	check(lab.world._pad.using_pad and lab.world.combat.sword_combo.state.aim.dot(Vector2.RIGHT)>0.995,"real pad event adapter")
	await frames(24)
	check(lab.dummy.hp<40,"pad produced a real hit")
	lab.reset()
	await frames(2)
	key(KEY_F4)
	var wolf_position: Vector2 = lab.wolf.actor.position
	lab.world.player.position = wolf_position - Vector2(0,68)
	lab.world.player.facing = Vector2.DOWN
	lab.world.player.reset_physics_interpolation()
	for i in 50:
		await frames(1)
		if lab.world.player.position.distance_to(lab.wolf.actor.position)<36.0:
			break
	check(lab.wolf.actor.position.distance_to(wolf_position)>2.0,"live wolf pursues")
	var hp: int = lab.wolf.hp
	lab.world.player.facing = (lab.wolf.actor.position - lab.world.player.position).normalized()
	key(KEY_SPACE)
	await frames(13)
	check(lab.wolf.hp<hp and lab.impact.get("hp_loss",0)>0, "real strike on pursuing wolf")
	key(KEY_F2)
	key(KEY_F6)
	key(KEY_F10)
	key(KEY_F12)
	check(not lab.show_geometry and not lab.use_c and not lab.show_hud and Engine.time_scale==0.25,"diagnostic switches")
	lab.free()
	check(Engine.time_scale==1.0,"lab restores clock")

func run() -> void:
	lab = Lab.instantiate()
	root.add_child(lab)
	lab.set_physics_process(false)
	check(not lab.world.persistence_enabled and lab.world.combat.weapon_id==&"sword","unsaved sword stage")
	var base := await test_strikes(2,false)
	for tier in 3:
		var trace_for_tier := await test_strikes(tier,true)
		check(trace_for_tier==base,"quality and art parity %d"%tier)
	await focus_mouse_and_motion()
	await defense_and_cancel()
	await slow_and_whiff()
	await controller_and_wolf()
	print("P9_COMBAT_ANIMATION ",JSON.stringify({"checks":checks,"errors":errors,"contacts":samples}))
	quit(0 if errors.is_empty() else 1)
