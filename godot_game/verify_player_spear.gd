extends "res://verify_cave_guardian.gd"
const Pose=preload("res://combat_pose.gd")
const Special=preload("res://player_special.gd")
const Spear=preload("res://spear_action.gd")
const Actor=preload("res://actor.gd")
const Growth=preload("res://progression.gd")
var observations: Array[Dictionary]=[]

func press(n: Node,code: int) -> void:
	var key:=InputEventKey.new()
	key.physical_keycode=code
	key.pressed=true
	n._unhandled_input(key)

func buy_spear(n: Node) -> bool:
	n.clock.hours=7.7
	n.player.position=Vector2(354,274)
	n.residents[&"salma"].unbind()
	n.residents[&"salma"].position=n.residents[&"salma"].definition.route[-1]
	n.residents[&"salma"]._waypoint=n.residents[&"salma"].definition.route.size()-1
	return n.armory.buy(&"oak_spear",&"oak") and n.combat.equip(&"spear")

func timing(rate: int) -> void:
	var n=game()
	expect(buy_spear(n),"legal spear purchase and equip")
	n.clock.rate=rate
	n.player.position=Vector2(1000,306)
	n.player.facing=Vector2.RIGHT
	await step(n,2)
	var origin: Vector2=n.player.position
	press(n,KEY_SPACE)
	Input.action_press(&"move_left"); Input.action_press(&"run")
	await step(n,6)
	Input.action_release(&"move_left"); Input.action_release(&"run")
	var pose: Dictionary=n.player.combat_pose()
	var normal_distance: float=origin.x-n.player.position.x
	expect(pose.action==&"spear_load" and pose.has("support_hand") and pose.weapon_angle==0.0,"linear load")
	expect(n.combat._pending_weapon==&"spear" and n.player.facing==Vector2.RIGHT and not n.player.running,"normal aim/sprint lock")
	expect(absf(normal_distance-6.0*n.progression.walk_speed()*0.80/60.0)<0.2,"normal movement")
	expect(is_equal_approx(n.combat.resources.state.stamina,91.0),"normal spear cost")
	if rate==1:
		var saved: Dictionary=n._snapshot.capture(n)
		n=await roundtrip(n,"08e2c-spear-normal")
		expect(n._snapshot.capture(n)==saved and n.player.combat_pose()==pose,"normal load restore")
	press(n,KEY_V); press(n,KEY_Q); press(n,KEY_SPACE)
	await step(n,1)
	expect(n.combat._pending_weapon==&"spear" and not n.combat.special.active() and not n.dodge.active(),"normal commitment bypass")
	expect(not n.combat.spear_buffer_aim.is_zero_approx(),"second press buffered without early cost")
	n.combat.discard_spear_buffer()
	await step(n,1)
	expect(n.combat._pending_weapon==&"" and n.player.combat_pose().action==&"spear_recover","normal contact tick")
	expect(is_equal_approx(n.combat.resources.state.stamina,91.0),"normal double charge")
	await step(n,180)
	expect(n.combat.resources.full() and n.player.combat_pose().action==Pose.IDLE,"normal recovery")
	n.player.facing=Vector2.RIGHT
	origin=n.player.position
	press(n,KEY_Q); await step(n,1)
	expect(n.combat.special.active() and is_equal_approx(n.combat.resources.state.stamina,82.0),"Q cost")
	expect(n.hud._special_label.text.contains("طعنات متتابعة"),"Q HUD")
	Input.action_press(&"move_left"); Input.action_press(&"run")
	press(n,KEY_SPACE); press(n,KEY_V); press(n,KEY_Q)
	await step(n,7)
	Input.action_release(&"move_left"); Input.action_release(&"run")
	pose=n.player.combat_pose()
	expect(pose.action==&"spear_flurry" and pose.spear_focused and pose.hand.x<2.0,"focused linear load")
	expect(absf(origin.x-n.player.position.x-7.0*n.progression.walk_speed()*Spear.MOVE_FACTOR/60.0)<0.2 and not n.dodge.active() and n.combat.special.state.direction==Vector2.RIGHT and n.player.facing==Vector2.RIGHT and not n.player.running,"Q walking with locked aim")
	expect(is_equal_approx(n.combat.resources.state.stamina,82.0) and not n.combat.can_switch_weapon(),"Q duplicate cost or switch")
	if rate==1:
		var saved: Dictionary=n._snapshot.capture(n)
		n=await roundtrip(n,"08e2c-spear-focus")
		expect(n._snapshot.capture(n)==saved and n.player.combat_pose()==pose,"Q load restore")
	await step(n,13)
	expect(n.combat.special.spear_active(),"early focused contact")
	await step(n,1)
	expect(n.combat.special.spear_active() and n.player.combat_pose().action==&"spear_flurry","first contact retains committed flurry")
	await step(n,25)
	pose=n.player.combat_pose()
	expect(n.combat.spear_focus_recovering() and not n.combat.special.active() and pose.action==&"spear_focus_recover" and pose.hand.x>30.0,"Q contact pose")
	expect(is_equal_approx(n.combat._attack_cooldown,Special.SPEAR_RECOVERY),"Q recovery clock")
	if rate==1:
		var saved: Dictionary=n._snapshot.capture(n)
		n=await roundtrip(n,"08e2c-spear-recovery")
		expect(n._snapshot.capture(n)==saved and n.player.combat_pose()==pose,"Q recovery restore")
	origin=n.player.position
	Input.action_press(&"move_left"); Input.action_press(&"run")
	press(n,KEY_SPACE); press(n,KEY_Q)
	await step(n,6)
	Input.action_release(&"move_left"); Input.action_release(&"run")
	var recover_distance: float=origin.x-n.player.position.x
	expect(absf(recover_distance-6.0*n.progression.walk_speed()*0.80/60.0)<0.2 and not n.player.running and n.player.facing==Vector2.RIGHT,"Q recovery walking")
	var expected_stamina:=82.0+(53.0/60.0-0.60)*20.0
	expect(absf(n.combat.resources.state.stamina-expected_stamina)<0.05 and not n.combat.can_switch_weapon(),"Q recovery attack or switch")
	# Unlike the heavy axe, allow a funded roll after spear contact.
	# The original cooldown must remain; no refund or repeated hit.
	press(n,KEY_V); await step(n,1)
	expect(n.dodge.active() and absf(n.combat.resources.state.stamina-(expected_stamina-18.0))<0.05,"post-contact escape not funded correctly")
	expect(n.combat._attack_cooldown>0.0 and n.player.combat_pose().roll,"roll bypassed attack recovery")
	await step(n,180)
	expect(n.combat.resources.full() and n.combat.can_switch_weapon() and n.world_audit().valid,"recovery or world audit")
	observations.append({"rate":rate,"normal_draw_displacement":normal_distance,"focus_recovery_displacement":recover_distance,"normal_cost":9,"focus_cost":18})
	n.free(); await process_frame

