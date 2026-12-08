extends "res://verify_cave_guardian.gd"
const Hammer=preload("res://hammer_action.gd")
const Weapons=preload("res://weapons.gd")
const Actor=preload("res://actor.gd")
const Pose=preload("res://combat_pose.gd")
var observations: Array[Dictionary]=[]

func model() -> void:
	var first: Dictionary=Weapons.DATA[&"axe"]
	var second:=Hammer.finish_profile(first)
	expect(first.damage==3 and second.damage==4 and second.windup>first.windup and second.cooldown>first.cooldown,"heavy distinct second")
	expect(second.single and second.cone>first.cone and second.range<first.range and second.animation==Hammer.FINISH_DURATION,"precise contact")
	expect(Hammer.FINISH_COST>12.0 and Hammer.FINISH_LOAD_MOVE<0.55 and Hammer.FINISH_RECOVER_MOVE<0.75,"additional commitment")
	for aim in [Vector2.RIGHT,Vector2.LEFT,Vector2.UP,Vector2.DOWN,Vector2(1,1).normalized()]:
		var first_contact:=Pose.axe(&"axe_load",aim,1.0)
		var first_recovery:=Pose.axe(&"axe_recover",aim,0.0)
		var first_end:=Pose.axe(&"axe_recover",aim,1.0)
		var second_start:=Pose.axe(&"hammer_finish_load",aim,0.0)
		for key in ["hand","support_hand","body"]:
			expect(first_contact[key].distance_to(first_recovery[key])<0.001,"first contact pose continuity "+key)
			expect(first_end[key].distance_to(second_start[key])<0.001,"first-to-second pose continuity "+key)
		expect(is_equal_approx(first_end.weapon_angle,second_start.weapon_angle),"first-to-second angle continuity")
		var a:=Pose.axe(&"hammer_finish_load",aim,0.68)
		var b:=Pose.axe(&"hammer_finish_load",aim,1.0)
		var c:=Pose.axe(&"hammer_finish_recover",aim,0.0)
		var d:=Pose.axe(&"hammer_finish_recover",aim,1.0)
		expect(a.hand.y<b.hand.y and a.support_hand!=a.hand,"overhead load and contact")
		expect(b.hand.distance_to(c.hand)<0.001 and b.support_hand.distance_to(c.support_hand)<0.001 and b.body.distance_to(c.body)<0.001,"second contact pose continuity")
		expect(d.hand.is_equal_approx(Vector2(0,-11)+aim*9.0) and not d.has("hammer_landing"),"settle without Q impact ring")

func fixture() -> Dictionary:
	var scene:=Node2D.new()
	root.add_child(scene)
	var actors:=Node2D.new()
	scene.add_child(actors)
	var p:=Actor.new()
	p.role=Actor.ROLE_PLAYER
	p.position=Vector2(2300,280)
	p.hp=20; p.max_hp=20
	actors.add_child(p)
	var c:=Combat.new()
	c.player=p; c.actors=actors
	c.armory.attach_legacy(&"axe")
	c.inventory={&"gel":0,&"hide":0,&"iron_ore":0}
	scene.add_child(c)
	c.equip(&"axe")
	c.threats.clear()
	c.test_enemy_attacks=true
	c.test_enemy_motion=true
	c.test_enemy_survive=true
	return {"scene":scene,"combat":c,"player":p}

func target(c: Combat,id: StringName,point: Vector2) -> Dictionary:
	var t: Dictionary=c._threat(id,&"forest",&"goblin",point)
	c.threats.append(t)
	c._spawn(t)
	return t

