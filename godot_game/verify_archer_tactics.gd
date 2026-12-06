extends "res://verify_cave_guardian.gd"
const Tactics=preload("res://archer_tactics.gd")
const Pose=preload("res://combat_pose.gd")
const Actor=preload("res://actor.gd")
const Monster=preload("res://monster_actor.gd")
var observations: Array[Dictionary]=[]

func model() -> void:
	# Exercise the actual presentation setter at the exact float boundary.
	var view:=Monster.new()
	view.kind=&"archer"
	view.physical_archer=true
	view.show_warning(0.00000001,0.55,Vector2.RIGHT)
	expect(view._warn_time>0.0 and view.archer_pose().action==Pose.ARCHER_DRAW,"positive final tell lost")
	view.show_warning(0.0,0.55,Vector2.RIGHT)
	view.strike()
	expect(view._warn_time==0.0 and view.archer_pose().action==Pose.ARCHER_RELEASE and not view.archer_pose().nocked,"sub-epsilon warning masked release")
	view.free()
	var p: Dictionary=Combat.SPECIES[&"archer"]
	var legacy: Dictionary={"step_clock":0.0,"windup":0.55,"cooldown":0.0,"lunge":0.0,"engaged":true,"hp":6}
	expect(Tactics.valid(legacy,p),"legacy float zero rejected")
	legacy.step_clock=0
	expect(Tactics.valid(legacy,p),"legacy numeric zero rejected")
	legacy.step_clock=0.5
	expect(not Tactics.valid(legacy,p),"fractional mode accepted")
	legacy.step_clock=99.0
	expect(not Tactics.valid(legacy,p),"unknown mode accepted")
	legacy.step_clock=Tactics.NORMAL
	legacy.windup=Tactics.NORMAL_TELL
	expect(Tactics.valid(legacy,p),"normal mode rejected")
	legacy.windup=0.55
	expect(not Tactics.valid(legacy,p),"new mode accepted old excess tell")
	expect(Tactics.intent(1.0,30.0,p)==&"rest","release not punishable")
	expect(Tactics.intent(0.7,60.0,p)==&"retreat","close range retreat")
	expect(Tactics.intent(0.7,110.0,p)==&"side","middle range side-step")
	expect(Tactics.intent(0.7,180.0,p)==&"approach","far range approach")
	expect(Tactics.intent(0.2,30.0,p)==&"rest" and Tactics.intent(0.0,30.0,p)==&"rest","endless kiting")
	expect(Tactics.speed(&"retreat",64.0)==64.0 and Tactics.speed(&"side",64.0)<64.0,"movement speed cap")
	for aim in [Vector2.RIGHT,Vector2.LEFT,Vector2.UP,Vector2.DOWN,Vector2(1,1).normalized()]:
		var a:=Pose.archer(Pose.ARCHER_DRAW,aim,0.0)
		var b:=Pose.archer(Pose.ARCHER_DRAW,aim,0.9)
		var c:=Pose.archer(Pose.ARCHER_RELEASE,aim,0.0)
		expect(a.nocked and b.nocked and not c.nocked and b.string.distance_to(b.bow)>a.string.distance_to(a.bow)+10.0,"draw and release not distinct")
		expect((b.arrow_tip-b.string).normalized().is_equal_approx(aim) and b.tip_a.is_finite() and b.tip_b.is_finite(),"bow aim disagrees with arrow")
		expect(b.tip_a.distance_to(b.tip_b)==20.0 or is_equal_approx(b.tip_a.distance_to(b.tip_b),20.0),"bow limb geometry")

func archer(n: Node) -> Dictionary:
	for t in n.combat.extra_threats:
		if t.id==Cave.ARCHER_ID: return t
	return {}