func place(t: Dictionary,position: Vector2) -> void:
	t.actor.position=position
	t.position=position

func settle(c: Node) -> void:
	for i in 190: c.tick(1.0/60.0)

func legacy_q(c: Node,aim: Vector2) -> bool:
	if not c.special.begin(&"spear",aim,1): return false
	if not c.resources.spend_stamina(18.0): return false
	c.player.facing=aim
	c.sync_special_view()
	c.sync_combat_presentation()
	return true

func arena() -> void:
	# Isolated collision fixture, no save/economy grant. Runtime ownership
	# checks are still exercised; the actual shop is tested above.
	var scene:=Node2D.new()
	root.add_child(scene)
	var actors:=Node2D.new(); scene.add_child(actors)
	var p:=Actor.new()
	p.role=Actor.ROLE_PLAYER
	p.position=Vector2(2400,300)
	p.hp=20; p.max_hp=20
	actors.add_child(p)
	var c:=Combat.new()
	c.player=p; c.actors=actors
	c.armory.state.owners[&"oak_spear"]=&"player"
	c.armory.state.equipped=&"oak_spear"; c.weapon_id=&"spear"
	c.inventory={&"gel":0,&"hide":0,&"iron_ore":0}
	c.progression=Growth.new()
	c.progression.armory=c.armory
	c.progression.initialize(c.threats)
	scene.add_child(c)
	c.set_region_active(&"forest",true)
	for i in 4:
		place(c.threats[i],Vector2(2000+i*40,150))
		c.road_claims[c.threats[i].id]=1
	var near: Dictionary=c.threats[0]
	var far: Dictionary=c.threats[1]
	var side: Dictionary=c.threats[2]
	place(near,p.position+Vector2(45,0))
	place(far,p.position+Vector2(76,0))
	place(side,p.position+Vector2(58,18))
	var wall:=StaticBody2D.new()
	wall.collision_layer=1; wall.collision_mask=0
	wall.position=p.position+Vector2(22,0)
	var shape:=CollisionShape2D.new()
	var rect:=RectangleShape2D.new(); rect.size=Vector2(4,60)
	shape.shape=rect; wall.add_child(shape); scene.add_child(wall)
	await physics_frame; await physics_frame
	expect(legacy_q(c,Vector2.RIGHT),"wall Q")
	c.tick(0.31)
	expect(near.hp==6 and far.hp==10 and side.hp==4,"early Q damage")
	c.tick(0.01)
	expect(near.hp==6 and far.hp==10 and side.hp==4 and c.progression.state.masteries[&"spear"].xp==0,"wall or miss awarded damage/mastery")
	wall.free(); await physics_frame; await physics_frame
	settle(c)
	expect(legacy_q(c,Vector2.RIGHT),"near Q")
	c.tick(0.32)
	expect(near.hp==3 and far.hp==10 and side.hp==4,"near focused thrust not 3 or hit multiple targets")
	expect(c.progression.state.masteries[&"spear"].xp==30,"near mastery attribution")
	settle(c)
	place(near,p.position+Vector2(-45,0))
	place(side,p.position+Vector2(80,22))
	await physics_frame; await physics_frame
	c.attack(Vector2.RIGHT)
	c.tick(0.13)
	expect(far.hp==10 and side.hp==4,"normal spear exceeded range")
	settle(c)
	expect(legacy_q(c,Vector2.RIGHT),"tip Q")
	c.tick(0.32)
	expect(far.hp==6 and near.hp==3 and side.hp==4,"tip damage 4, nearest-only or aim incorrect")
	expect(c.progression.state.masteries[&"spear"].xp==70 and c.progression.state.encounters[far.id].player_damage==4,"tip damage not credited exactly")
	settle(c)
	place(far,p.position+Vector2(86,0))
	# This target is in distance but outside the narrow focused cone.
	place(side,p.position+Vector2(55,20))
	await physics_frame; await physics_frame
	expect(legacy_q(c,Vector2.RIGHT),"range and cone miss")
	c.tick(0.32)
	expect(far.hp==6 and side.hp==4 and near.hp==3 and c.progression.state.masteries[&"spear"].xp==70,"focused range/cone or rear rejection")
	observations.append({"near_damage":6-near.hp,"tip_damage":10-far.hp,"side_untouched":side.hp==4,"mastery_xp":c.progression.state.masteries[&"spear"].xp})
	scene.free(); await process_frame

