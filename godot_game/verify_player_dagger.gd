extends "res://verify_cave_guardian.gd"
const Pose=preload("res://combat_pose.gd")
const Special=preload("res://player_special.gd")
const Dagger=preload("res://dagger_action.gd")
const Dodge=preload("res://player_dodge.gd")
const Actor=preload("res://actor.gd")
const Growth=preload("res://progression.gd")
var observations: Array[Dictionary]=[]

func press(n: Node,code: int) -> void:
	var key:=InputEventKey.new()
	key.physical_keycode=code
	key.pressed=true
	n._unhandled_input(key)

func buy_dagger(n: Node) -> bool:
	n.clock.hours=7.7
	n.player.position=Vector2(354,274)
	n.residents[&"salma"].unbind()
	n.residents[&"salma"].position=n.residents[&"salma"].definition.route[-1]
	n.residents[&"salma"]._waypoint=n.residents[&"salma"].definition.route.size()-1
	return n.armory.buy(&"oak_dagger",&"oak") and n.combat.equip(&"dagger")

func timing(rate: int) -> void:
	var n=game()
	expect(buy_dagger(n),"legal dagger purchase")
	n.clock.rate=rate
	n.player.position=Vector2(1000,306)
	n.player.facing=Vector2.RIGHT
	await step(n,2)
	press(n,KEY_SPACE); await step(n,1)
	var pose: Dictionary=n.player.combat_pose()
	expect(pose.action==&"dagger_strike" and not pose.dagger_focused and pose.dagger_pair and pose.has("support_hand"),"fast strike with two visible blades")
	expect(n.combat._pending_weapon==&"" and is_equal_approx(n.combat.resources.state.stamina,96.0),"normal dagger commitment")
	press(n,KEY_SPACE); await step(n,1)
	expect(is_equal_approx(n.combat.resources.state.stamina,96.0),"ordinary cooldown double charged")
	if rate==1:
		var saved: Dictionary=n._snapshot.capture(n)
		pose=n.player.combat_pose()
		n=await roundtrip(n,"08e2d-dagger-normal")
		expect(n._snapshot.capture(n)==saved and n.player.combat_pose()==pose,"normal contact restore")
	await step(n,180)
	expect(n.combat.resources.full() and n.player.combat_pose().action==Pose.IDLE,"ordinary recovery")
	expect(n.combat.resources.spend_stamina(88.25),"low stamina fixture")
	press(n,KEY_Q); await step(n,1)
	expect(not n.combat.special.active() and is_equal_approx(n.combat.resources.state.stamina,11.75) and n.combat.special.state.cooldown==0.0,"unfunded Q started or charged")
	expect(n.hud._special_label.text.contains("قليل"),"unfunded Q falsely ready")
	await step(n,370)
	expect(n.combat.resources.full(),"natural recovery after rejection")
	n.player.facing=Vector2.RIGHT
	press(n,KEY_Q); await step(n,1)
	expect(n.combat.special.active() and is_equal_approx(n.combat.resources.state.stamina,88.0),"Q commitment")
	var origin: Vector2=n.player.position
	Input.action_press(&"move_left"); Input.action_press(&"run")
	press(n,KEY_SPACE); press(n,KEY_V); press(n,KEY_Q)
	await step(n,5)
	Input.action_release(&"move_left"); Input.action_release(&"run")
	pose=n.player.combat_pose()
	expect(pose.action==&"dagger_rush" and pose.dagger_focused and pose.dagger_pair and pose.hand.x<5.0,"paired preparation pose")
	expect(n.player.position.distance_to(origin)<0.1,"no movement during preparation")
	expect(n.player.facing==Vector2.RIGHT and n.combat.special.state.direction==Vector2.RIGHT and not n.player.running and not n.dodge.active(),"focused aim or sprint/roll bypass")
	expect(is_equal_approx(n.combat.resources.state.stamina,88.0) and not n.combat.can_switch_weapon(),"focus duplicate cost or switch")
	if rate==1:
		var saved: Dictionary=n._snapshot.capture(n)
		n=await roundtrip(n,"08e2d-dagger-focus")
		expect(n._snapshot.capture(n)==saved and n.player.combat_pose()==pose,"focus windup restore")
	await step(n,6)
	expect(n.combat.special.dagger_active() and n.player.position.x>origin.x,"physical approach before contact")
	if rate==1:
		var approaching: Dictionary=n._snapshot.capture(n)
		var old_pose: Dictionary=n.player.combat_pose()
		n=await roundtrip(n,"dagger-mid-approach")
		expect(n._snapshot.capture(n)==approaching and n.player.combat_pose()==old_pose,"approach resume keeps physical progress")
	await step(n,5)
	expect(n.combat.special.dagger_active() and n.player.combat_pose().action==&"dagger_rush","first contact retains action")
	await step(n,9)
	var moved: float=n.player.position.x-origin.x
	pose=n.player.combat_pose()
	expect(absf(moved-Dagger.MAX_TRAVEL)<0.25,"exact unblocked approach distance")
	expect(not n.combat.special.active() and n.combat.dagger_focus_recovering() and pose.action==&"dagger_pair_recover","Q second contact and recovery")
	expect(is_equal_approx(n.combat._attack_cooldown,Dagger.RECOVERY),"recovery clock")
	if rate==1:
		var saved: Dictionary=n._snapshot.capture(n)
		n=await roundtrip(n,"08e2d-dagger-recovery")
		expect(n._snapshot.capture(n)==saved and n.player.combat_pose()==pose,"focus recovery restore")
	press(n,KEY_SPACE); await step(n,1)
	expect(is_equal_approx(n.combat.resources.state.stamina,88.0) and not n.combat.can_switch_weapon(),"normal attack overlapped Q recovery")
	press(n,KEY_V); await step(n,1)
	expect(n.dodge.active() and n.combat._attack_cooldown>0.0 and n.player.combat_pose().roll and is_equal_approx(n.combat.resources.state.stamina,70.0),"post-contact dodge cost or cooldown")
	await step(n,190)
	expect(n.combat.resources.full() and n.combat.can_switch_weapon() and n.world_audit().valid,"resource recovery and audit")
	observations.append({"rate":rate,"normal_cost":4,"focused_cost":12,"focused_approach_displacement":moved,"focused_duration":Dagger.DURATION,"focused_recovery":Dagger.RECOVERY})
	n.free(); await process_frame

