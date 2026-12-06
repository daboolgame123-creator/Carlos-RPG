extends "res://verify_cave_guardian.gd"
const Tactics=preload("res://goblin_tactics.gd")
const Pose=preload("res://combat_pose.gd")
const Actor=preload("res://actor.gd")
const Monster=preload("res://monster_actor.gd")

func model() -> void:
	var quick:=Combat.goblin_profile(Tactics.QUICK)
	var heavy:=Combat.goblin_profile(Tactics.HEAVY)
	expect(Combat.goblin_profile(Tactics.LEGACY)==quick and quick.tell==0.44 and quick.damage==1,"legacy quick contract")
	expect(heavy.tell>quick.tell and heavy.damage>quick.damage and heavy.cooldown>quick.cooldown and heavy.cone<quick.cone,"heavy tradeoffs")
	for prior in [Tactics.LEGACY,Tactics.QUICK,Tactics.HEAVY]:
		for distance in [20.0,32.0,42.0,60.0]:
			var next:=Tactics.next_mode(prior,distance)
			expect(next==(Tactics.HEAVY if prior==Tactics.QUICK and distance<=34.0 else Tactics.QUICK),"distance-based selection")
	expect(Tactics.motion(Tactics.QUICK,0.95,20.0,false,quick)==&"rest","real post-impact rest")
	expect(Tactics.motion(Tactics.QUICK,0.60,20.0,false,quick)==&"retreat","short retreat")
	expect(Tactics.motion(Tactics.QUICK,0.45,42.0,false,quick)==&"orbit","side-step")
	expect(Tactics.motion(Tactics.QUICK,0.40,70.0,false,quick)==&"chase","close distance")
	expect(Tactics.motion(Tactics.HEAVY,0.0,42.0,true,heavy)==&"orbit","group spacing")
	expect(Tactics.speed(&"chase",75.0,65.0)>65.0 and Tactics.speed(&"retreat",25.0,65.0)>65.0,"burst speeds")
	expect(Tactics.directions(&"orbit",Vector2.RIGHT,Tactics.QUICK)[0]==-Tactics.directions(&"orbit",Vector2.RIGHT,Tactics.HEAVY)[0],"opposite orbit choices")
	for aim in [Vector2.RIGHT,Vector2.LEFT,Vector2.UP,Vector2.DOWN]:
		var a:=Pose.sample(Pose.GOBLIN,aim,0.8)
		var b:=Pose.sample(Pose.GOBLIN_HEAVY,aim,0.8)
		var c:=Pose.sample(Pose.GOBLIN_HEAVY_IMPACT,aim,0.0)
		expect(a.hand!=b.hand and a.weapon_angle!=b.weapon_angle and b.hand.is_finite() and b.body.length()<12.0,"heavy tell distinct")
		expect(is_equal_approx(c.weapon_angle,aim.angle()) and c.body.dot(aim)>0.0,"heavy contact matches aim")

func guard_model() -> void:
	var g: Dictionary={"kind":&"goblin","hp":7,"engaged":true,"step_clock":Tactics.HEAVY,"windup":0.0,"cooldown":0.55,"aim":Vector2.RIGHT}
	expect(Tactics.guard_window(g) and Tactics.mitigates(g,Vector2.RIGHT,false),"guard model frontal")
	expect(not Tactics.mitigates(g,Vector2.LEFT,false) and not Tactics.mitigates(g,Vector2.UP,false) and not Tactics.mitigates(g,Vector2.RIGHT,true),"guard model flank/heavy")
	for time in [1.24,1.0,0.70,0.38,0.0]:
		g.cooldown=time
		expect(not Tactics.guard_window(g),"guard outside window "+str(time))
	g.cooldown=0.55
	g.windup=0.1
	expect(not Tactics.guard_window(g),"guard during attack")
	g.windup=0.0
	g.step_clock=Tactics.QUICK
	expect(not Tactics.guard_window(g),"guard every attack")