func model_flurry() -> void:
	var model:=Special.new()
	expect(model.begin(&"spear",Vector2.RIGHT,Spear.VERSION) and Special.validate(model.state),"new committed spear")
	expect(model.advance(0.27).is_empty(),"no early contact")
	expect(model.advance(0.01).get("hits",[])==[1],"first contact")
	expect(model.advance(0.16).get("hits",[])==[2],"second contact")
	expect(model.advance(0.16).get("hits",[])==[3] and not model.active(),"third contact")
	expect(model.advance(1.0).is_empty(),"no repeat")
	model.reset()
	expect(model.begin(&"spear",Vector2.RIGHT,Spear.VERSION),"large-delta start")
	expect(model.advance(0.60).get("hits",[])==[1,2,3],"historical v3 large-delta contacts all once")
	model.reset()
	expect(model.begin(&"spear",Vector2.RIGHT,Spear.SLOW_VERSION) and Special.validate(model.state),"new v4 slow commitment")
	expect(model.advance(0.36).is_empty(),"no early v4 contact")
	expect(model.advance(0.004).get("hits",[])==[1],"v4 first contact")
	expect(model.advance(0.208).get("hits",[])==[2],"v4 second contact")
	expect(model.advance(0.208).get("hits",[])==[3] and not model.active(),"v4 third contact")
	model.reset()
	expect(model.begin(&"spear",Vector2.RIGHT,Spear.SLOW_VERSION),"v4 large-delta start")
	expect(model.advance(0.78).get("hits",[])==[1,2,3],"v4 all contacts exactly once")
	for aim in [Vector2.RIGHT,Vector2.LEFT,Vector2.UP,Vector2.DOWN,Vector2(1,1).normalized()]:
		var first:=Pose.spear(&"spear_flurry",aim,0.28/Spear.DURATION)
		var retract:=Pose.spear(&"spear_flurry",aim,0.345/Spear.DURATION)
		var second:=Pose.spear(&"spear_flurry",aim,0.44/Spear.DURATION)
		var third:=Pose.spear(&"spear_flurry",aim,1.0)
		var recovery:=Pose.spear(&"spear_focus_recover",aim,0.0)
		expect((first.hand-retract.hand).dot(aim)>20.0 and (second.hand-retract.hand).dot(aim)>20.0,"separate thrusts and withdrawal")
		for key in ["hand","support_hand","body"]:
			expect(third[key].distance_to(recovery[key])<0.001,"flurry final pose continuity "+key)
	expect(not Spear.can_bleed(&"guardian") and not Spear.can_bleed(&"slime") and not Spear.can_bleed(&"armored"),"provisional bleed immunity")