func real_encounter() -> void:
	var n=game()
	n.lifecycle.advance(n.clock.hours,n.player.position)
	n.stream.ensure_region(&"hollow")
	n.player.position=Cave.OUTSIDE_PORTAL
	n._interact()
	await step(n,2)
	var g:=archer(n)
	n.player.position=Cave.ORIGIN+Vector2(848,270)
	await step(n,1)
	expect(g.windup>0.0 and g.actor.physical_archer and not g.actor.uses_ground_warning(),"first cave bow tell")
	if g.windup<=0.0:
		n.free(); await process_frame; return
	var aim: Vector2=g.aim
	var origin: Vector2=g.actor.position
	var hp: int=n.player.hp
	var early: Dictionary=g.actor.archer_pose()
	n.player.position+=Vector2(32,0)
	await step(n,12)
	var late: Dictionary=g.actor.archer_pose()
	expect(g.aim==aim and g.actor.position==origin and g.windup>0.0 and n.combat.enemy_shots.is_empty() and n.player.hp==hp,"archer tracked or fired during tell")
	expect(late.action==Pose.ARCHER_DRAW and late.string.distance_to(late.bow)>early.string.distance_to(early.bow),"live bowstring did not pull")
	var save: Dictionary=n._snapshot.capture(n)
	n=await roundtrip(n,"archer-draw")
	g=archer(n)
	expect(n._snapshot.capture(n)==save and g.actor.archer_pose()==late and g.aim==aim,"bow draw resume parity")
	for i in range(45):
		if not n.combat.enemy_shots.is_empty(): break
		await step(n,1)
	expect(n.combat.enemy_shots.size()==1 and g.actor.archer_pose().action==Pose.ARCHER_RELEASE and g.windup==0.0 and g.actor._warn_time==0.0 and g.actor.position==origin,"missing single physical release or warning failed to clear")
	if n.combat.enemy_shots.is_empty():
		n.free(); await process_frame; return
	var shot: Dictionary=n.combat.enemy_shots[0]
	expect(shot.owner==Cave.ARCHER_ID and shot.direction==aim and shot.damage==1 and shot.range_left==230.0,"projectile contract changed")
	await step(n,12)
	expect(g.actor.position==origin,"archer moved during release recovery")
	await step(n,28)
	expect(n.player.hp==hp,"locked arrow tracked sidestep")
	expect(n.world_audit().valid and n._snapshot.validate(n._snapshot.capture(n)).ok,"archer affected world/save")
	observations.append({"scenario":"cave tell and sidestep","aim":str(aim),"damage_taken":hp-n.player.hp,"release_recovery_seconds":Tactics.REST_TIME})
	n.free(); await process_frame

func advance(c: Node,frames: int) -> void:
	for i in frames:
		await physics_frame
		c.tick(1.0/60.0)

# Isolate geometric motion with a real physics body and the same cave
# AI, no terrain edits to the shipped scene. The wall is a test fixture.
func arena(walled: bool) -> void:
	var scene:=Node2D.new()
	root.add_child(scene)
	var actors:=Node2D.new()
	scene.add_child(actors)
	var player:=Actor.new()
	player.role=Actor.ROLE_PLAYER
	player.position=Cave.ARCHER_HOME-Vector2(60,0)
	player.hp=20; player.max_hp=20
	actors.add_child(player)
	var c:=Combat.new()
	c.player=player; c.actors=actors
	c.armory.attach_legacy(&"sword")
	c.inventory={&"gel":0,&"hide":0,&"iron_ore":0}
	scene.add_child(c)
	var a:=c._threat(&"test_cave_archer",Cave.REGION_ID,&"archer",Cave.ARCHER_HOME)
	c.threats.append(a)
	c.set_region_active(Cave.REGION_ID,true)
	for t in c.threats:
		if t.id!=a.id: c.road_claims[t.id]=1
	if walled:
		var wall:=StaticBody2D.new()
		wall.collision_layer=1; wall.collision_mask=0
		wall.position=a.home+Vector2(12,0)
		var shape:=RectangleShape2D.new()
		shape.size=Vector2(6,100)
		var collider:=CollisionShape2D.new()
		collider.shape=shape
		wall.add_child(collider)
		scene.add_child(wall)
	await physics_frame; await physics_frame
	await advance(c,1)
	expect(a.windup==Tactics.NORMAL_TELL and a.step_clock==Tactics.NORMAL,"close archer never commits a normal shot")
	for i in range(40):
		if a.cooldown>0.0: break
		await advance(c,1)
	expect(a.cooldown>0.0 and c.enemy_shots.size()==1,"close archer did not release")
	var origin: Vector2=a.actor.position
	await advance(c,12)
	expect(a.actor.position==origin,"close archer skipped punishable recovery")
	await advance(c,24)
	var moved: Vector2=a.actor.position-origin
	expect(absf(moved.y)>4.0 and moved.length()<=34.0,"physical diagonal/lateral reposition absent or too large")
	if walled: expect(moved.x<2.5,"archer crossed back wall")
	else: expect(moved.x>6.0 and a.actor.position.distance_to(player.position)>60.0,"retreat did not create distance")
	# Player closes during the cooldown; next shot still starts even at
	# short range, so the enemy cannot evade indefinitely.
	for i in range(85):
		player.position=a.actor.position-Vector2(35,0)
		await advance(c,1)
		if a.windup>0.0: break
	expect(a.windup>0.0 and a.actor.position.distance_to(a.home)<=Combat.SPECIES[&"archer"].leash,"archer ran instead of committing next shot")
	observations.append({"scenario":"blocked retreat" if walled else "clear retreat","displacement":str(moved),"next_shot":a.windup>0.0})
	scene.free(); await process_frame

