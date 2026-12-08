extends "res://verify_cave_guardian.gd"
const Special = preload("res://player_special.gd")
const Actor = preload("res://actor.gd")
const Combo = preload("res://sword_combo.gd")
const Resources = preload("res://combat_resources.gd")

func release_movement() -> void:
	for action in [&"move_left",&"move_right",&"move_up",&"move_down",&"run"]:
		if InputMap.has_action(action): Input.action_release(action)

func press(n: Node,keycode:=KEY_Q) -> void:
	var key:=InputEventKey.new()
	key.physical_keycode=keycode
	key.pressed=true
	n._unhandled_input(key)

func timing(rate: int) -> void:
	var n=game()
	n.player.position=Vector2(1000,306)
	n.clock.rate=rate
	await physics_frame; await physics_frame
	expect(not n._snapshot.capture(n).extensions.has(&"special"),"idle changed legacy save")
	var origin: Vector2=n.player.position
	var energy: float=n.combat.resources.state.stamina
	Input.action_press(&"move_right")
	Input.action_press(&"run")
	press(n)
	await step(n,1)
	release_movement()
	expect(n.combat.sword_focus_active() and not n.combat.special.active() and n.player.special_family==&"" and n.hud._special_card.visible and n.hud._special_label.text.contains("ضربة مركزة"),"Q not committed x"+str(rate))
	expect(n.combat.sword_combo.state.aim==Vector2.RIGHT,"Q direction not locked")
	expect(absf(n.player.position.x-origin.x-n.progression.walk_speed()*0.42/60.0)<0.1 and not n.player.running,"focused first-frame movement")
	expect(is_equal_approx(n.combat.resources.state.stamina,energy-22.0),"Q cost or sprint overlapped")
	var after_start: Vector2=n.player.position
	Input.action_press(&"move_left")
	press(n,KEY_V); press(n,KEY_F); press(n)
	n._attack_pending=true
	n._attack_direction=Vector2.LEFT
	n._interact_pending=true
	await step(n,19)
	expect(absf(n.player.position.x-after_start.x+19.0*n.progression.walk_speed()*0.42/60.0)<0.3 and n.player.facing==Vector2.RIGHT and n.combat.sword_focus_active(),"focused windup froze or turned")
	expect(not n.dodge.active() and not n.combat.guard.active() and is_equal_approx(n.combat.resources.state.stamina,energy-22.0),"defence or regular attack overlapped")
	expect(not n.combat.can_switch_weapon(),"switch permitted during windup")
	await step(n,2)
	release_movement()
	expect(n.combat.sword_focus_active() and not n.combat.focus_preparing() and absf(n.combat.special.state.cooldown-(3.0-22.0/60.0))<0.00001,"wrong contact/recovery time")
	await step(n,17)
	expect(not n.combat.sword_focus_active() and n.player.combat_pose().action==&"idle","focus recovery did not finish")
	var cooldown: float=n.combat.special.state.cooldown
	# Legacy armory fixture supplies conserved existing pieces only to this test.
	n.armory.attach_legacy(&"sword")
	expect(n.combat.equip(&"axe"),"axe equip fixture")
	expect(n.combat.special.state.cooldown==cooldown,"equip reset shared cooldown")
	press(n)
	await step(n,1)
	expect(not n.combat.special.active() and n.hud._special_label.text.contains("سحق الأرض"),"Q cooldown bypass after switch")
	n._open_session_menu()
	var paused: Dictionary=n._snapshot.capture(n)
	await step(n,5)
	expect(n._snapshot.capture(n)==paused,"pause advanced special")
	n._resume_session()
	await step(n,140)
	expect(n.combat.special.state==Special.idle() and not n._snapshot.capture(n).extensions.has(&"special") and n.hud._special_bar.value==1.0,"shared cooldown not canonical")
	expect(n.world_audit().valid,"special changed world ledger")
	print("CARLOS_SPECIAL_RATE ",JSON.stringify({"rate":rate,"sword_contact":Combo.contact_time(Combo.FOCUS,0.32),"shared_cooldown":3.0}))
	n.free(); await process_frame