func flurry_disk(rate: int) -> void:
	var n=game()
	n.armory.grant_test_weapons()
	expect(n.combat.equip(&"spear"),"real spear test kit")
	n.stream.ensure_region(&"hollow")
	n.player.position=Cave.OUTSIDE_PORTAL
	n._interact(); await step(n,2)
	n.clock.rate=rate
	var enemy: Dictionary=n.combat.threats[4]
	n.player.position=enemy.actor.position+Vector2(0,32)
	n.player.facing=Vector2.UP
	n.combat.test_enemy_motion=true
	n.combat.test_enemy_attacks=true
	n.combat.test_enemy_survive=true
	var hp: int=enemy.hp
	press(n,KEY_Q); await step(n,21)
	expect(enemy.hp==hp and n.combat.spear_bleeds.is_empty(),"no damage before first x"+str(rate))
	await step(n,1)
	expect(enemy.hp==hp-1 and n.combat.special.spear_active() and is_equal_approx(float(n.combat.spear_bleeds.get(enemy.id,0.0)),Spear.BLEED_DURATION),"first real thrust plus bleed")
	if rate==1:
		var saved: Dictionary=n._snapshot.capture(n)
		expect(n._snapshot.validate(saved).ok,"active flurry and bleed valid")
		var bad: Dictionary=saved.duplicate(true)
		bad.extensions.spear_bleeds[enemy.id]=2.0
		expect(not n._snapshot.validate(bad).ok,"reject overlong bleed")
		bad=saved.duplicate(true); bad.extensions.special.family=&"bow"
		expect(not n._snapshot.validate(bad).ok,"reject wrong flurry family")
		n=await roundtrip(n,"spear-first-contact")
		enemy=n.combat.threats[4]
		n.combat.test_enemy_motion=true
		n.combat.test_enemy_attacks=true
		n.combat.test_enemy_survive=true
		expect(enemy.hp==hp-1 and enemy.actor.spear_bleed_remaining>0.0 and n._snapshot.capture(n)==saved,"resume first contact without replay")
	await step(n,12)
	expect(enemy.hp==hp-1,"second not early")
	await step(n,1)
	expect(enemy.hp==hp-2 and float(n.combat.spear_bleeds.get(enemy.id,0.0))<Spear.BLEED_DURATION,"second contact no bleed refresh")
	await step(n,12)
	expect(enemy.hp==hp-4 and not n.combat.special.active() and n.combat.spear_focus_recovering(),"third stronger contact")
	await step(n,19)
	expect(enemy.hp==hp-4,"no premature periodic damage")
	await step(n,1)
	expect(enemy.hp==hp-5,"first periodic point")
	if rate==1:
		var after: Dictionary=n._snapshot.capture(n)
		n=await roundtrip(n,"spear-first-bleed-tick")
		enemy=n.combat.threats[4]
		n.combat.test_enemy_motion=true
		n.combat.test_enemy_attacks=true
		n.combat.test_enemy_survive=true
		expect(n._snapshot.capture(n)==after and enemy.hp==hp-5,"periodic save no replay")
	await step(n,45)
	expect(enemy.hp==maxi(1,hp-6) and n.combat.spear_bleeds.is_empty() and enemy.actor.spear_bleed_remaining==0.0,"second and final periodic point")
	await step(n,150)
	expect(enemy.hp==maxi(1,hp-6) and n.world_audit().valid and n._snapshot.validate(n._snapshot.capture(n)).ok,"bounded bleed and valid accounting")
	observations.append({"rate":rate,"direct_damage":4,"periodic_damage":hp-4-enemy.hp,"total_damage":hp-enemy.hp})
	n.free(); await process_frame

