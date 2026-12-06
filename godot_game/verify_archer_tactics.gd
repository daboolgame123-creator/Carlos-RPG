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
	expect(a.windup==Combat.SPECIES[&"archer"].tell,"close archer never commits a shot")
	for i in range(40):
		if a.cooldown>0.0: break
		await advance(c,1)
	expect(a.cooldown>0.0 and c.enemy_shots.size()==1,"close archer did not release")
	var origin: Vector2=a.actor.position
	await advance(c,12)
	expect(a.actor.position==origin,"close archer skipped punishable recovery")
	await advance(c,24)
	var moved: Vector2=a.actor.position-origin
	expect(absf(moved.y)>4.0 and moved.length()<=26.0,"physical diagonal/lateral reposition absent or too large")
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

func run() -> void:
	model()
	await real_encounter()
	await arena(false)
	await arena(true)
	print("CARLOS_ARCHER_TACTICS ",JSON.stringify({"checks":checks,"errors":errors,"observations":observations,"scope":"x1 cave archers; physical bow tell, locked arrow, recovery and bounded obstacle-aware spacing; disk parity"}))
	quit(0 if errors.is_empty() else 1)
