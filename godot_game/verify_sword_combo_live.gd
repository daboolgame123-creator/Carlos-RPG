extends "res://verify_cave_guardian.gd"
const Combo = preload("res://sword_combo.gd")

func press(n: Node, code: int, echo:=false) -> void:
	var key:=InputEventKey.new()
	key.physical_keycode=code
	key.pressed=true
	key.echo=echo
	n._unhandled_input(key)

func release_controls() -> void:
	for action in [&"move_left",&"move_right",&"move_up",&"move_down",&"run"]:
		if InputMap.has_action(action): Input.action_release(action)

func input_and_motion(rate: int) -> void:
	var n=game()
	n.player.position=Vector2(1000,306)
	n.clock.rate=rate
	await physics_frame; await physics_frame
	var origin: Vector2=n.player.position
	Input.action_press(&"move_right")
	Input.action_press(&"run")
	press(n,KEY_SPACE)
	await step(n,1)
	expect(n.combat.sword_combo.state.move==1 and n.player.combat_pose().action==&"sword_combo_1","actual input and pose")
	expect(absf(n.player.position.x-origin.x-108.0*0.78/60.0)<0.1,"first-frame slow walk x"+str(rate))
	expect(is_equal_approx(n.combat.resources.state.stamina,92.0),"sprint or duplicate cost during strike")
	release_controls()
	await step(n,10)
	press(n,KEY_SPACE,true); await step(n,1)
	expect(not n._attack_pending and n.combat.sword_combo.buffer_open(),"key echo queued a combo")
	press(n,KEY_SPACE); await step(n,1)
	press(n,KEY_SPACE); await step(n,1)
	expect(is_equal_approx(n.combat.resources.state.stamina,92.0),"buffer cost before commitment")
	press(n,KEY_F); press(n,KEY_V); press(n,KEY_Q)
	await step(n,6)
	expect(n.combat.sword_combo.state.move==2 and not n.dodge.active() and not n.combat.guard.active() and not n.combat.special.active(),"second stroke or action exclusion")
	expect(is_equal_approx(n.combat.resources.state.stamina,84.0),"second cost once")
	await step(n,11)
	press(n,KEY_SPACE); await step(n,1)
	await step(n,10)
	expect(n.combat.sword_combo.state.move==3 and n.player.combat_pose().action==&"sword_combo_3","third committed pose")
	expect(is_equal_approx(n.combat.resources.state.stamina,76.0),"third cost once")
	press(n,KEY_SPACE)
	await step(n,26)
	expect(not n.combat.sword_combo.active() and not n._snapshot.capture(n).extensions.has(&"sword_combo"),"unrequested fourth attack or noncanonical idle")
	expect(n.combat.resources.state.mana==100.0 and n.world_audit().valid,"resources or ledger regression")
	print("CARLOS_COMBO_RATE ",JSON.stringify({"rate":rate,"first_step":108.0*0.78/60.0,"strokes":3}))
	n.free(); await process_frame

func actual_hit_and_save() -> void:
	var n=game()
	n.stream.ensure_region(&"forest")
	await physics_frame; await physics_frame
	var wolf: Dictionary=n.combat.threats[0]
	n.player.position=wolf.actor.position-Vector2(30,0)
	# The fixture bypasses travel and automatic context updates; settle the same
	# region/discovery fields a normal gameplay frame would set before capture.
	n._update_context()
	n.combat.road_claims[wolf.id]=1
	await physics_frame
	n.combat.attack(Vector2.RIGHT)
	n.combat.tick(1.0/60.0)
	expect(wolf.hp==6 and n.progression.state.masteries[&"sword"].xp==0,"pre-contact damage")
	var before: Dictionary=n._snapshot.capture(n)
	expect(before.extensions.has(&"sword_combo") and n._snapshot.validate(before).ok,"active save valid")
	var malformed: Dictionary=before.duplicate(true)
	malformed.combat.attack_cooldown=0.0
	expect(not n._snapshot.validate(malformed).ok,"forged timer accepted")
	n=await roundtrip(n,"combo-pre-impact")
	wolf=n.combat.threats[0]
	n.combat.road_claims[wolf.id]=1
	for i in range(4): n.combat.tick(1.0/60.0)
	expect(wolf.hp==4 and n.progression.state.masteries[&"sword"].xp==20,"actual restored contact exactly once")
	var after: Dictionary=n._snapshot.capture(n)
	n=await roundtrip(n,"combo-post-impact")
	wolf=n.combat.threats[0]
	n.combat.road_claims[wolf.id]=1
	expect(n._snapshot.capture(n)==after,"post-contact snapshot parity")
	for i in range(20): n.combat.tick(1.0/60.0)
	expect(wolf.hp==4 and n.progression.state.masteries[&"sword"].xp==20,"restored contact replayed")
	expect(n.combat.resources.state.stamina==92.0 and not n.combat.sword_combo.active(),"restore charged a second time")
	n.combat.attack(Vector2.LEFT)
	for i in range(5): n.combat.tick(1.0/60.0)
	expect(wolf.hp==4,"hit target behind aimed direction")
	n.combat._clear_attacks()
	expect(n.world_audit().valid,"combat violated ownership or conservation")
	n.free(); await process_frame

func run() -> void:
	release_controls()
	for rate in [1,2,4]: await input_and_motion(rate)
	await actual_hit_and_save()
	print("CARLOS_SWORD_COMBO_LIVE ",JSON.stringify({"checks":checks,"errors":errors,"scope":"actual input, movement, stamina, hit, and disk resume"}))
	quit(0 if errors.is_empty() else 1)