func flurry_geometry() -> void:
	var scene:=Node2D.new(); root.add_child(scene)
	var actors:=Node2D.new(); scene.add_child(actors)
	var p:=Actor.new()
	p.role=Actor.ROLE_PLAYER; p.position=Vector2(2400,300); p.hp=20; p.max_hp=20
	actors.add_child(p)
	var c:=Combat.new()
	c.player=p; c.actors=actors
	c.armory.state.owners[&"oak_spear"]=&"player"
	c.armory.state.equipped=&"oak_spear"; c.weapon_id=&"spear"
	c.inventory={&"gel":0,&"hide":0,&"iron_ore":0}
	scene.add_child(c)
	c.threats.clear()
	c.test_enemy_attacks=true; c.test_enemy_motion=true
	var front: Dictionary=c._threat(&"test_front",&"forest",&"bear",p.position+Vector2(50,0))
	var rear: Dictionary=c._threat(&"test_rear",&"forest",&"wolf",p.position+Vector2(-50,0))
	var stone: Dictionary=c._threat(&"test_stone",&"forest",&"guardian",p.position+Vector2(75,0))
	for target in [front,rear,stone]:
		c.threats.append(target); c._spawn(target)
	await physics_frame; await physics_frame
	var wall:=StaticBody2D.new()
	wall.collision_layer=1; wall.collision_mask=0
	wall.position=p.position+Vector2(22,0)
	var shape:=CollisionShape2D.new()
	var rect:=RectangleShape2D.new(); rect.size=Vector2(4,60)
	shape.shape=rect; wall.add_child(shape); scene.add_child(wall)
	await physics_frame; await physics_frame
	expect(c.begin_special(Vector2.RIGHT),"new wall Q")
	c.tick(0.78)
	expect(front.hp==10 and stone.hp==18 and rear.hp==6 and c.spear_bleeds.is_empty(),"all three blocked by wall")
	wall.free(); await physics_frame; await physics_frame
	settle(c)
	expect(c.begin_special(Vector2.RIGHT),"new independent contact Q")
	c.tick(0.364)
	expect(front.hp==9 and stone.hp==18 and rear.hp==6 and c.spear_bleeds.has(front.id),"nearest single target")
	place(front,p.position+Vector2(0,80))
	c.tick(0.208)
	expect(front.hp==9 and stone.hp==17 and c.spear_bleeds.size()==1,"second reevaluates physical position, boss immune")
	c.tick(0.208)
	expect(stone.hp==14 and rear.hp==6,"tip finisher, rear untouched")
	c.clear_spear_bleed(front.id)
	expect(c.spear_bleeds.is_empty() and front.actor.spear_bleed_remaining==0.0,"clear presentation and status")
	settle(c)
	place(front,p.position+Vector2(76,0))
	place(stone,p.position+Vector2(100,0))
	await physics_frame; await physics_frame
	var before: int=front.hp
	c.attack(Vector2.RIGHT)
	c.tick(0.12)
	expect(front.hp==before,"first thrust cannot reach 76")
	c.attack(Vector2.RIGHT)
	c.tick(0.18)
	expect(c.spear_finish_active() and c._pending_weapon==&"spear","second starts at visible end")
	c.attack(Vector2.LEFT)
	c.tick(0.19)
	expect(front.hp==before-3 and rear.hp==6 and c.spear_bleeds.is_empty(),"second reaches 76, single target, no bleed or third")
	settle(c)
	expect(front.hp==before-3 and c.spear_buffer_aim==Vector2.ZERO,"no automatic third")
	scene.free(); await process_frame