func fresh_cave() -> Node:
	var n=game()
	n.lifecycle.advance(n.clock.hours,n.player.position)
	n.stream.ensure_region(&"hollow")
	n.player.position=Cave.OUTSIDE_PORTAL
	n._interact()
	await step(n,2)
	return n

func deep(n: Node) -> Dictionary:
	for enemy in n.combat.extra_threats:
		if enemy.id==Cave.DEEP_ARCHER_ID: return enemy
	return {}

func charged_encounter() -> void:
	var n=await fresh_cave()
	var a:=deep(n)
	n.player.position=Cave.DEEP_ARCHER_HOME-Vector2(165,0)
	await step(n,1)
	expect(a.windup==Tactics.RED_TELL and a.step_clock==Tactics.RED and a.actor.archer_pose().red and a.actor.archer_pose().action==Pose.ARCHER_RED_DRAW,"long range red tell")
	if a.windup<=0.0:
		n.free(); await process_frame; return
	var aim: Vector2=a.aim
	var hp: int=n.player.hp
	expect(n.combat.hit_audio.last_kind==&"archer_charge","charge audio")
	n.player.position=Cave.DEEP_ARCHER_HOME-Vector2(110,-25)
	await step(n,12)
	expect(a.step_clock==Tactics.RED and a.aim==aim and a.actor.archer_pose().red,"closing canceled committed charged shot")
	n=await roundtrip(n,"red-draw")
	a=deep(n)
	var red_shot: Dictionary={}
	for i in range(60):
		for projectile in n.combat.enemy_shots:
			if projectile.owner==a.id: red_shot=projectile
		if not red_shot.is_empty(): break
		await step(n,1)
	expect(not red_shot.is_empty() and red_shot.get("damage")==2 and red_shot.get("direction")==aim and a.actor.archer_pose().action==Pose.ARCHER_RED_RELEASE,"charged arrow release")
	if red_shot.is_empty():
		n.free(); await process_frame; return
	var saved: Dictionary=n._snapshot.capture(n)
	var forged: Dictionary=saved.duplicate(true)
	for projectile in forged.extensions.lifecycle.enemy_shots:
		if projectile.owner==a.id: projectile.damage=3
	expect(not n._snapshot.validate(forged).ok,"forged charged damage accepted")
	forged=saved.duplicate(true)
	for projectile in forged.extensions.lifecycle.enemy_shots:
		if projectile.owner==a.id: projectile.owner=&"archer_ridge"
	expect(not n._snapshot.validate(forged).ok,"surface archer charged shot accepted")
	n=await roundtrip(n,"red-airborne")
	a=deep(n)
	var before: Dictionary={}
	for projectile in n.combat.enemy_shots:
		if projectile.owner==a.id: before=projectile.duplicate()
	await step(n,1)
	var after: Dictionary={}
	for projectile in n.combat.enemy_shots:
		if projectile.owner==a.id: after=projectile
	expect(not before.is_empty() and not after.is_empty() and absf(before.position.distance_to(after.position)-Tactics.RED_ARROW_SPEED/60.0)<0.01,"red flight speed")
	await step(n,42)
	expect(n.player.hp==hp,"charged shot tracked sidestep")
	for i in range(90):
		if a.windup>0.0: break
		await step(n,1)
	expect(a.windup>0.0 and not Tactics.red_mode(a.step_clock) and a.actor.archer_pose().action==Pose.ARCHER_DRAW,"red not returned to ordinary at medium range")
	expect(n.world_audit().valid and n._snapshot.validate(n._snapshot.capture(n)).ok,"charged encounter invalid")
	observations.append({"scenario":"red arrow","damage":2,"speed":Tactics.RED_ARROW_SPEED,"avoided":n.player.hp==hp,"normal_again":not Tactics.red_mode(a.step_clock)})
	n.free(); await process_frame