func legacy_boss_disk() -> void:
	var n=game()
	n.stream.ensure_region(&"hollow")
	n.player.position=Cave.OUTSIDE_PORTAL
	n._interact()
	await step(n,2)
	n.player.position=Cave.GUARDIAN_HOME+Vector2(36,0)
	await step(n,1)
	var t: Dictionary=guardian(n)
	var hp: int=t.hp
	# Construct the exact previously supported in-flight Q representation.
	# This is a migration fixture, not a path for new Q inputs.
	n.player.facing=Vector2.RIGHT
	expect(n.combat.special.begin(&"sword",Vector2.RIGHT),"legacy special fixture")
	expect(n.combat.resources.spend_stamina(Resources.FOCUS_COST),"legacy special cost fixture")
	n.combat.player_attacked.emit()
	n.combat.sync_special_view()
	await step(n,5)
	expect(t.hp==hp and n.combat.special.active(),"damage applied before preparation")
	var active: Dictionary=n._snapshot.capture(n)
	expect(n._snapshot.validate(active).ok,"committed special invalid")
	for variant in range(7):
		var bad: Dictionary=active.duplicate(true)
		match variant:
			0: bad.extensions.special.family=&"bow"
			1: bad.extensions.special.family=&"axe"
			2: bad.extensions.special.direction=Vector2(2,0)
			3: bad.extensions.special.remaining=0.41
			4: bad.extensions.special.cooldown=5.0
			5: bad.extensions.special.cooldown=0.1
			6: bad.extensions.dodge={"version":1,"remaining":0.2,"cooldown":0.9,"direction":Vector2.RIGHT}
		expect(not n._snapshot.validate(bad).ok,"forged special accepted "+str(variant))
	n=await roundtrip(n,"active-melee-special")
	t=guardian(n)
	expect(n.combat.special.active() and n.player.special_family==&"sword" and t.hp==hp,"restore lost or replayed committed action")
	await step(n,16)
	expect(t.hp==hp-2 and not n.combat.special.active(),"real Q did not strike behind player exactly once")
	expect(n.progression.state.encounters[t.id].player_damage==2,"special bypassed damage progression")
	var cooling: Dictionary=n._snapshot.capture(n)
	n=await roundtrip(n,"cooling-melee-special")
	t=guardian(n)
	expect(n._snapshot.capture(n)==cooling and t.hp==hp-2,"cooling save replayed damage")
	press(n)
	await step(n,1)
	expect(t.hp==hp-2 and not n.combat.special.active(),"reload bypassed cooldown")
	expect(n.world_audit().valid and n._snapshot.validate(n._snapshot.capture(n)).ok,"legacy special damaged ownership or save")
	n.free(); await process_frame

func focus_disk() -> void:
	var n=game()
	n.stream.ensure_region(&"hollow")
	n.player.position=Cave.OUTSIDE_PORTAL
	n._interact()
	await step(n,2)
	n.player.position=Cave.GUARDIAN_HOME+Vector2(32,0)
	await step(n,1)
	var t: Dictionary=guardian(n)
	var hp: int=t.hp
	n.combat.road_claims[t.id]=1
	n.player.facing=Vector2.LEFT
	press(n)
	await step(n,5)
	expect(t.hp==hp and n.combat.sword_focus_active(),"focus damaged before preparation")
	var active: Dictionary=n._snapshot.capture(n)
	expect(n._snapshot.validate(active).ok and active.extensions.sword_combo.move==Combo.FOCUS,"focused snapshot invalid")
	for variant in range(6):
		var bad: Dictionary=active.duplicate(true)
		match variant:
			0: bad.extensions.erase(&"special")
			1: bad.extensions.special.cooldown=2.0
			2: bad.extensions.sword_combo.aim=Vector2(2,0)
			3: bad.extensions.sword_combo.elapsed=0.9
			4: bad.combat.attack_cooldown=0.0
			5: bad.extensions.dodge={"version":1,"remaining":0.2,"cooldown":0.9,"direction":Vector2.RIGHT}
		expect(not n._snapshot.validate(bad).ok,"forged focus accepted "+str(variant))
	n=await roundtrip(n,"focused-pre-contact")
	t=guardian(n)
	n.combat.road_claims[t.id]=1
	expect(n.combat.sword_focus_active() and t.hp==hp and n.player.combat_pose().action==&"sword_combo_4","focus state/pose lost")
	await step(n,16)
	expect(t.hp==hp and n.combat.focus_preparing(),"focused contact early")
	await step(n,1)
	expect(t.hp==hp-4 and not n.combat.focus_preparing() and n.combat.sword_focus_active(),"focused contact failed")
	expect(n.progression.state.encounters[t.id].player_damage==4,"focused damage bypassed progression")
	var after: Dictionary=n._snapshot.capture(n)
	n=await roundtrip(n,"focused-post-contact")
	t=guardian(n)
	n.combat.road_claims[t.id]=1
	expect(n._snapshot.capture(n)==after,"focused post-contact restore")
	press(n); await step(n,17)
	expect(t.hp==hp-4 and not n.combat.sword_focus_active(),"focused impact replayed or Q bypassed recovery")
	press(n); await step(n,1)
	expect(t.hp==hp-4 and not n.combat.sword_focus_active(),"Q bypassed shared cooldown")
	expect(n.world_audit().valid and n._snapshot.validate(n._snapshot.capture(n)).ok,"focus violated save or conservation")
	n.free(); await process_frame