func click(n: Node,aim: Vector2) -> void:
	var event:=InputEventMouseButton.new()
	event.button_index=MOUSE_BUTTON_LEFT
	event.pressed=true
	event.position=n.get_canvas_transform()*(n.player.position+Combat.AIM_OFFSET+aim*100.0)
	n._unhandled_input(event)

func combo_disk(rate: int) -> void:
	var n=game()
	n.armory.grant_test_weapons()
	expect(n.combat.equip(&"spear"),"combo owned spear")
	n.stream.ensure_region(&"hollow")
	n.player.position=Cave.OUTSIDE_PORTAL
	n._interact(); await step(n,2)
	n.clock.rate=rate
	var enemy: Dictionary=n.combat.threats[4]
	n.player.position=enemy.actor.position+Vector2(0,32)
	n._activate_player_camera()
	n.combat.test_enemy_motion=true; n.combat.test_enemy_attacks=true; n.combat.test_enemy_survive=true
	var hp: int=enemy.hp
	click(n,Vector2.UP); await step(n,4)
	expect(enemy.hp==hp,"first not early")
	click(n,Vector2.UP); await step(n,1)
	expect(n.combat.spear_buffer_aim.dot(Vector2.UP)>0.99 and is_equal_approx(n.combat.resources.state.stamina,91.0),"early second queued free")
	await step(n,3)
	expect(enemy.hp==hp-2,"first actual contact")
	if rate==1:
		var queued: Dictionary=n._snapshot.capture(n)
		n=await roundtrip(n,"spear-uncommitted-second")
		enemy=n.combat.threats[4]
		n.combat.test_enemy_motion=true; n.combat.test_enemy_attacks=true; n.combat.test_enemy_survive=true
		expect(n._snapshot.capture(n)==queued and n.combat.spear_buffer_aim==Vector2.ZERO,"no saved input")
		click(n,Vector2.UP); await step(n,1)
	var waited:=0
	for i in range(12):
		if n.combat.spear_finish_active(): break
		expect(n.player.combat_pose().action==&"spear_recover","no idle gap inside requested chain")
		await step(n,1)
		waited+=1
	expect(n.combat.spear_finish_active() and n.player.combat_pose().action==&"spear_finish_load" and waited<=10,"two clicks chain immediately")
	if not n.combat.spear_finish_active():
		n.free(); await process_frame; return
	expect(is_equal_approx(n.combat.resources.state.stamina,80.0),"second costs exactly 11")
	var origin: Vector2=n.player.position
	Input.action_press(&"move_down")
	click(n,Vector2.RIGHT); await step(n,4)
	Input.action_release(&"move_down")
	expect(n.player.position.y>origin.y and n.player.facing.dot(Vector2.UP)>0.99 and n.combat.spear_buffer_aim==Vector2.ZERO,"retreat and no retarget/third")
	if rate==1:
		var committed: Dictionary=n._snapshot.capture(n)
		var bad: Dictionary=committed.duplicate(true)
		bad.combat.pending_direction=Vector2.RIGHT
		expect(not n._snapshot.validate(bad).ok,"forged committed second direction")
		bad=committed.duplicate(true); bad.combat.pending_time+=0.01
		expect(not n._snapshot.validate(bad).ok,"forged committed clock")
		var pose: Dictionary=n.player.combat_pose()
		n=await roundtrip(n,"spear-committed-second")
		enemy=n.combat.threats[4]
		n.combat.test_enemy_motion=true; n.combat.test_enemy_attacks=true; n.combat.test_enemy_survive=true
		expect(n._snapshot.capture(n)==committed and n.player.combat_pose()==pose,"exact committed pose and cost")
	await step(n,6)
	expect(enemy.hp==hp-2,"second not early")
	await step(n,1)
	expect(enemy.hp==hp-5 and n.player.combat_pose().action==&"spear_finish_recover" and n.combat.spear_bleeds.is_empty(),"second contact no bleed")
	if rate==1:
		var after: Dictionary=n._snapshot.capture(n)
		n=await roundtrip(n,"spear-second-recovery")
		enemy=n.combat.threats[4]
		n.combat.test_enemy_motion=true; n.combat.test_enemy_attacks=true; n.combat.test_enemy_survive=true
		expect(n._snapshot.capture(n)==after,"second contact save no replay")
	await step(n,180)
	expect(enemy.hp==hp-5 and n.combat.resources.full() and n.combat.can_switch_weapon() and n.world_audit().valid,"exactly two contacts and recovery")
	n.free(); await process_frame