func place(t: Dictionary,position: Vector2,heading: Vector2) -> void:
	t.actor.position=position
	t.actor.facing=heading
	t.position=position
	t.aim=heading

func settle(c: Node) -> void:
	for i in 190: c.tick(1.0/60.0)

func legacy_q(c: Node,aim: Vector2) -> bool:
	if not c.special.begin(&"dagger",aim,1): return false
	if not c.resources.spend_stamina(12.0): return false
	c.player.facing=aim
	c.sync_special_view()
	c.sync_combat_presentation()
	return true

func arena() -> void:
	# Isolated deterministic geometry fixture. No ownership/HP injection
	# into a playable save. The actual shop and save path are tested above.
	var scene:=Node2D.new(); root.add_child(scene)
	var actors:=Node2D.new(); scene.add_child(actors)
	var p:=Actor.new()
	p.role=Actor.ROLE_PLAYER; p.position=Vector2(2400,300); p.hp=20; p.max_hp=20
	actors.add_child(p)
	var c:=Combat.new()
	c.player=p; c.actors=actors
	c.armory.state.owners[&"oak_dagger"]=&"player"
	c.armory.state.equipped=&"oak_dagger"; c.weapon_id=&"dagger"
	c.inventory={&"gel":0,&"hide":0,&"iron_ore":0}
	c.progression=Growth.new(); c.progression.armory=c.armory
	c.progression.initialize(c.threats)
	scene.add_child(c)
	c.set_region_active(&"forest",true)
	for i in 4:
		place(c.threats[i],Vector2(2000+i*40,150),Vector2.LEFT)
		c.road_claims[c.threats[i].id]=1
	var near: Dictionary=c.threats[0]
	var far: Dictionary=c.threats[1]
	var side: Dictionary=c.threats[2]
	place(near,p.position+Vector2(21,0),Vector2.LEFT)
	place(far,p.position+Vector2(28,0),Vector2.RIGHT)
	place(side,p.position+Vector2(16,18),Vector2.RIGHT)
	var wall:=StaticBody2D.new()
	wall.collision_layer=1; wall.collision_mask=0
	wall.position=p.position+Vector2(10,0)
	var shape:=CollisionShape2D.new()
	var rect:=RectangleShape2D.new(); rect.size=Vector2(4,60)
	shape.shape=rect; wall.add_child(shape); scene.add_child(wall)
	await physics_frame; await physics_frame
	expect(legacy_q(c,Vector2.RIGHT),"blocked focus")
	c.tick(0.17)
	expect(near.hp==6 and far.hp==10 and side.hp==4,"damage before commitment contact")
	c.tick(0.01)
	expect(near.hp==6 and far.hp==10 and side.hp==4 and c.progression.state.masteries[&"dagger"].xp==0,"blocked hit awarded damage")
	wall.free(); await physics_frame; await physics_frame
	settle(c)
	expect(legacy_q(c,Vector2.RIGHT),"front focus")
	c.tick(0.18)
	expect(near.hp==4 and far.hp==10 and side.hp==4,"front focus wrong damage or nearest selection")
	expect(c.progression.state.masteries[&"dagger"].xp==20,"front damage attribution")
	settle(c)
	place(near,p.position+Vector2(21,0),Vector2.UP)
	await physics_frame; await physics_frame
	expect(legacy_q(c,Vector2.RIGHT),"side facing focus")
	c.tick(0.18)
	expect(near.hp==2 and far.hp==10 and side.hp==4,"side-facing target received rear bonus")
	settle(c)
	place(near,p.position+Vector2(-22,0),Vector2.RIGHT)
	place(far,p.position+Vector2(22,0),Vector2.LEFT)
	await physics_frame; await physics_frame
	expect(legacy_q(c,Vector2.RIGHT),"turning target focus")
	c.tick(0.17)
	expect(far.hp==10,"focus struck early")
	# Turn the actual actor during preparation: its facing at contact
	# determines the positional reward, not its facing when Q was pressed.
	far.actor.facing=Vector2.RIGHT
	c.tick(0.01)
	expect(far.hp==7 and near.hp==2 and side.hp==4,"backstab did not award exactly 3 or hit wrong target")
	expect(c.progression.state.masteries[&"dagger"].xp==70 and c.progression.state.encounters[far.id].player_damage==3,"backstab credited incorrect XP")
	settle(c)
	c.attack(Vector2.RIGHT); c.tick(0.01)
	expect(far.hp==6 and near.hp==2 and side.hp==4,"ordinary rear strike gained Q bonus")
	expect(c.progression.state.masteries[&"dagger"].xp==80,"ordinary hit mastery")
	settle(c)
	place(far,p.position+Vector2(31,0),Vector2.RIGHT)
	await physics_frame; await physics_frame
	expect(legacy_q(c,Vector2.RIGHT),"miss fixture")
	c.tick(0.18)
	expect(far.hp==6 and near.hp==2 and side.hp==4 and c.progression.state.masteries[&"dagger"].xp==80,"range/cone/rear miss awarded damage")
	observations.append({"legacy_front_damage":2,"legacy_side_facing_damage":2,"legacy_back_damage":3,"ordinary_back_damage":1,"mastery_xp":c.progression.state.masteries[&"dagger"].xp})
	settle(c)
	var origin:=p.position
	place(far,origin+Vector2(48,0),Vector2.LEFT)
	place(near,origin+Vector2(-50,0),Vector2.RIGHT)
	place(side,origin+Vector2(0,60),Vector2.DOWN)
	await physics_frame; await physics_frame
	var hp: int=far.hp
	var xp: int=c.progression.state.masteries[&"dagger"].xp
	var barrier:=StaticBody2D.new()
	barrier.collision_layer=1
	barrier.collision_mask=0
	barrier.position=origin+Vector2(12,0)
	var barrier_shape:=CollisionShape2D.new()
	var barrier_rect:=RectangleShape2D.new()
	barrier_rect.size=Vector2(4,60)
	barrier_shape.shape=barrier_rect
	barrier.add_child(barrier_shape)
	scene.add_child(barrier)
	await physics_frame; await physics_frame
	expect(c.begin_special(Vector2.RIGHT),"new blocked rush")
	c.tick(Dagger.DURATION)
	expect(p.position.x-origin.x<4.0 and far.hp==hp and c.progression.state.masteries[&"dagger"].xp==xp,"wall stops approach and both contacts")
	barrier.free(); await physics_frame; await physics_frame
	settle(c)
	p.position=origin
	await physics_frame; await physics_frame
	expect(c.begin_special(Vector2.RIGHT),"new directed rush")
	c.tick(0.27)
	expect(far.hp==hp and p.position.x>origin.x and p.position.x-origin.x<Dagger.MAX_TRAVEL,"real approach and no premature hit")
	c.tick(0.01)
	expect(far.hp==hp-1 and c.special.dagger_active(),"first physical blade contact")
	far.actor.facing=Vector2.RIGHT
	c.tick(0.14)
	expect(far.hp==hp-3,"second blade uses actual rear position")
	expect(c.dagger_focus_recovering(),"second blade enters recovery")
	expect(absf(p.position.x-origin.x-Dagger.MAX_TRAVEL)<0.25,"unblocked approach travel: "+str(p.position.x-origin.x))
	observations.append({"arena_approach":p.position.x-origin.x,"arena_second_damage":hp-1-far.hp,"arena_recovering":c.dagger_focus_recovering()})
	expect(c.progression.state.masteries[&"dagger"].xp==xp+30 and near.hp==2 and side.hp==4,"exact new mastery, no side/rear splash")
	settle(c)
	expect(far.hp==hp-3,"no duplicate contact")
	p.position=origin
	place(far,origin+Vector2(80,0),Vector2.LEFT)
	await physics_frame; await physics_frame
	expect(c.begin_special(Vector2.RIGHT),"new miss")
	c.tick(Dagger.DURATION)
	expect(far.hp==hp-3 and absf(p.position.x-origin.x-Dagger.MAX_TRAVEL)<0.25,"no homing or extra range")
	scene.free(); await process_frame

