extends "res://verify_cave_guardian.gd"
const Combo=preload("res://sword_combo.gd")
const Resources=preload("res://combat_resources.gd")
const Dodge=preload("res://player_dodge.gd")

func press(n: Node,keycode: int) -> void:
	var key:=InputEventKey.new()
	key.physical_keycode=keycode
	key.pressed=true
	n._unhandled_input(key)

func release_controls() -> void:
	for action in [&"move_left",&"move_right",&"move_up",&"move_down",&"run"]:
		if InputMap.has_action(action): Input.action_release(action)

func windows() -> void:
	for move in [1,2,3,Combo.FOCUS]:
		var combo:=Combo.new()
		var pool:=Resources.new()
		for period in [0.32,0.44]:
			combo.reset()
			pool.reset()
			var total:=Combo.duration(move,period)
			var threshold:=Combo.ROLL_CANCEL_FOCUS if move==Combo.FOCUS else Combo.ROLL_CANCEL_NORMAL
			# Test the real model state at both sides of contact/recovery.
			var saved:={"version":1,"move":move,"elapsed":total*threshold-0.001,"period":period,"aim":Vector2.RIGHT}
			expect(combo.restore(saved) and not combo.can_roll_cancel(),"early roll accepted "+str(move))
			expect(combo.advance(0.002,pool).is_empty() and combo.can_roll_cancel(),"late recovery not cancelable "+str(move))
			expect(combo.state.elapsed>Combo.contact_time(move,period),"cancel before contact "+str(move))
			combo.reset()
			expect(not combo.can_roll_cancel(),"idle cancel window")

func normal_roll_and_save() -> void:
	var n=game()
	n.player.position=Vector2(1000,306)
	await physics_frame; await physics_frame
	press(n,KEY_SPACE); await step(n,1)
	press(n,KEY_V); await step(n,1)
	expect(n.combat.sword_combo.active() and not n.dodge.active() and n.combat.resources.state.stamina==92.0,"early dodge interrupted committed attack")
	await step(n,10)
	press(n,KEY_SPACE); await step(n,1)
	expect(n.combat.sword_combo.state.move==1 and not n.combat.sword_combo.buffer_open(),"follow-up not buffered")
	await step(n,3)
	expect(n.combat.sword_combo.can_roll_cancel(),"late normal window")
	var start: Vector2=n.player.position
	var remaining: float=n.combat.sword_combo.remaining()
	Input.action_press(&"move_left")
	press(n,KEY_V); press(n,KEY_F); press(n,KEY_Q); press(n,KEY_SPACE)
	await step(n,1)
	release_controls()
	expect(n.dodge.active() and n.player.combat_pose().roll and not n.combat.sword_combo.active(),"roll failed to take priority over queued actions")
	expect(n.combat.resources.state.stamina==74.0 and not n.combat.guard.active() and not n.combat.special.active(),"cancel refunded or double charged")
	expect(absf(n.combat._attack_cooldown-maxf(0.0,remaining-1.0/60.0))<0.00001,"original recovery was shortened")
	var state: Dictionary=n._snapshot.capture(n)
	expect(state.extensions.has(&"dodge") and not state.extensions.has(&"sword_combo") and n._snapshot.validate(state).ok,"cancelled action snapshot invalid")
	n=await roundtrip(n,"roll-cancel-normal")
	await physics_frame; await physics_frame
	expect(n.dodge.active() and not n.combat.sword_combo.active(),"saved roll replayed cancelled sword")
	await step(n,11)
	expect(absf(start.x-n.player.position.x-68.0)<0.6 and not n.dodge.active(),"roll displacement changed")
	await step(n,1)
	expect(n.combat.resources.state.stamina==74.0 and not n.combat.sword_combo.active() and n.combat._attack_cooldown==0.0,"queued second stroke executed after roll")
	press(n,KEY_SPACE); await step(n,1)
	expect(n.combat.sword_combo.state.move==1 and n.combat.resources.state.stamina==66.0,"attack chain did not restart after rolling")
	expect(n.world_audit().valid,"roll changed ledger")
	n.free(); await process_frame

