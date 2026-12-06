extends "res://verify_cave_guardian.gd"
const Special = preload("res://player_special.gd")
const Actor = preload("res://actor.gd")

func release_movement() -> void:
	for action in [&"move_left",&"move_right",&"move_up",&"move_down",&"run"]:
		Input.action_release(action)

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
	Input.action_press(&"move_right")
	press(n)
	await step(n,1)
	release_movement()
	expect(n.combat.special.active() and n.player.special_family==&"sword" and n.hud._special_card.visible,"Q not committed x"+str(rate))
	expect(n.combat.special.state.direction==Vector2.RIGHT,"Q direction not locked")
	Input.action_press(&"move_left")
	press(n,KEY_V); press(n,KEY_F); press(n)
	n._attack_pending=true
	n._attack_direction=Vector2.LEFT
	n._interact_pending=true
	await step(n,19)
	expect(n.player.position==origin and n.player.facing==Vector2.RIGHT and n.combat.special.active(),"windup moved or turned")
	expect(not n.dodge.active() and not n.combat.guard.active() and n.combat._attack_cooldown==0.0,"defence or regular attack overlapped")
	expect(not n.combat.can_switch_weapon(),"switch permitted during windup")
	await step(n,1)
	release_movement()
	expect(not n.combat.special.active() and n.player.special_family==&"" and absf(n.combat.special.state.cooldown-2.65)<0.00001,"wrong impact time x"+str(rate))
	var cooldown: float=n.combat.special.state.cooldown
	# Legacy armory fixture supplies conserved existing pieces only to this test.
	n.armory.attach_legacy(&"sword")
	expect(n.combat.equip(&"axe"),"axe equip fixture")
	expect(n.combat.special.state.cooldown==cooldown,"equip reset shared cooldown")
	press(n)
	await step(n,1)
	expect(not n.combat.special.active() and n.hud._special_label.text.contains("كاسر الدرع"),"Q cooldown bypass after switch")
	n._open_session_menu()
	var paused: Dictionary=n._snapshot.capture(n)
	await step(n,5)
	expect(n._snapshot.capture(n)==paused,"pause advanced special")
	n._resume_session()
	await step(n,158)
	expect(n.combat.special.state==Special.idle() and not n._snapshot.capture(n).extensions.has(&"special") and n.hud._special_bar.value==1.0,"shared cooldown not canonical")
	expect(n.world_audit().valid,"special changed world ledger")
	print("CARLOS_SPECIAL_RATE ",JSON.stringify({"rate":rate,"sword_windup":0.35,"shared_cooldown":3.0}))
	n.free(); await process_frame

func boss_disk() -> void:
	var n=game()
	n.stream.ensure_region(&"hollow")
	n.player.position=Cave.OUTSIDE_PORTAL
	n._interact()
	await step(n,2)
	n.player.position=Cave.GUARDIAN_HOME+Vector2(36,0)
	await step(n,1)
	var t: Dictionary=guardian(n)
	var hp: int=t.hp
	# Face the other way: the sword's full circle still reaches the boss.
	n.player.facing=Vector2.RIGHT
	press(n)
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
	expect(n.world_audit().valid and n._snapshot.validate(n._snapshot.capture(n)).ok,"special damaged ownership or save")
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
	place(front,p.position+Vector2(44,0))
	place(rear,p.position+Vector2(-44,0))
	place(blocked,p.position+Vector2(0,40))
	place(distant,p.position+Vector2(0,-65))
	var wall:=StaticBody2D.new()
	wall.collision_layer=1; wall.collision_mask=0
	wall.position=p.position+Vector2(0,20)
	var hitbox:=CollisionShape2D.new()
	var rect:=RectangleShape2D.new()
	rect.size=Vector2(24,4)
	hitbox.shape=rect
	wall.add_child(hitbox); scene.add_child(wall)
	await physics_frame; await physics_frame
	expect(c._blocked(p.position,blocked.actor.position),"fixture wall not solid")
	var hp: Array=[front.hp,rear.hp,blocked.hp,distant.hp]
	expect(c.begin_special(Vector2.RIGHT),"arena sword special start")
	# Resolve at the committed tick before ordinary enemy movement.
	c.tick(0.35)
	expect(front.hp==hp[0]-2 and rear.hp==hp[1]-2,"circle missed front or rear")
	expect(blocked.hp==hp[2] and distant.hp==hp[3],"circle reached through wall or beyond radius")
	expect(not c.special.active(),"circle did not settle")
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
	expect(c.begin_special(Vector2.RIGHT),"axe special start")
	c.tick(0.40)
	expect(armor.hp==6 and front.hp==front_hp,"breaker failed full 4 damage or nearest-only hit: "+str(armor.hp))
	print("CARLOS_SPECIAL_ARENA ",JSON.stringify({"circle_targets":2,"wall_blocked":blocked.hp==hp[2],"normal_axe_damage":2,"breaker_damage":10-armor.hp}))
	scene.free(); await process_frame

func restrictions() -> void:
	var n=game()
	n.player.position=Vector2(1000,306)
	n._toggle_atlas()
	press(n)
	await step(n,1)
	expect(not n.combat.special.active(),"modal special")
	n.atlas.close()
	n.armory.attach_legacy(&"sword")
	expect(n.combat.equip(&"bow"),"bow fixture")
	press(n)
	await step(n,1)
	expect(not n.combat.special.active() and not n.hud._special_card.visible,"unimplemented family special")
	n.free(); await process_frame

func run() -> void:
	release_movement()
	for rate in [1,2,4]: await timing(rate)
	await boss_disk()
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