func arena() -> void:
	var f:=fixture()
	var c: Combat=f.combat
	var p: Actor=f.player
	var origin:=p.position
	var front:=target(c,&"front",origin+Vector2(32,0))
	var near:=target(c,&"near",origin+Vector2(-10,28))
	var far:=target(c,&"far",origin+Vector2(-12,38))
	var outside:=target(c,&"outside",origin+Vector2(-8,46))
	await physics_frame; await physics_frame
	c.attack(Vector2.RIGHT)
	expect(c._pending_weapon==&"axe" and c.resources.state.stamina==88.0,"original first attack")
	c.attack(Vector2.DOWN)
	expect(c.hammer_buffer_aim==Vector2.DOWN and c.resources.state.stamina==88.0,"one early click accepted without cost")
	c.tick(0.19)
	expect(front.hp==7 and near.hp==7,"first no early damage")
	c.tick(0.02)
	expect(front.hp==4 and near.hp==7 and p.combat_pose().action==&"axe_recover","first side attack unchanged")
	c.attack(Vector2.DOWN)
	c.attack(Vector2.LEFT)
	expect(c.hammer_buffer_aim==Vector2.DOWN and c.resources.state.stamina==88.0 and not c.can_switch_weapon(),"one free buffered direction")
	c.tick(0.18)
	expect(not c.hammer_finish_active() and near.hp==7,"first swing and follow-through preserved")
	var before: float=c.resources.state.stamina
	c.tick(0.02)
	expect(c.hammer_finish_active() and c._pending_direction==Vector2.DOWN and c.hammer_buffer_aim==Vector2.ZERO,"second commits at visible animation end, before silent cooldown")
	expect(absf(before-c.resources.state.stamina-Hammer.FINISH_COST)<0.001 and p.combat_pose().action==&"hammer_finish_load","second pays only on commit")
	expect(not c.can_roll_during_attack() and not c.can_switch_weapon() and not c.begin_special(Vector2.UP),"committed second cannot overlap")
	c.attack(Vector2.LEFT)
	c.tick(0.31)
	expect(near.hp==7 and c.hammer_buffer_aim==Vector2.ZERO and c._pending_direction==Vector2.DOWN,"second locked direction and no early hit")
	c.tick(0.02)
	expect(near.hp==3 and far.hp==7 and outside.hp==7 and front.hp==4,"one precise stronger hit, no extra contacts")
	expect(c.hammer_stuns.is_empty() and c.goblin_poise.states.is_empty(),"normal hammer never adds stun or sword poise")
	expect(p.combat_pose().action==&"hammer_finish_recover" and not c.can_roll_during_attack(),"second recovery exposed")
	c.attack(Vector2.DOWN)
	c.tick(1.0)
	expect(c._pending_weapon==&"" and c.hammer_buffer_aim==Vector2.ZERO and not c.hammer_finish_active() and near.hp==3 and front.hp==4,"no automatic third attack")
	expect(c.can_roll_during_attack() and c.can_switch_weapon(),"freedom returns")
	observations.append({"kind":"arena","first_damage":3,"second_damage":4,"second_cost":Hammer.FINISH_COST,"second_windup":0.32,"second_cooldown":0.62*Hammer.FINISH_COOLDOWN_FACTOR})
	f.scene.free(); await process_frame

func choice_cases() -> void:
	for mode in ["no_press","poor","roll","miss","late"]:
		var f:=fixture()
		var c: Combat=f.combat
		var p: Actor=f.player
		var enemy:=target(c,&"enemy",p.position+Vector2(30,0))
		await physics_frame; await physics_frame
		if mode=="poor": c.resources.spend_stamina(80.0)
		c.attack(Vector2.RIGHT)
		c.tick(0.21)
		if mode=="late":
			c.tick(0.24)
			expect(c._effect.time_left==0.0 and c._attack_cooldown>0.0,"late press fixture in silent tail")
			c.attack(Vector2.LEFT)
			c.tick(1.0/60.0)
			expect(c.hammer_finish_active() and c._pending_direction==Vector2.LEFT and enemy.hp==4,"late click commits next tick")
			c.tick(1.0)
			expect(enemy.hp==4 and c.hammer_buffer_aim==Vector2.ZERO,"late click misses correctly, no replay")
			f.scene.free(); await process_frame
			continue
		if mode!="no_press": c.attack(Vector2.LEFT if mode=="miss" else Vector2.RIGHT)
		if mode=="roll":
			expect(c.can_roll_during_attack(),"first allows roll")
			c.commit_roll_cancel()
		c.tick(0.42)
		if mode=="miss":
			expect(c.hammer_finish_active(),"deliberate second can miss")
			c.tick(0.33)
			expect(enemy.hp==4 and c.hammer_stuns.is_empty(),"miss does not auto-target")
		else:
			expect(not c.hammer_finish_active() and c._pending_weapon==&"" and enemy.hp==4,"optional second rejected or cancelled: "+mode)
		c.tick(1.0)
		expect(enemy.hp==4 and c.hammer_buffer_aim==Vector2.ZERO,"no late replay: "+mode)
		f.scene.free(); await process_frame

func press(n: Node,keycode: int) -> void:
	var key:=InputEventKey.new()
	key.physical_keycode=keycode
	key.pressed=true
	n._unhandled_input(key)

func click(n: Node,aim: Vector2) -> void:
	var event:=InputEventMouseButton.new()
	event.button_index=MOUSE_BUTTON_LEFT
	event.pressed=true
	var point: Vector2=n.player.position+Vector2(0,-12)+aim*80.0
	event.position=n.get_canvas_transform()*point
	n._unhandled_input(event)