# The deep chamber offers clear floor for a physical kick and dodge.
# Position fixtures select the range; no enemy mode or clock is forced.
func kick_encounter(block: bool,side: bool) -> void:
	var n=await fresh_cave()
	var a:=deep(n)
	n.player.position=Cave.DEEP_ARCHER_HOME-Vector2(22,0)
	await step(n,1)
	expect(a.windup==Tactics.KICK_TELL and a.step_clock==Tactics.KICK and a.actor.archer_pose().action==Pose.ARCHER_KICK,"close kick tell")
	if a.windup<=0.0:
		n.free(); await process_frame; return
	var hp: int=n.player.hp
	if side: n.player.position=Cave.DEEP_ARCHER_HOME+Vector2(0,-22)
	if block:
		n.player.facing=Vector2.RIGHT
		Input.action_press(&"guard")
	var pos: Vector2=n.player.position
	var stamina: float=n.combat.resources.state.stamina
	for i in range(30):
		if a.windup<=0.0: break
		await step(n,1)
	Input.action_release(&"guard")
	var displacement: float=n.player.position.distance_to(pos)
	expect(a.windup==0.0 and a.actor.archer_pose().action==Pose.ARCHER_KICK_IMPACT and n.player.hp==hp,"kick contact pose or damage")
	if block:
		expect(displacement<0.5 and n.combat.resources.state.stamina<stamina,"guard did not stop kick")
	elif side: expect(displacement<0.5,"kick tracked sidestep")
	else:
		expect(absf(displacement-Tactics.PUSH_DISTANCE)<0.5 and n.player.position.x<pos.x and Cave.contains_floor(n.player.position),"kick did not push on clear floor")
		n=await roundtrip(n,"kick-release")
		a=deep(n)
		expect(a.actor.archer_pose().action==Pose.ARCHER_KICK_IMPACT,"kick pose resume")
	# The next ready action must be a shot even if still very close.
	for i in range(100):
		n.player.position=a.actor.position-Vector2(22,0)
		await step(n,1)
		if a.windup>0.0: break
	expect(a.step_clock==Tactics.NORMAL_OPEN and a.windup>0.0 and a.actor.archer_pose().action==Pose.ARCHER_DRAW,"kick chained without a bow shot")
	observations.append({"scenario":"kick blocked" if block else ("kick sidestepped" if side else "kick shove"),"push":displacement,"hp":hp-n.player.hp})
	n.free(); await process_frame

func evade_encounter() -> void:
	var n=await fresh_cave()
	var a:=deep(n)
	n.player.position=Cave.DEEP_ARCHER_HOME-Vector2(60,0)
	await step(n,1)
	expect(a.step_clock==Tactics.NORMAL and a.windup==Tactics.NORMAL_TELL,"evade lead-in")
	for i in range(40):
		if a.cooldown>0.0: break
		await step(n,1)
	n.player.position=a.actor.position-Vector2(25,0)
	for i in range(32):
		if a.lunge>0.0: break
		await step(n,1)
	expect(Tactics.evade_mode(a.step_clock) and a.lunge>0.0 and a.actor.archer_pose().action==Pose.ARCHER_EVADE,"close pressure did not trigger a visible evade")
	if a.lunge<=0.0:
		n.free(); await process_frame; return
	var from: Vector2=a.actor.position
	var aim: Vector2=a.aim
	var before: int=a.hp
	# An actual nonlethal contact still damages the evading foe: there
	# are no hidden invulnerability frames or reward exceptions.
	expect(n.combat.damage_threat(a,a.actor,1,&"sword",n.player.position) and a.hp==before-1,"evade granted immunity")
	n=await roundtrip(n,"archer-evade")
	a=deep(n)
	expect(a.actor.evade_progress>=0.0 and a.aim==aim,"evade resume lost pose/direction")
	for i in range(24):
		if a.lunge<=0.0: break
		await step(n,1)
	var moved: float=a.actor.position.distance_to(from)
	expect(moved>8.0 and moved<=28.0 and a.lunge==0.0,"evade displacement/duration")
	expect(n.world_audit().valid and n._snapshot.validate(n._snapshot.capture(n)).ok,"evade ledger/save")
	observations.append({"scenario":"physical evade","distance":moved,"damage_received":before-a.hp})
	n.free(); await process_frame

func run() -> void:
	model()
	expect(Tactics.choose(Tactics.NORMAL,160.0)==Tactics.RED and Tactics.choose(Tactics.RED,100.0)==Tactics.NORMAL,"range selection")
	expect(Tactics.choose(Tactics.RED,22.0)==Tactics.KICK and Tactics.choose(Tactics.KICK,22.0)==Tactics.NORMAL_OPEN,"no kick chaining")
	expect(Tactics.choose(Tactics.NORMAL_EVADE,50.0)==Tactics.NORMAL_OPEN and not Tactics.can_evade(Tactics.NORMAL_OPEN,0.5,22.0,true,Combat.SPECIES[&"archer"]),"evade open cycle")
	await real_encounter()
	await arena(false)
	await arena(true)
	await charged_encounter()
	await kick_encounter(false,false)
	await kick_encounter(true,false)
	await kick_encounter(false,true)
	await evade_encounter()
	print("CARLOS_ARCHER_TACTICS ",JSON.stringify({"checks":checks,"errors":errors,"observations":observations,"scope":"x1 cave archers; faster normal shot, red committed projectile, collision-tested kick/guard/miss, physical evade/open cycle and disk parity"}))
	quit(0 if errors.is_empty() else 1)
