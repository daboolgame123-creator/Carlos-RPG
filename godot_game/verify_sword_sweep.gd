extends "res://verify_cave_guardian.gd"
const Combo=preload("res://sword_combo.gd")
const Sweep=preload("res://sword_sweep.gd")
const Actor=preload("res://actor.gd")
const Resources=preload("res://combat_resources.gd")
var observations: Array[Dictionary]=[]

func model() -> void:
	for aim in [Vector2.RIGHT,Vector2.DOWN,Vector2.LEFT,Vector2.UP,Vector2(1,1).normalized()]:
		for angle in [-90.0,-75.0,-30.0,0.0,30.0,75.0,90.0,91.0,135.0,180.0]:
			expect(Sweep.contains(aim.rotated(deg_to_rad(angle))*30.0,aim,39.0)==(absf(angle)<=90.0),"half-circle boundary "+str(angle))
		expect(not Sweep.contains(aim*39.1,aim,39.0),"physical range")
		var load:=Combo.sample_pose(Combo.FOCUS,aim,0.3,Sweep.VERSION)
		var hit:=Combo.sample_pose(Combo.FOCUS,aim,0.55,Sweep.VERSION)
		var finish:=Combo.sample_pose(Combo.FOCUS,aim,0.70,Sweep.VERSION)
		expect(load.has("sweep_aim") and load.sweep_aim.is_equal_approx(aim),"cue follows committed direction")
		expect(load.hand!=hit.hand and finish.hand!=hit.hand,"charged reverse arc pose")
		expect(Vector2.from_angle(hit.weapon_angle).dot(aim)>0.999,"central contact pose")
		expect(not Combo.sample_pose(Combo.FOCUS,aim,0.3,1).has("sweep_aim"),"legacy pose retained")
	var c:=Combo.new()
	var pool:=Resources.new()
	expect(c.request_focus(Vector2.RIGHT,0.32,pool)==&"started" and c.state.version==Sweep.VERSION and pool.state.stamina==78.0,"versioned committed Q and cost")
	var bad:=c.capture()
	bad.move=1
	expect(not Combo.validate(bad),"new version cannot change normal sword")
	bad=c.capture()
	bad.version=3
	expect(not Combo.validate(bad),"unknown version")
	expect(c.advance(0.35,pool).is_empty(),"no early impact")
	var events:=c.advance(0.01,pool)
	expect(events.size()==1 and events[0].type==&"impact" and events[0].version==Sweep.VERSION,"single versioned impact")
	expect(c.advance(0.6,pool).is_empty(),"no repeated contact")
	expect(Sweep.push_distance(&"goblin")==24.0 and Sweep.push_distance(&"armored")==10.0 and Sweep.push_distance(&"guardian")==0.0,"mass response")

func target(c: Node,id: StringName,kind: StringName,point: Vector2) -> Dictionary:
	var t: Dictionary=c._threat(id,&"forest",kind,point)
	c.threats.append(t)
	c._spawn(t)
	return t

func wall(scene: Node2D,point: Vector2,size: Vector2) -> StaticBody2D:
	var body:=StaticBody2D.new()
	body.position=point
	body.collision_layer=1
	body.collision_mask=0
	var shape:=CollisionShape2D.new()
	var rect:=RectangleShape2D.new()
	rect.size=size
	shape.shape=rect
	body.add_child(shape)
	scene.add_child(body)
	return body