func evade_model() -> void:
	var g: Dictionary={"kind":&"goblin","hp":7,"engaged":true,"step_clock":Tactics.QUICK,"windup":0.0,"cooldown":0.65,"aim":Vector2.RIGHT}
	expect(Tactics.evade_progress(g)>=0.0 and not Tactics.guard_window(g),"quick dodge phase")
	expect(Tactics.evade_motion_time(0.67,0.60)==0.0 and Tactics.evade_motion_time(0.37,0.30)==0.0,"motion during preparation or settling")
	expect(is_equal_approx(Tactics.evade_motion_time(0.68,0.26)*Tactics.EVADE_SPEED,23.76),"bounded dodge displacement")
	var heading:=Tactics.evade_direction(g.aim)
	expect(is_equal_approx(heading.length(),1.0) and heading.dot(g.aim)<0.0 and absf(heading.y)>0.4,"diagonal away from committed aim")
	for time in [0.96,0.72,0.69,0.26,0.0]:
		g.cooldown=time
		expect(Tactics.evade_progress(g)<0.0,"evasion during ordinary recovery/attack "+str(time))
	g.cooldown=0.50
	g.step_clock=Tactics.HEAVY
	expect(Tactics.evade_progress(g)<0.0 and Tactics.guard_window(g),"heavy guard and dodge overlapped")
	g.step_clock=Tactics.QUICK
	g.windup=0.1
	expect(Tactics.evade_progress(g)<0.0,"evasion during announced attack")
	for aim in [Vector2.RIGHT,Vector2.LEFT,Vector2.UP,Vector2.DOWN]:
		var start:=Pose.sample(Pose.GOBLIN_EVADE,aim,0.0)
		var middle:=Pose.sample(Pose.GOBLIN_EVADE,aim,0.5)
		var finish:=Pose.sample(Pose.GOBLIN_EVADE,aim,1.0)
		expect(middle.scale.y<1.0 and middle.body!=start.body and middle.hand!=start.hand and finish.body.length()<0.001,"readable crouch and recovery")

func evade_encounter() -> void:
	var n=game()
	n.stream.ensure_region(&"hollow")
	n.player.position=Cave.OUTSIDE_PORTAL
	n._interact()
	await step(n,2)
	var g: Dictionary=n.combat.threats[4]
	n.player.position=g.actor.position+Vector2(0,36)
	await step(n,1)
	var locked: Vector2=g.aim
	# Move off the announced attack line, then do not issue any attack.
	n.player.position=g.actor.position+Vector2(38,0)
	await step(n,28)
	var hp: int=n.player.hp
	for i in range(40):
		if g.actor.evade_progress>=0.0: break
		await step(n,1)
	expect(g.actor.evade_progress>=0.0 and g.actor.goblin_pose().action==Pose.GOBLIN_EVADE and g.aim==locked and g.windup==0.0,"dodge did not appear without player attack input")
	if g.actor.evade_progress<0.0:
		n.free(); await process_frame; return
	var origin: Vector2=g.actor.position
	await step(n,5)
	expect(g.actor.position.distance_to(origin)<0.1,"dodged before crouch")
	for i in range(30):
		if g.cooldown<0.51: break
		await step(n,1)
	expect(g.actor.position.distance_to(origin)>0.1 and g.actor.position.distance_to(origin)<=23.77,"physical dodge motion missing or excessive")
	var expected_pose: Dictionary=g.actor.goblin_pose()
	var save: Dictionary=n._snapshot.capture(n)
	n=await roundtrip(n,"goblin-evade")
	g=n.combat.threats[4]
	expect(n._snapshot.capture(n)==save and g.actor.goblin_pose()==expected_pose,"dodge save lost pose or moved actor")
	var before: int=g.hp
	expect(n.combat.damage_threat(g,g.actor,1,&"sword",g.actor.position+locked*20.0) and g.hp==before-1,"dodging goblin gained damage immunity")
	# Measure only the committed evade: the first frame after it expires
	# may resume ordinary orbit/retreat, which is not dodge displacement.
	var end_of_evade: Vector2=g.actor.position
	for i in range(40):
		if g.actor.evade_progress<0.0: break
		end_of_evade=g.actor.position
		await step(n,1)
	expect(g.actor.evade_progress<0.0 and end_of_evade.distance_to(origin)<=24.0 and g.windup==0.0 and n.player.hp==hp and not g.actor.guarding,"evasion exceeded travel, attacked, or overlapped guard")
	expect(n._snapshot.validate(n._snapshot.capture(n)).ok and n.world_audit().valid,"dodge affected save or economy")
	n.free(); await process_frame