func disk(rate: int) -> void:
	var n=game()
	n.armory.grant_test_weapons()
	expect(n.combat.equip(&"axe"),"real test hammer")
	n.stream.ensure_region(&"hollow")
	n.player.position=Cave.OUTSIDE_PORTAL
	n._interact(); await step(n,2)
	n.clock.rate=rate
	var g: Dictionary=n.combat.threats[4]
	n.player.position=g.actor.position+Vector2(0,32)
	n.player.facing=Vector2.UP
	n.combat.test_enemy_motion=true
	n.combat.test_enemy_attacks=true
	n.combat.test_enemy_survive=true
	var hp: int=g.hp
	click(n,Vector2.UP)
	await step(n,6)
	expect(g.hp==hp and n.player.combat_pose().action==&"axe_load","actual mouse first preparing x"+str(rate))
	click(n,Vector2.UP)
	await step(n,1)
	expect(n.combat.hammer_buffer_aim.is_equal_approx(Vector2.UP),"actual second mouse press accepted during windup")
	await step(n,7)
	expect(g.hp==hp-3 and n.player.combat_pose().action==&"axe_recover","actual input first hit x"+str(rate))
	if rate==1:
		var before: Dictionary=n._snapshot.capture(n)
		n=await roundtrip(n,"hammer-uncommitted-buffer")
		expect(n._snapshot.capture(n)==before and n.combat.hammer_buffer_aim==Vector2.ZERO,"save discards uncommitted input")
		g=n.combat.threats[4]
		n.combat.test_enemy_motion=true; n.combat.test_enemy_attacks=true; n.combat.test_enemy_survive=true
		click(n,Vector2.UP); await step(n,1)
		expect(n.combat.hammer_buffer_aim.is_equal_approx(Vector2.UP),"fresh mouse input can requeue after reload")
	var waited:=0
	for i in range(15):
		if n.combat.hammer_finish_active(): break
		expect(n.player.combat_pose().action==&"axe_recover","no idle frame inside requested chain")
		await step(n,1)
		waited+=1
	expect(n.combat.hammer_finish_active() and n.player.combat_pose().action==&"hammer_finish_load" and waited<=11,"two mouse clicks, second begins at visible boundary")
	if not n.combat.hammer_finish_active():
		n.free(); await process_frame; return
	var origin: Vector2=n.player.position
	Input.action_press(&"move_right")
	await step(n,6)
	Input.action_release(&"move_right")
	var travel: float=n.player.position.distance_to(origin)
	expect(absf(travel-6.0*n.progression.walk_speed()*Hammer.FINISH_LOAD_MOVE/60.0)<0.2 and n.player.facing.is_equal_approx(Vector2.UP),"second slower movement x"+str(rate))
	var pose: Dictionary=n.player.combat_pose()
	var committed: Dictionary=n._snapshot.capture(n)
	expect(n._snapshot.validate(committed).ok,"valid committed save")
	if rate==1:
		var bad: Dictionary=committed.duplicate(true)
		bad.combat.pending_direction=Vector2.RIGHT
		expect(not n._snapshot.validate(bad).ok,"mismatched aim rejected")
		bad=committed.duplicate(true); bad.combat.pending_time+=0.02
		expect(not n._snapshot.validate(bad).ok,"mismatched contact clock rejected")
		n=await roundtrip(n,"hammer-committed-second")
		expect(n._snapshot.capture(n)==committed and n.player.combat_pose()==pose,"active second exact pose")
		g=n.combat.threats[4]
		n.combat.test_enemy_motion=true; n.combat.test_enemy_attacks=true; n.combat.test_enemy_survive=true
	await step(n,12)
	expect(g.hp==hp-3,"no early second after restore")
	await step(n,2)
	expect(g.hp==1 and n.player.combat_pose().action==&"hammer_finish_recover" and n.combat.hammer_stuns.is_empty(),"real second contact with enemy floor")
	if rate==1:
		var after: Dictionary=n._snapshot.capture(n)
		n=await roundtrip(n,"hammer-second-recovery")
		expect(n._snapshot.capture(n)==after and n.player.combat_pose().action==&"hammer_finish_recover","postcontact restore")
		g=n.combat.threats[4]
		n.combat.test_enemy_motion=true; n.combat.test_enemy_attacks=true; n.combat.test_enemy_survive=true
	await step(n,70)
	expect(g.hp==1 and n.combat.can_switch_weapon() and n.combat.hammer_buffer_aim==Vector2.ZERO and n.world_audit().valid and n._snapshot.validate(n._snapshot.capture(n)).ok,"no third, world/save valid")
	observations.append({"kind":"disk","rate":rate,"load_travel":travel,"enemy_hp":g.hp})
	n.free(); await process_frame

func run() -> void:
	model()
	await arena()
	await choice_cases()
	for rate in [1,2,4]: await disk(rate)
	var proof: Dictionary={"checks":checks,"errors":errors,"observations":observations,"scope":"optional two-hit chain, early/mid/late click acceptance, no idle frame, pose continuity, costs, locked single target, no ordinary stun, miss/roll/poor stamina, actual mouse events and disk resume at world speeds"}
	print("CARLOS_HAMMER_COMBO ",JSON.stringify(proof))
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):
			var folder:=arg.trim_prefix("--output=")
			DirAccess.make_dir_recursive_absolute(folder)
			var file:=FileAccess.open(folder.path_join("hammer-combo.json"),FileAccess.WRITE)
			if file!=null: file.store_string(JSON.stringify(proof,"\t"))
	quit(0 if errors.is_empty() else 1)