func place(t: Dictionary,where: Vector2,heading:=Vector2.LEFT) -> void:
	t.position=where
	t.actor.global_position=where
	t.actor.facing=heading
	t.actor.velocity=Vector2.ZERO
	t.windup=0.0
	t.cooldown=0.0

func arena() -> void:
	# Independent fixture: actual collision ray, actor damage and combat tick.
	# No production world coordinates, inventory or progression are changed.
	var scene:=Node2D.new()
	root.add_child(scene)
	var actors:=Node2D.new()
	scene.add_child(actors)
	var p:=Actor.new()
	p.role=Actor.ROLE_PLAYER
	p.position=Vector2(2500,300)
	p.hp=20; p.max_hp=20
	actors.add_child(p)
	var c:=Combat.new()
	c.player=p; c.actors=actors
	c.armory.attach_legacy(&"sword")
	c.inventory={&"gel":0,&"hide":0,&"iron_ore":0}
	scene.add_child(c)
	c.set_region_active(&"forest",true)
	var front: Dictionary=c.threats[0]
	var rear: Dictionary=c.threats[1]
	var blocked: Dictionary=c.threats[2]
	var distant: Dictionary=c.threats[3]
	place(front,p.position+Vector2(30,0))
	place(rear,p.position+Vector2(-30,0))
	place(blocked,p.position+Vector2(30,20))
	place(distant,p.position+Vector2(65,0))
	for target in [front,rear,blocked,distant]: c.road_claims[target.id]=1
	var wall:=StaticBody2D.new()
	wall.collision_layer=1; wall.collision_mask=0
	wall.position=p.position+Vector2(15,10)
	var hitbox:=CollisionShape2D.new()
	var rect:=RectangleShape2D.new()
	rect.size=Vector2(24,4)
	hitbox.shape=rect
	wall.add_child(hitbox); scene.add_child(wall)
	await physics_frame; await physics_frame
	expect(c._blocked(p.position,blocked.actor.position),"fixture wall not solid")
	var hp: Array=[front.hp,rear.hp,blocked.hp,distant.hp]
	expect(c.begin_special(Vector2.RIGHT),"arena sword special start")
	# Contact occurs at 0.352s, with no widened physical range or rear hit.
	c.tick(0.35)
	expect(front.hp==hp[0] and rear.hp==hp[1],"focus damage before contact")
	c.tick(0.01)
	expect(front.hp==hp[0]-4 and rear.hp==hp[1],"focused hit missed front or hit rear")
	expect(blocked.hp==hp[2] and distant.hp==hp[3],"focus reached through wall or beyond blade reach")
	expect(c.sword_focus_active() and not c.can_switch_weapon(),"focus recovery not enforced")
	c.tick(0.30)
	expect(not c.sword_focus_active(),"focus did not settle")
	# Move existing arena actors out of the way; compare normal axe and
	# special against the same actual armored enemy facing its attacker.
	wall.free()
	c.special.reset()
	for index in 4: place(c.threats[index],Vector2(1800+index*50,180))
	var armor: Dictionary=c._threat(&"arena_armor",&"forest",&"armored",p.position+Vector2(38,0))
	c.threats.append(armor)
	c._spawn(armor)
	place(armor,p.position+Vector2(38,0),Vector2.LEFT)
	await physics_frame
	expect(c.equip(&"axe"),"arena axe equip")
	c.attack(Vector2.RIGHT)
	c.tick(0.20)
	expect(armor.hp==10,"ordinary frontal axe no longer reduced by armor: "+str(armor.hp))
	# Let the ordinary animation/cooldown finish; then restore only the
	# geometry of the same still-wounded test target for the second strike.
	c.tick(0.50)
	place(armor,p.position+Vector2(38,0),Vector2.LEFT)
	place(front,p.position+Vector2(46,0))
	var front_hp: int=front.hp
	await physics_frame
	# Authentic prior active axe Q still finishes the narrow armor
	# breaker. New player Q is exercised by the hammer-specific suite.
	expect(c.special.begin(&"axe",Vector2.RIGHT,1) and c.resources.spend_stamina(28.0),"legacy axe special start")
	c.sync_special_view()
	c.sync_combat_presentation()
	c.tick(0.39)
	expect(armor.hp==10 and front.hp==front_hp,"axe breaker hit during preparation")
	c.tick(0.01)
	expect(armor.hp==6 and front.hp==front_hp,"breaker failed full 4 damage or nearest-only hit: "+str(armor.hp))
	expect(c.axe_focus_recovering() and not c.can_roll_during_attack() and not c.can_switch_weapon(),"axe focus contact did not enter committed recovery")
	c.attack(Vector2.RIGHT)
	c.tick(0.20)
	expect(armor.hp==6 and front.hp==front_hp and c.axe_focus_recovering(),"axe recovery accepted another strike")
	c.tick(0.16)
	expect(not c.axe_focus_recovering() and c.can_switch_weapon(),"axe recovery did not finish")
	print("CARLOS_SPECIAL_ARENA ",JSON.stringify({"focused_damage":4,"rear_untouched":rear.hp==hp[1],"wall_blocked":blocked.hp==hp[2],"normal_axe_damage":2,"breaker_damage":10-armor.hp}))
	scene.free(); await process_frame