func model() -> void:
	var m:=Special.new()
	expect(m.begin(&"dagger",Vector2.RIGHT,Dagger.VERSION) and Special.validate(m.state),"new special version")
	expect(m.advance(0.27).is_empty(),"no early contact in model")
	expect(m.advance(0.01).get("hits",[])==[1],"first contact in model")
	var saved: Dictionary=m.state.duplicate()
	expect(Special.validate(saved),"valid mid-rush save")
	var bad: Dictionary=saved.duplicate()
	bad.family=&"spear"
	expect(not Special.validate(bad),"reject forged dagger family")
	var resumed:=Special.new()
	resumed.state=saved
	expect(resumed.advance(0.14).get("hits",[])==[2] and not resumed.active(),"resume second only")
	expect(resumed.advance(0.1).is_empty(),"no third")
	m.reset()
	expect(m.begin(&"dagger",Vector2.UP,Dagger.VERSION) and m.advance(Dagger.DURATION).get("hits",[])==[1,2],"large delta crosses both contacts")
	m.reset()
	expect(m.begin(&"dagger",Vector2.RIGHT,1) and Special.validate(m.state) and m.advance(0.18).get("version")==1,"legacy single contact retained")
	expect(absf(Dagger.approach_time(Dagger.DURATION,0.0)*Dagger.SPEED-Dagger.MAX_TRAVEL)<0.001,"bounded approach clock")
	for aim in [Vector2.RIGHT,Vector2.LEFT,Vector2.UP,Vector2.DOWN]:
		var idle:=Pose.dagger(Pose.IDLE,aim,0.0)
		var start:=Pose.dagger(&"dagger_rush",aim,0.0)
		var first:=Pose.dagger(&"dagger_rush",aim,Dagger.FIRST/Dagger.DURATION)
		var second:=Pose.dagger(&"dagger_rush",aim,1.0)
		var recover:=Pose.dagger(&"dagger_pair_recover",aim,0.0)
		var end:=Pose.dagger(&"dagger_pair_recover",aim,1.0)
		for key in ["hand","support_hand","body"]:
			expect(idle[key].distance_to(start[key])<0.001,"paired windup continuity "+key)
			expect(second[key].distance_to(recover[key])<0.001,"paired contact continuity "+key)
			expect(end[key].distance_to(idle[key])<0.001,"paired settle continuity "+key)
		expect((first.hand-first.support_hand).dot(aim)>12.0 and (second.support_hand-second.hand).dot(aim)>12.0,"alternate visible hands")