func encounter() -> void:
	var n=game()
	n.stream.ensure_region(&"hollow")
	n.player.position=Cave.OUTSIDE_PORTAL
	n._interact()
	await step(n,2)
	var g: Dictionary=n.combat.threats[4]
	n.player.position=g.actor.position+Vector2(0,36)
	await step(n,1)
	var hp: int=n.player.hp
	var aim: Vector2=g.aim
	var origin: Vector2=g.actor.position
	expect(g.step_clock==Tactics.QUICK and g.windup==0.44 and g.actor.goblin_pose().action==Pose.GOBLIN,"first readable quick attack")
	# The old mode-zero save has the identical in-flight quick representation.
	var old: Dictionary=n._snapshot.capture(n)
	old.combat.threats[4].step_clock=0.0
	expect(n._snapshot.validate(old).ok,"legacy goblin snapshot")
	n.free(); await process_frame
	n=game(old)
	await physics_frame; await physics_frame
	g=n.combat.threats[4]
	expect(n.load_result.ok and n._snapshot.capture(n)==old and g.actor.goblin_pose().action==Pose.GOBLIN,"legacy quick restore")
	n.player.position=origin+Vector2(38,0)
	await step(n,28)
	expect(n.player.hp==hp and g.windup==0.0 and g.step_clock==Tactics.QUICK and g.aim==aim,"quick tracked the sidestep")
	var rest: Vector2=g.actor.position
	await step(n,10)
	expect(g.actor.position.is_equal_approx(rest),"no punishable recovery")
	# Keep a safe fixture distance while waiting, without writing AI clocks.
	for i in range(120):
		n.player.position=g.actor.position+Vector2(0,30)
		await step(n,1)
		if g.windup>0.0: break
	expect(g.step_clock==Tactics.HEAVY and is_equal_approx(g.windup,Tactics.HEAVY_TELL) and g.actor.goblin_pose().action==Pose.GOBLIN_HEAVY,"heavy attack never selected in close range")
	if g.step_clock!=Tactics.HEAVY or g.windup<=0.0:
		n.free(); await process_frame
		return
	var attack_origin: Vector2=g.actor.position
	var locked: Vector2=g.aim
	n.player.position=attack_origin+locked*30.0
	await step(n,12)
	expect(n.player.hp==hp and g.actor.position==attack_origin and g.aim==locked,"heavy early damage, movement or tracking")
	var active: Dictionary=n._snapshot.capture(n)
	var bad: Dictionary=active.duplicate(true)
	bad.combat.threats[4].step_clock=99.0
	expect(not n._snapshot.validate(bad).ok,"invalid goblin mode accepted")
	bad=active.duplicate(true)
	bad.combat.threats[4].windup=0.65
	expect(not n._snapshot.validate(bad).ok,"invalid heavy tell accepted")
	var pose: Dictionary=g.actor.goblin_pose()
	n=await roundtrip(n,"goblin-heavy-tell")
	g=n.combat.threats[4]
	expect(g.actor.goblin_pose()==pose and g.actor.warning_range==38.0 and is_equal_approx(g.actor.warning_cone,0.40),"heavy pose/geometry lost")
	await step(n,24)
	expect(n.player.hp==hp and g.windup>0.0,"heavy hit before contact")
	await step(n,3)
	expect(n.player.hp==hp-2 and g.windup==0.0 and g.actor.goblin_pose().action==Pose.GOBLIN_HEAVY_IMPACT,"heavy impact mismatch")
	var recovering: Vector2=g.actor.position
	await step(n,10)
	expect(g.actor.position==recovering and n.player.hp==hp-2,"heavy recovery not punishable")
	await step(n,8)
	expect(g.actor.position.distance_to(recovering)>0.0 and n.player.hp==hp-2,"goblin did not actually retreat")
	# The heavy recovery is not replaced by automatic blocking. Wait for
	# the short, visibly raised club interval using normal physics.
	for i in range(60):
		if g.actor.guarding: break
		await step(n,1)
	expect(g.actor.guarding and g.actor.goblin_pose().action==Pose.GUARD and g.windup==0.0,"post-heavy club brace did not appear")
	if not g.actor.guarding:
		n.free(); await process_frame; return
	var guard_pos: Vector2=g.actor.position
	var front: Vector2=g.aim
	var before_guard: Dictionary=n._snapshot.capture(n)
	n=await roundtrip(n,"goblin-club-brace")
	g=n.combat.threats[4]
	expect(n._snapshot.capture(n)==before_guard and g.actor.guarding and g.actor.goblin_pose().action==Pose.GUARD,"guard not restored from existing attack timing")
	var enemy_hp: int=g.hp
	n.combat.damage_threat(g,g.actor,2,&"sword",guard_pos+front*24.0)
	expect(g.hp==enemy_hp-1 and g.actor.hit_feedback.kind==preload("res://hit_feedback.gd").ARMOR,"frontal ordinary hit not partially mitigated")
	n.combat.damage_threat(g,g.actor,2,&"sword",guard_pos-front*24.0)
	expect(g.hp==enemy_hp-3,"rear hit blocked")
	n.combat.damage_threat(g,g.actor,2,&"sword",guard_pos+front*24.0,false,true)
	expect(g.hp==enemy_hp-5,"heavy strike blocked")
	await step(n,22)
	expect(not g.actor.guarding and g.windup==0.0,"guard persisted outside its window")
	expect(n.world_audit().valid and n._snapshot.validate(n._snapshot.capture(n)).ok,"tactics changed ownership or save")
	n.free(); await process_frame