func restrictions() -> void:
	var n=game()
	n.player.position=Vector2(1000,306)
	n._toggle_atlas()
	press(n)
	await step(n,1)
	expect(not n.combat.special.active() and not n.combat.sword_focus_active(),"modal special")
	n.atlas.close()
	n.armory.attach_legacy(&"sword")
	expect(n.combat.equip(&"bow"),"bow fixture")
	n._toggle_atlas()
	press(n)
	await step(n,1)
	expect(not n.combat.special.active(),"modal bow special")
	n.atlas.close()
	n.clock.hours=7.7
	n.player.position=Vector2(354,274)
	n.residents[&"salma"].unbind()
	n.residents[&"salma"].position=n.residents[&"salma"].definition.route[-1]
	n.residents[&"salma"]._waypoint=n.residents[&"salma"].definition.route.size()-1
	expect(n.armory.buy(&"oak_dagger",&"oak") and n.combat.equip(&"dagger"),"dagger fixture")
	n._toggle_atlas()
	press(n)
	await step(n,1)
	expect(not n.combat.special.active(),"modal dagger special")
	n.atlas.close()
	expect(not n.combat.begin_special(Vector2.ZERO),"invalid dagger direction committed")
	n.free(); await process_frame
	# All five conventional families now have Q. An unarmed character
	# remains unsupported; use the ordinary sale transaction to prove it.
	n=game()
	n.clock.hours=7.7
	n.player.position=Vector2(354,274)
	n.residents[&"salma"].unbind()
	n.residents[&"salma"].position=n.residents[&"salma"].definition.route[-1]
	n.residents[&"salma"]._waypoint=n.residents[&"salma"].definition.route.size()-1
	expect(n.armory.sell(&"starter_sword",&"oak") and n.combat.weapon_id==&"","unarmed special fixture")
	press(n); await step(n,1)
	expect(not n.combat.special.active() and not n.hud._special_card.visible and n.combat.resources.full(),"unarmed special charged or committed")
	n.free(); await process_frame

func run() -> void:
	release_movement()
	for rate in [1,2,4]: await timing(rate)
	await legacy_boss_disk()
	await focus_disk()
	await arena()
	await restrictions()
	release_movement()
	var proof:={"checks":checks,"errors":errors,"godot":Engine.get_version_info().string,"method":"Q input, committed normal tick, real collision/armor, shared cooldown and disk resume"}
	print("CARLOS_PLAYER_SPECIAL ",JSON.stringify(proof))
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):
			var folder:=arg.trim_prefix("--output=")
			DirAccess.make_dir_recursive_absolute(folder)
			var file:=FileAccess.open(folder.path_join("special.json"),FileAccess.WRITE)
			if file!=null: file.store_string(JSON.stringify(proof,"\t"))
	quit(0 if errors.is_empty() else 1)