func arena() -> void:
	var scene:=Node2D.new()
	root.add_child(scene)
	var actors:=Node2D.new()
	scene.add_child(actors)
	var p:=Actor.new()
	p.role=Actor.ROLE_PLAYER
	p.position=Vector2(2300,280)
	actors.add_child(p)
	var c:=Combat.new()
	c.player=p; c.actors=actors
	c.armory.attach_legacy(&"sword")
	c.inventory={&"gel":0,&"hide":0,&"iron_ore":0}
	scene.add_child(c)
	c.threats.clear()
	c.test_enemy_motion=true
	c.test_enemy_attacks=true
	c.test_enemy_survive=true
	var origin:=p.position
	var side:=target(c,&"side",&"goblin",origin+Vector2(5,32))
	var front:=target(c,&"front",&"wolf",origin+Vector2(32,0))
	var behind:=target(c,&"behind",&"goblin",origin+Vector2(-30,0))
	var far:=target(c,&"far",&"goblin",origin+Vector2(0,75))
	var blocked:=target(c,&"blocked",&"goblin",origin+Vector2(20,-28))
	var heavy:=target(c,&"heavy",&"bear",origin+Vector2(1,-36))
	var claimed:=target(c,&"claimed",&"goblin",origin+Vector2(32,20))
	# Keep the boss behind the front target's outward path. A boss at
	# (36,-10) overlaps that path and correctly blocks the shove before
	# the wall, so it cannot serve as an isolated terrain test.
	var boss:=target(c,&"boss",&"guardian",origin+Vector2(20,-10))
	c.road_claims[claimed.id]=1
	c.road_claims[boss.id]=1
	var wall_before:=wall(scene,origin+Vector2(10,-14),Vector2(6,7))
	var wall_after:=wall(scene,origin+Vector2(53,0),Vector2(4,20))
	await physics_frame; await physics_frame
	expect(c._blocked(origin,blocked.actor.position),"wall fixture blocks strike")
	var positions: Dictionary={}
	var hp: Dictionary={}
	for t in c.threats:
		positions[t.id]=t.actor.position
		hp[t.id]=t.hp
	expect(c.begin_special(Vector2.RIGHT),"real Q start")
	expect(c.player.combat_pose().has("sweep_aim") and c.player.combat_pose().sweep_aim==Vector2.RIGHT,"real charge cue")
	c.tick(0.35)
	expect(side.hp==hp[side.id] and front.hp==hp[front.id],"no contact during charge")
	c.tick(0.01)
	expect(side.hp==hp[side.id]-4 and front.hp==hp[front.id]-4 and heavy.hp==hp[heavy.id]-4 and boss.hp==hp[boss.id]-4 and claimed.hp==hp[claimed.id]-4,"real half-circle multi-target damage")
	for t in [behind,far,blocked]:
		expect(t.hp==hp[t.id] and t.actor.position==positions[t.id],"outside or blocked target unaffected "+str(t.id))
	var side_push: float=side.actor.position.distance_to(positions[side.id])
	var front_push: float=front.actor.position.distance_to(positions[front.id])
	var heavy_push: float=heavy.actor.position.distance_to(positions[heavy.id])
	expect(side_push>23.0 and side_push<=24.1 and side.actor.position==side.position,"small target actual shove")
	expect(front_push<24.0 and front_push>=6.0 and front.actor.position.x<wall_after.position.x-8.0,"shove blocked by wall")
	expect(heavy_push>9.0 and heavy_push<=10.1,"heavy target reduced shove")
	expect(boss.actor.position==positions[boss.id] and claimed.actor.position==positions[claimed.id],"no displacement of boss or claimed encounter")
	var after: Dictionary={}
	for t in c.threats: after[t.id]=t.hp
	c.tick(0.30)
	for t in c.threats: expect(t.hp==after[t.id],"contact not repeated "+str(t.id))
	observations.append({"kind":"arena","light_push":side_push,"wall_limited_push":front_push,"heavy_push":heavy_push,"damage":4})
	scene.free(); await process_frame

func save_path(legacy: bool) -> void:
	var n=game()
	n.stream.ensure_region(&"hollow")
	n.player.position=Cave.OUTSIDE_PORTAL
	n._interact(); await step(n,2)
	var g: Dictionary=n.combat.threats[4]
	n.player.position=g.actor.position-Vector2(5,30)
	n.player.facing=Vector2.RIGHT
	n.combat.test_enemy_motion=true
	n.combat.test_enemy_attacks=true
	await physics_frame
	var origin: Vector2=g.actor.position
	var hp: int=g.hp
	expect(n.combat.begin_special(Vector2.RIGHT),"actual cave Q")
	await step(n,5)
	var state: Dictionary=n._snapshot.capture(n)
	expect(state.extensions.sword_combo.version==Sweep.VERSION and n._snapshot.validate(state).ok,"new active save")
	if legacy:
		# Exact prior-format committed narrow Q, not an upgrade of an idle save.
		state.extensions.sword_combo.version=1
		expect(n._snapshot.validate(state).ok,"prior active focus accepted")
		n.free(); await process_frame
		n=game(state); await physics_frame; await physics_frame
		expect(n.load_result.ok and n._snapshot.capture(n)==state and not n.player.combat_pose().has("sweep_aim"),"prior active focus resumed unchanged")
	else:
		n=await roundtrip(n,"sword-sweep-load")
		expect(n._snapshot.capture(n)==state and n.player.combat_pose().has("sweep_aim"),"new active focus exact resume")
	g=n.combat.threats[4]
	n.combat.test_enemy_motion=true
	n.combat.test_enemy_attacks=true
	await step(n,16)
	expect(g.hp==hp,"restore before contact")
	await step(n,1)
	expect(g.hp==hp-(0 if legacy else 4),"old narrow / new wide actual contact")
	var push: float=g.actor.position.distance_to(origin)
	expect(push<0.01 if legacy else push>10.0,"version-specific displacement")
	var after: Dictionary=n._snapshot.capture(n)
	n=await roundtrip(n,"sword-sweep-after-"+str(legacy))
	g=n.combat.threats[4]
	expect(n._snapshot.capture(n)==after,"postcontact restore exact")
	n.combat.test_enemy_motion=true
	n.combat.test_enemy_attacks=true
	await step(n,40)
	expect(g.hp==hp-(0 if legacy else 4),"no duplicate damage after save")
	expect(n.world_audit().valid and n._snapshot.validate(n._snapshot.capture(n)).ok,"save and world invariants")
	observations.append({"kind":"save","legacy":legacy,"push":push,"damage":hp-g.hp})
	n.free(); await process_frame

func run() -> void:
	model()
	await arena()
	await save_path(false)
	await save_path(true)
	var proof: Dictionary={"checks":checks,"errors":errors,"observations":observations,"scope":"real Q, half-circle, multi-target contact, bounded collision-aware shove, mass and claimed guard, versioned old/new save restore"}
	print("CARLOS_SWORD_SWEEP ",JSON.stringify(proof))
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):
			var folder:=arg.trim_prefix("--output=")
			DirAccess.make_dir_recursive_absolute(folder)
			var file:=FileAccess.open(folder.path_join("sword-sweep.json"),FileAccess.WRITE)
			if file!=null: file.store_string(JSON.stringify(proof,"\t"))
	quit(0 if errors.is_empty() else 1)