func live_contacts(rate: int) -> void:
	var n=game()
	n.armory.grant_test_weapons()
	expect(n.combat.equip(&"dagger"),"owned dual dagger")
	n.stream.ensure_region(&"hollow")
	n.player.position=Cave.OUTSIDE_PORTAL
	n._interact(); await step(n,2)
	n.clock.rate=rate
	var enemy: Dictionary=n.combat.threats[4]
	n.player.position=enemy.actor.position+Vector2(0,32)
	n.player.facing=Vector2.UP
	n._activate_player_camera()
	n.combat.test_enemy_motion=true
	n.combat.test_enemy_attacks=true
	n.combat.test_enemy_survive=true
	var hp: int=enemy.hp
	var origin: Vector2=n.player.position
	press(n,KEY_Q); await step(n,16)
	expect(enemy.hp==hp and n.combat.special.dagger_active(),"no early real contact")
	await step(n,1)
	expect(enemy.hp==hp-1 and n.combat.special.dagger_active(),"first actual hit")
	var travel: float=n.player.position.distance_to(origin)
	expect(travel>0.0 and travel<=Dagger.MAX_TRAVEL+0.1,"physical travel bounded by enemy")
	if rate==1:
		var state: Dictionary=n._snapshot.capture(n)
		n=await roundtrip(n,"dagger-first-actual-contact")
		enemy=n.combat.threats[4]
		n.combat.test_enemy_motion=true; n.combat.test_enemy_attacks=true; n.combat.test_enemy_survive=true
		expect(n._snapshot.capture(n)==state and enemy.hp==hp-1,"first contact exact resume")
	await step(n,8)
	expect(enemy.hp==hp-1,"no early second actual hit")
	await step(n,1)
	expect(enemy.hp==hp-2 and n.combat.dagger_focus_recovering(),"second actual hit, front not rear")
	expect(is_equal_approx(n.combat.resources.state.stamina,88.0),"single Q charge")
	await step(n,190)
	expect(enemy.hp==hp-2 and n.world_audit().valid and n.combat.resources.full(),"no repeated actual damage or ledger change")
	n.free(); await process_frame