func coordinated_arena() -> void:
	var scene:=Node2D.new()
	root.add_child(scene)
	var actors:=Node2D.new()
	scene.add_child(actors)
	var player:=Actor.new()
	player.role=Actor.ROLE_PLAYER
	player.position=Vector2(2500,300)
	player.hp=20; player.max_hp=20
	actors.add_child(player)
	var c:=Combat.new()
	c.player=player; c.actors=actors
	c.armory.attach_legacy(&"sword")
	c.inventory={&"gel":0,&"hide":0,&"iron_ore":0}
	scene.add_child(c)
	var a: Dictionary=c.threats[3]
	a.home=player.position+Vector2(0,-30); a.position=a.home
	var b: Dictionary=c._threat(&"arena_second",&"forest",&"goblin",player.position+Vector2(0,32))
	c.threats.append(b)
	c.set_region_active(&"forest",true)
	for target in c.threats:
		if target.id not in [a.id,b.id]: c.road_claims[target.id]=1
	await physics_frame; await physics_frame
	c.tick(1.0/60.0)
	expect(a.windup>0.0 and b.windup==0.0,"two goblins initiated overlapping tells")
	var seen_second:=false
	var overlapping:=false
	for i in range(100):
		await physics_frame
		c.tick(1.0/60.0)
		overlapping=overlapping or (a.windup>0.0 and b.windup>0.0)
		seen_second=seen_second or b.windup>0.0
	expect(not overlapping and seen_second,"group slot starvation or overlap")
	expect(a.actor.position.distance_to(a.home)<=Combat.SPECIES[&"goblin"].leash and b.actor.position.distance_to(b.home)<=Combat.SPECIES[&"goblin"].leash,"leash broken")
	scene.free(); await process_frame

func run() -> void:
	model()
	guard_model()
	evade_model()
	await evade_encounter()
	await encounter()
	await coordinated_arena()
	print("CARLOS_GOBLIN_TACTICS ",JSON.stringify({"checks":checks,"errors":errors,"scope":"x1; two attacks, committed guard and dodge, no input prediction or immunity, bounded motion, group spacing and disk saves"}))
	quit(0 if errors.is_empty() else 1)