func combo_pose() -> void:
	for aim in [Vector2.RIGHT,Vector2.UP,Vector2.LEFT,Vector2.DOWN]:
		var first:=Pose.spear(&"spear_recover",aim,1.0)
		var start:=Pose.spear(&"spear_finish_load",aim,0.0)
		var contact:=Pose.spear(&"spear_finish_load",aim,1.0)
		var recovery:=Pose.spear(&"spear_finish_recover",aim,0.0)
		for key in ["hand","support_hand","body"]:
			expect(first[key].distance_to(start[key])<0.001,"ordinary join "+key)
			expect(contact[key].distance_to(recovery[key])<0.001,"extended contact join "+key)
		expect((contact.hand-first.hand).dot(aim)>25.0,"extended thrust distinguishable")

func late_and_unfunded() -> void:
	var n=game()
	n.armory.grant_test_weapons()
	expect(n.combat.equip(&"spear"),"late fixture")
	n.player.position=Vector2(1000,306)
	n.player.facing=Vector2.RIGHT
	await step(n,2)
	press(n,KEY_SPACE); await step(n,22)
	expect(not n.combat.spear_finish_active() and n.combat._effect.time_left<=Spear.EPS and n.combat._attack_cooldown>0.0,"single attack no automatic second")
	press(n,KEY_SPACE); await step(n,1)
	expect(n.combat.spear_finish_active() and is_equal_approx(n.combat.resources.state.stamina,80.0),"late deliberate press accepted")
	await step(n,180)
	var resources=n.combat.resources
	expect(resources.spend_stamina(85.0),"unfunded fixture")
	press(n,KEY_SPACE); await step(n,3)
	press(n,KEY_SPACE); await step(n,25)
	expect(not n.combat.spear_finish_active() and n.combat.spear_buffer_aim==Vector2.ZERO and is_equal_approx(resources.state.stamina,6.0),"unfunded follow-up no extra cost")
	n.free(); await process_frame

func run() -> void:
	model_flurry()
	combo_pose()
	for rate in [1,2,4]:
		await timing(rate)
		await flurry_disk(rate)
		await combo_disk(rate)
	await late_and_unfunded()
	await arena()
	await flurry_geometry()
	var proof: Dictionary={"checks":checks,"errors":errors,"observations":observations,"godot":Engine.get_version_info().string,"method":"real shop and input, three independent contacts, bounded bleed, active and periodic disk resume, legacy spear geometry and mastery, two-click spear combo, old/new Q clocks, wall and retarget rejection"}
	print("CARLOS_PLAYER_SPEAR ",JSON.stringify(proof))
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):
			var folder:=arg.trim_prefix("--output=")
			DirAccess.make_dir_recursive_absolute(folder)
			var file:=FileAccess.open(folder.path_join("spear.json"),FileAccess.WRITE)
			if file!=null: file.store_string(JSON.stringify(proof,"\t"))
	quit(0 if errors.is_empty() else 1)