# Actual native input and real hitboxes at 30px (outside old 25px).
# Use the existing passive fixture switches only to hold geometry still;
# the independent momentum suite measures real unassisted hit awards.
func combo_live(rate: int) -> void:
	var n=game()
	n.armory.grant_test_weapons()
	expect(n.combat.equip(&"dagger"),"owned dagger combo")
	n.stream.ensure_region(&"hollow")
	n.player.position=Cave.OUTSIDE_PORTAL
	n._interact(); await step(n,2)
	n.clock.rate=rate
	var t: Dictionary=n.combat.threats[4]
	n.player.position=t.actor.position+Vector2(0,30)
	n.player.facing=Vector2.UP
	n._activate_player_camera()
	n.combat.test_enemy_motion=true
	n.combat.test_enemy_attacks=true
	await step(n,2)
	var hp: int=t.hp
	var base: Dictionary=n.combat.weapon_profile(&"dagger")
	expect(is_equal_approx(float(base.range),25.0) and is_equal_approx(float(Dagger.normal_profile(base).range),32.0) and n.combat.special_profile(&"dagger").range==base.range+Special.DATA[&"dagger"].reach_bonus,"ordinary reach only, focused unchanged")
	press(n,KEY_SPACE); await step(n,1)
	var pose: Dictionary=n.player.combat_pose()
	expect(t.hp==hp-1 and n.combat.dagger_stroke()==1 and pose.action==&"dagger_strike","first right-hand contact at new reach x"+str(rate))
	expect((pose.hand-pose.support_hand).dot(Vector2.UP)>8.0 and is_equal_approx(n.combat.resources.state.stamina,96.0),"right blade and single cost")
	await step(n,6)
	press(n,KEY_SPACE); await step(n,1)
	expect(not n.combat.dagger_buffer_aim.is_zero_approx() and t.hp==hp-1 and is_equal_approx(n.combat.resources.state.stamina,96.0),"late input uncommitted until next stroke")
	for i in range(12):
		if n.combat.dagger_stroke()==2: break
		await step(n,1)
	pose=n.player.combat_pose()
	expect(t.hp==hp-2 and n.combat.dagger_stroke()==2 and pose.action==&"dagger_left_strike" and (pose.support_hand-pose.hand).dot(Vector2.UP)>8.0,"left blade genuine second contact x"+str(rate))
	expect(is_equal_approx(n.combat.resources.state.stamina,92.0),"second cost four")
	if rate==1:
		var saved: Dictionary=n._snapshot.capture(n)
		n=await roundtrip(n,"dagger-second-normal")
		t=n.combat.threats[4]
		n.combat.test_enemy_motion=true; n.combat.test_enemy_attacks=true
		expect(n._snapshot.capture(n)==saved and n.player.combat_pose()==pose and n.combat.dagger_buffer_aim.is_zero_approx(),"second stroke exact resume without buffered input")
	await step(n,7)
	press(n,KEY_SPACE); await step(n,1)
	for i in range(15):
		if n.combat.dagger_stroke()==3: break
		await step(n,1)
	pose=n.player.combat_pose()
	expect(n.combat.dagger_stroke()==3 and n.combat._pending_weapon==&"dagger" and pose.action==&"dagger_crosscut" and t.hp==hp-2,"third commits preparation before contact x"+str(rate))
	expect(is_equal_approx(n.combat.resources.state.stamina,86.0) and not n.combat.can_roll_during_attack() and not n.combat.can_switch_weapon(),"third pays six, locked until contact")
	if rate==1:
		var saved: Dictionary=n._snapshot.capture(n)
		var forged:=saved.duplicate(true)
		forged.combat.pending_direction=Vector2.DOWN
		expect(not n._snapshot.validate(forged).ok,"invalid third aim rejected")
		forged=saved.duplicate(true)
		forged.combat.pending_time=0.19
		expect(not n._snapshot.validate(forged).ok,"invalid third timing rejected")
		n=await roundtrip(n,"dagger-third-windup")
		t=n.combat.threats[4]
		n.combat.test_enemy_motion=true; n.combat.test_enemy_attacks=true
		expect(n._snapshot.capture(n)==saved and n.player.combat_pose()==pose and t.hp==hp-2,"third committed preparation exact resume")
	press(n,KEY_F); press(n,KEY_V); await step(n,4)
	expect(not n.dodge.active() and t.hp==hp-2 and is_equal_approx(n.combat.resources.state.stamina,86.0),"cannot skip third preparation")
	await step(n,1)
	expect(t.hp==hp-4 and n.combat._pending_weapon==&"" and n.combat.can_roll_during_attack(),"third crosses both blades, one two-damage contact")
	if rate==1:
		var saved: Dictionary=n._snapshot.capture(n)
		n=await roundtrip(n,"dagger-third-recovery")
		t=n.combat.threats[4]
		n.combat.test_enemy_motion=true; n.combat.test_enemy_attacks=true
		expect(n._snapshot.capture(n)==saved and t.hp==hp-4,"third contact does not replay on disk resume")
	press(n,KEY_V); await step(n,1)
	expect(n.dodge.active() and is_equal_approx(n.combat.resources.state.stamina,68.0),"dodge available immediately after committed contact")
	await step(n,190)
	expect(t.hp==hp-4 and n.combat.resources.full() and n.world_audit().valid,"no automatic fourth or duplicate, world audit")
	observations.append({"rate":rate,"combo_damage":hp-t.hp,"combo_stamina":14,"ordinary_reach":32,"third_tell":Dagger.THIRD_TELL})
	n.free(); await process_frame