func unfunded_and_repeat() -> void:
	var n=game()
	n.player.position=Vector2(1000,306)
	await physics_frame; await physics_frame
	expect(n.combat.resources.spend_stamina(75.0),"low stamina fixture")
	press(n,KEY_SPACE); await step(n,12)
	press(n,KEY_SPACE); await step(n,4)
	expect(n.combat.sword_combo.can_roll_cancel() and n.combat.resources.state.stamina==17.0,"unfunded fixture")
	press(n,KEY_V); await step(n,1)
	expect(not n.dodge.active() and n.combat.sword_combo.active() and n.combat.resources.state.stamina==17.0,"unfunded roll cancelled or charged")
	await step(n,3)
	expect(n.combat.sword_combo.state.move==2 and n.combat.resources.state.stamina==9.0,"unfunded roll dropped buffered strike")
	n.free(); await process_frame
	n=game()
	n.player.position=Vector2(1000,306)
	await physics_frame; await physics_frame
	press(n,KEY_V); await step(n,13)
	press(n,KEY_SPACE); await step(n,16)
	expect(n.combat.sword_combo.can_roll_cancel() and n.dodge.state.cooldown==0.0,"old long cooldown still present")
	var energy: float=n.combat.resources.state.stamina
	press(n,KEY_V); await step(n,1)
	expect(n.dodge.active() and not n.combat.sword_combo.active() and is_equal_approx(n.combat.resources.state.stamina,energy-Resources.DODGE_COST),"funded repeat recovery roll failed")
	n.free(); await process_frame

func focused_impact() -> void:
	var n=game()
	n.stream.ensure_region(&"forest")
	await physics_frame; await physics_frame
	var wolf: Dictionary=n.combat.threats[0]
	n.player.position=wolf.actor.position-Vector2(30,0)
	n._update_context()
	for t in n.combat.all_threats(): n.combat.road_claims[t.id]=1
	n.player.facing=Vector2.RIGHT
	await physics_frame
	press(n,KEY_Q); await step(n,1)
	press(n,KEY_V); await step(n,1)
	expect(n.combat.sword_focus_active() and not n.dodge.active() and wolf.hp==6,"focus preparation cancelled or hit early")
	await step(n,20)
	expect(wolf.hp==2 and n.combat.sword_focus_active(),"focus contact missing")
	var dealt: int=n.progression.state.encounters[wolf.id].player_damage
	press(n,KEY_V); await step(n,1)
	expect(not n.dodge.active() and n.combat.sword_focus_active(),"focus immediate follow-through cancelled")
	await step(n,9)
	expect(n.combat.sword_combo.can_roll_cancel(),"focus late window unavailable")
	var shared: float=n.combat.special.state.cooldown
	Input.action_press(&"move_left")
	press(n,KEY_V); await step(n,1)
	release_controls()
	expect(n.dodge.active() and not n.combat.sword_focus_active() and n.combat.resources.state.stamina==60.0,"focused roll cost or cancellation")
	expect(absf(n.combat.special.state.cooldown-(shared-1.0/60.0))<0.00001,"roll reset shared Q cooldown")
	await step(n,12)
	press(n,KEY_Q); await step(n,1)
	expect(not n.combat.sword_focus_active() and wolf.hp==2 and n.progression.state.encounters[wolf.id].player_damage==dealt,"roll replayed impact or bypassed Q")
	expect(n._snapshot.validate(n._snapshot.capture(n)).ok and n.world_audit().valid,"focus roll corrupted saved world")
	n.free(); await process_frame

func run() -> void:
	release_controls()
	windows()
	await normal_roll_and_save()
	await unfunded_and_repeat()
	await focused_impact()
	release_controls()
	print("CARLOS_ROLL_CANCEL ",JSON.stringify({"checks":checks,"errors":errors,"scope":"x1, recovery windows, costs, buffered input, actual contact, collision distance and disk resume"}))
	quit(0 if errors.is_empty() else 1)