func combo_release() -> void:
	var n=game()
	n.armory.grant_test_weapons()
	expect(n.combat.equip(&"dagger"),"dagger release fixture")
	n.player.position=Vector2(1000,306)
	n.player.facing=Vector2.RIGHT
	await step(n,2)
	press(n,KEY_SPACE); await step(n,14)
	expect(n.combat.dagger_stroke()==0 and n.combat.dagger_chain_tail>0.0,"forgiving link after visible recovery")
	press(n,KEY_SPACE); await step(n,1)
	expect(n.combat.dagger_stroke()==2 and is_equal_approx(n.combat.resources.state.stamina,92.0),"later deliberate press uses left blade")
	await step(n,25)
	expect(n.combat.dagger_stroke()==0 and n.combat.dagger_chain_tail==0.0 and is_equal_approx(n.combat.resources.state.stamina,92.0),"stop after two, no auto-finisher")
	press(n,KEY_SPACE); await step(n,7)
	expect(n.combat.dagger_stroke()==1,"expired sequence restarts right")
	press(n,KEY_SPACE); await step(n,1)
	expect(not n.combat.dagger_buffer_aim.is_zero_approx(),"queued optional left stroke")
	press(n,KEY_V); await step(n,1)
	expect(n.dodge.active() and n.combat.dagger_buffer_aim.is_zero_approx() and n.combat.dagger_chain_tail==0.0,"roll discards uncommitted continuation")
	await step(n,22)
	expect(n.combat.dagger_stroke()==0 and n.combat.resources.state.stamina>=70.0,"no buffered hit after roll")
	await step(n,190)
	expect(n.combat.resources.full(),"full recovery")
	# Third cannot borrow stamina or create a free hit.
	n.combat.resources.state.stamina=13.0
	press(n,KEY_SPACE); await step(n,7)
	press(n,KEY_SPACE); await step(n,1)
	for i in range(12):
		if n.combat.dagger_stroke()==2: break
		await step(n,1)
	await step(n,7)
	press(n,KEY_SPACE); await step(n,22)
	expect(n.combat.dagger_stroke()==0 and n.combat.dagger_buffer_aim.is_zero_approx() and is_equal_approx(n.combat.resources.state.stamina,5.0),"unfunded finisher rejected without cost or contact")
	n.free(); await process_frame

func tap_step(n: Node) -> void:
	var key:=InputEventKey.new()
	key.physical_keycode=KEY_F
	key.pressed=true
	n._unhandled_input(key)
	key.pressed=false
	n._unhandled_input(key)

func step_model() -> void:
	var d:=Dodge.new()
	expect(d.begin_sidestep(Vector2.UP,Vector2.LEFT) and d.sidestepping() and d.state.direction==Vector2.LEFT and d.locked_heading()==Vector2.UP,"projected left sidestep")
	expect(not d.begin(Vector2.RIGHT) and not d.begin_sidestep(Vector2.UP,Vector2.RIGHT),"shared active evade lock")
	expect(Dodge.validate(d.state) and Dodge.upgrade_save(d.state)==d.state,"new step save valid")
	for kind in range(5):
		var bad: Dictionary=d.state.duplicate(true)
		match kind:
			0: bad.facing=bad.direction
			1: bad.facing=Vector2.ZERO
			2: bad.remaining=0.16
			3: bad.cooldown=0.28
			4: bad.erase("facing")
		expect(not Dodge.validate(bad),"malformed sidestep rejected "+str(kind))
	d.advance(Dodge.STEP_DURATION)
	expect(not d.active() and d.state.direction==Vector2.ZERO and d.state.facing==Vector2.ZERO and Dodge.validate(d.state),"step ends with canonical shared gap")
	expect(not d.begin(Vector2.RIGHT),"gap applies to roll")
	d.advance(Dodge.STEP_GAP)
	expect(d.state==Dodge.idle() and d.begin(Vector2.RIGHT) and d.state.version==2,"ordinary roll retains exact v2 shape")
	d.reset()
	expect(d.begin_sidestep(Vector2.UP,Vector2.ZERO) and d.state.direction==Vector2.RIGHT,"neutral default is screen-clockwise")

func sidestep_live(rate: int) -> void:
	var n=game()
	n.armory.grant_test_weapons()
	expect(n.combat.equip(&"dagger"),"owned daggers for sidestep")
	n.player.position=Vector2(1000,306)
	n.player.facing=Vector2.UP
	n.clock.rate=rate
	await step(n,2)
	var origin: Vector2=n.player.position
	Input.action_press(&"move_right")
	tap_step(n)
	await step(n,1)
	Input.action_release(&"move_right")
	expect(n.dodge.sidestepping() and n.player.sidestepping() and n.player.facing==Vector2.UP,"F tap lateral motion without turning x"+str(rate))
	expect(is_equal_approx(n.combat.resources.state.stamina,92.0) and n.hud._guard_card.visible,"one eight-stamina payment")
	var pose: Dictionary=n.player.combat_pose()
	expect(pose.action==&"dagger_sidestep" and not pose.roll and pose.dagger_pair and pose.has("support_hand"),"upright two blade step")
	expect(not n.combat.equip(&"sword") and not n.combat.begin_special(Vector2.UP),"no equip or special during step")
	press(n,KEY_V); press(n,KEY_SPACE); tap_step(n)
	await step(n,2)
	expect(n.dodge.sidestepping() and is_equal_approx(n.combat.resources.state.stamina,92.0),"overlapping roll attack or step cannot spend")
	if rate==1:
		var saved: Dictionary=n._snapshot.capture(n)
		expect(saved.extensions.dodge.version==Dodge.STEP_VERSION and n._snapshot.validate(saved).ok,"active step saved")
		var forged: Dictionary=saved.duplicate(true)
		forged.player.facing=Vector2.RIGHT
		expect(not n._snapshot.validate(forged).ok,"inconsistent saved facing rejected")
		n=await roundtrip(n,"active-dagger-sidestep")
		expect(n._snapshot.capture(n)==saved and n.player.sidestepping() and n.player.facing==Vector2.UP,"step restore exact including paid stamina")
	var hp: int=n.player.hp
	n.combat.receive_player_hit(1,Vector2.UP)
	expect(n.player.hp==hp-1,"sidestep does not grant immunity")
	await step(n,6)
	var distance: float=n.player.position.x-origin.x
	expect(not n.dodge.active() and not n.player.sidestepping() and absf(distance-30.0)<0.6 and absf(n.player.position.y-origin.y)<0.5,"physical thirty pixel step x"+str(rate))
	expect(n.player.facing==Vector2.UP and is_equal_approx(n.dodge.state.cooldown,Dodge.STEP_GAP),"facing and shared recovery")
	var stopped: Vector2=n.player.position
	tap_step(n); press(n,KEY_V)
	await step(n,1)
	expect(not n.dodge.active() and n.player.position==stopped and is_equal_approx(n.combat.resources.state.stamina,92.0),"both inputs blocked in shared gap")
	if rate==1:
		var cooling: Dictionary=n._snapshot.capture(n)
		n=await roundtrip(n,"cooling-dagger-sidestep")
		expect(n._snapshot.capture(n)==cooling and not n.dodge.active(),"gap exact disk resume")
	await step(n,14)
	expect(n.dodge.state==Dodge.idle() and not n._snapshot.capture(n).extensions.has(&"dodge"),"canonical idle after step")
	Input.action_press(&"move_right")
	press(n,KEY_V); tap_step(n)
	await step(n,1)
	Input.action_release(&"move_right")
	expect(n.dodge.active() and not n.dodge.sidestepping() and n.dodge.state.version==2 and is_equal_approx(n.combat.resources.state.stamina,74.0),"ordinary roll wins simultaneous funded request")
	await step(n,11)
	expect(not n.dodge.active() and absf(n.player.position.x-stopped.x-68.0)<0.6,"ordinary 68 pixel roll unchanged")
	await step(n,5)
	expect(n.world_audit().valid and n._snapshot.validate(n._snapshot.capture(n)).ok,"sidestep world and save valid")
	observations.append({"rate":rate,"sidestep_distance":distance,"sidestep_cost":8,"shared_gap":Dodge.STEP_GAP})
	n.free(); await process_frame

func sidestep_wall_and_pad() -> void:
	var n=game()
	n.armory.grant_test_weapons()
	expect(n.combat.equip(&"dagger"),"wall and pad dagger fixture")
	n.player.position=Vector2(1000,306)
	n.player.facing=Vector2.UP
	await step(n,2)
	var wall:=StaticBody2D.new()
	wall.collision_layer=1; wall.collision_mask=0
	wall.position=n.player.position+Vector2(18,0)
	var collision:=CollisionShape2D.new()
	var shape:=RectangleShape2D.new()
	shape.size=Vector2(4,80)
	collision.shape=shape; wall.add_child(collision); n.add_child(wall)
	await physics_frame; await physics_frame
	var origin: Vector2=n.player.position
	tap_step(n)
	await step(n,9)
	var traveled: float=n.player.position.x-origin.x
	expect(traveled>0.0 and traveled<12.0 and not n.dodge.active(),"wall limits actual lateral motion")
	expect(is_equal_approx(n.combat.resources.state.stamina,92.0),"blocked step still paid once")
	wall.free()
	await step(n,120)
	expect(n.combat.resources.full(),"natural step resource recovery")
	n.player.position=Vector2(1000,306)
	n._pad_focus=true
	var axis:=InputEventJoypadMotion.new()
	axis.device=0; axis.axis=JOY_AXIS_RIGHT_Y; axis.axis_value=-1.0
	n._input(axis)
	var move:=InputEventJoypadMotion.new()
	move.device=0; move.axis=JOY_AXIS_LEFT_X; move.axis_value=-1.0
	n._input(move)
	var button:=InputEventJoypadButton.new()
	button.device=0; button.button_index=JOY_BUTTON_LEFT_SHOULDER; button.pressed=true
	n._input(button)
	button.pressed=false
	n._input(button)
	await step(n,1)
	move.axis_value=0.0; n._input(move)
	expect(n.dodge.sidestepping() and n.dodge.state.direction.dot(Vector2.LEFT)>0.99 and n.player.facing.dot(Vector2.UP)>0.99 and n.hud.controller_mode,"LB selects physical left step while right stick keeps aim")
	await step(n,8)
	expect(absf(n.player.position.x-970.0)<0.6 and n.player.facing.dot(Vector2.UP)>0.99,"pad distance and facing")
	await step(n,120)
	expect(n.combat.resources.full(),"no held button auto-step")
	n.combat.resources.state.stamina=7.0
	button.pressed=true; n._input(button); button.pressed=false; n._input(button)
	await step(n,1)
	expect(not n.dodge.active() and n.combat.last_error==&"stamina_low" and n.combat.resources.state.stamina>=7.0,"unfunded step rejected")
	expect(n.world_audit().valid and n._snapshot.validate(n._snapshot.capture(n)).ok,"wall and pad audit")
	n.free(); await process_frame

func run() -> void:
	model()
	step_model()
	for rate in [1,2,4]: await sidestep_live(rate)
	await sidestep_wall_and_pad()
	await combo_release()
	for rate in [1,2,4]:
		await timing(rate)
		await live_contacts(rate)
		await combo_live(rate)
	await arena()
	var proof: Dictionary={"checks":checks,"errors":errors,"observations":observations,"godot":Engine.get_version_info().string,"method":"existing dual blade contacts and combo; physical F/LB lateral step, preserved facing, no immunity, shared roll gate, wall, resource and actual disk parity x1/x2/x4"}
	print("CARLOS_PLAYER_DAGGER ",JSON.stringify(proof))
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):
			var folder:=arg.trim_prefix("--output=")
			DirAccess.make_dir_recursive_absolute(folder)
			var file:=FileAccess.open(folder.path_join("dagger.json"),FileAccess.WRITE)
			if file!=null: file.store_string(JSON.stringify(proof,"\t"))
	quit(0 if errors.is_empty() else 1)
