extends "res://verify_cave_guardian.gd"
const Hammer=preload("res://hammer_action.gd")
const Special=preload("res://player_special.gd")
const Actor=preload("res://actor.gd")
const Weapons=preload("res://weapons.gd")
var observations: Array[Dictionary]=[]

func model() -> void:
	var s:=Special.new()
	expect(s.begin(&"axe",Vector2.RIGHT,Hammer.VERSION) and s.hammer_active() and Special.validate(s.state),"new active hammer valid")
	expect(absf(s.state.remaining-Hammer.WINDUP)<0.000001,"new committed duration")
	var bad: Dictionary=s.state.duplicate()
	bad.family=&"sword"
	expect(not Special.validate(bad),"hammer version cannot change family")
	bad=s.state.duplicate(); bad.remaining=0.9
	expect(not Special.validate(bad),"invalid new clock")
	expect(s.advance(Hammer.LOAD).is_empty() and s.hammer_active(),"no damage on takeoff")
	var event:=s.advance(Hammer.LEAP)
	expect(event.version==Hammer.VERSION and not s.active() and Special.validate(s.state),"one versioned impact; canonical cooldown")
	expect(s.advance(1.0).is_empty(),"no repeat")
	expect(is_equal_approx(Hammer.leap_time(Hammer.WINDUP,0.0)*Hammer.SPEED,Hammer.DISTANCE),"integrated movement bound")
	expect(Hammer.stun_duration(&"guardian")==0.0 and Hammer.stun_duration(&"goblin")==1.5 and Hammer.stun_duration(&"bear")==0.60,"mass tiers")
	expect(Weapons.DATA[&"axe"].title=="مطرقة" and Weapons.CATALOG[&"axe_basic"].title=="مطرقة حديدية","visible replacement retains identifiers")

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

func target(c: Node,id: StringName,kind: StringName,point: Vector2) -> Dictionary:
	var t: Dictionary=c._threat(id,&"forest",kind,point)
	c.threats.append(t)
	c._spawn(t)
	return t

func wall(scene: Node2D,point: Vector2,size: Vector2) -> StaticBody2D:
	var body:=StaticBody2D.new()
	body.position=point
	body.collision_layer=1; body.collision_mask=0
	var shape:=CollisionShape2D.new()
	var rect:=RectangleShape2D.new()
	rect.size=size
	shape.shape=rect
	body.add_child(shape)
	scene.add_child(body)
	return body

func arena() -> void:
	var f:=fixture()
	var c: Combat=f.combat
	var p: Actor=f.player
	var origin:=p.position
	var small:=target(c,&"small",&"goblin",origin+Vector2(28,32))
	var rear:=target(c,&"rear",&"goblin",origin+Vector2(-8,20))
	var heavy:=target(c,&"heavy",&"bear",origin+Vector2(28,-36))
	var boss:=target(c,&"boss",&"guardian",origin+Vector2(62,8))
	var far:=target(c,&"far",&"wolf",origin+Vector2(80,0))
	var blocked:=target(c,&"blocked",&"goblin",origin+Vector2(62,-25))
	var claimed:=target(c,&"claimed",&"goblin",origin+Vector2(10,-28))
	c.road_claims[claimed.id]=1
	wall(f.scene,origin+Vector2(45,-12.5),Vector2(5,9))
	await physics_frame; await physics_frame
	var hp: Dictionary={}
	for t in c.threats: hp[t.id]=t.hp
	expect(c.begin_special(Vector2.RIGHT) and c.special.hammer_active() and c.resources.state.stamina==72.0,"new actual Q and cost")
	c.tick(0.41)
	expect(p.position==origin and small.hp==hp[small.id],"planted charge no damage")
	c.tick(0.15)
	expect(p.position.x-origin.x>10.0 and p.combat_pose().action==&"hammer_leap" and small.hp==hp[small.id],"physical leap no midair damage")
	c.tick(0.14)
	expect(absf(p.position.x-origin.x-Hammer.DISTANCE)<0.1 and p.combat_pose().action==&"hammer_land","actual landing")
	expect(c._blocked(p.position,blocked.actor.position),"radial wall fixture")
	for t in [small,rear,heavy,boss,claimed]: expect(t.hp==hp[t.id]-4,"one radial contact "+str(t.id))
	for t in [far,blocked]: expect(t.hp==hp[t.id],"radial range or wall "+str(t.id))
	expect(c.hammer_stuns.get(small.id)==1.5 and c.hammer_stuns.get(rear.id)==1.5 and c.hammer_stuns.get(heavy.id)==0.60,"small and heavy stun clocks")
	expect(not c.hammer_stuns.has(boss.id) and not c.hammer_stuns.has(claimed.id),"boss and claimed immune to player stun")
	expect(small.actor._hammer_stun_cue.visible and small.windup==0.0 and small.actor.velocity.is_zero_approx(),"visible real incapacitation")
	c.tick(0.59)
	expect(c.hammer_stuns.has(heavy.id) and c.hammer_stuns.has(small.id),"stun persists")
	c.tick(0.02)
	expect(not c.hammer_stuns.has(heavy.id) and c.hammer_stuns.has(small.id),"heavy recovers earlier")
	c.tick(0.90)
	expect(c.hammer_stuns.is_empty() and not small.actor._hammer_stun_cue.visible,"small recovers")
	expect(small.hp==hp[small.id]-4 and c.special.state.cooldown>0.0,"no replay or cooldown bypass")
	observations.append({"kind":"radial","travel":p.position.x-origin.x,"damage":4,"small_stun":1.5,"heavy_stun":0.60})
	f.scene.free(); await process_frame

func wall_leap() -> void:
	var f:=fixture()
	var c: Combat=f.combat
	var p: Actor=f.player
	var origin:=p.position
	wall(f.scene,origin+Vector2(18,0),Vector2(4,50))
	var blocked:=target(c,&"blocked",&"goblin",origin+Vector2(40,0))
	var rear:=target(c,&"rear",&"goblin",origin+Vector2(-25,0))
	await physics_frame; await physics_frame
	expect(c.begin_special(Vector2.RIGHT),"wall leap starts")
	c.tick(0.70)
	var travel:=p.position.x-origin.x
	expect(travel>=2.0 and travel<=10.0 and p.position.x<origin.x+18.0,"leap stops at wall")
	expect(blocked.hp==7 and rear.hp==3 and c.hammer_stuns.has(rear.id),"slam at actual blocked landing")
	observations.append({"kind":"wall","travel":travel})
	f.scene.free(); await process_frame

func disk(legacy: bool) -> void:
	var n=game()
	n.armory.grant_test_weapons()
	expect(n.combat.equip(&"axe"),"test kit equips hammer")
	n.stream.ensure_region(&"hollow")
	n.player.position=Cave.OUTSIDE_PORTAL
	n._interact(); await step(n,2)
	var g: Dictionary=n.combat.threats[4]
	n.player.position=g.actor.position+Vector2(0,55 if not legacy else 32)
	n.player.facing=Vector2.UP
	n.combat.test_enemy_attacks=true
	n.combat.test_enemy_motion=true
	await physics_frame
	var hp: int=g.hp
	var origin: Vector2=n.player.position
	if legacy:
		expect(n.combat.special.begin(&"axe",Vector2.UP,1) and n.combat.resources.spend_stamina(28.0),"legacy active fixture")
		n.combat.sync_special_view(); n.combat.sync_combat_presentation()
		await step(n,12)
	else:
		expect(n.combat.begin_special(Vector2.UP),"live cave hammer")
		await step(n,32)
	var saved: Dictionary=n._snapshot.capture(n)
	expect(n._snapshot.validate(saved).ok and saved.extensions.special.version==(1 if legacy else Hammer.VERSION),"active save valid")
	n=await roundtrip(n,"hammer-active-"+str(legacy))
	expect(n._snapshot.capture(n)==saved and n.player.combat_pose().action==(&"axe_focus_load" if legacy else &"hammer_leap"),"exact committed pose resume")
	g=n.combat.threats[4]
	n.combat.test_enemy_attacks=true
	n.combat.test_enemy_motion=true
	await step(n,12 if legacy else 10)
	expect(g.hp==hp-4 and not n.combat.special.active(),"saved action resolves once")
	var travel: float=n.player.position.distance_to(origin)
	expect(travel<0.1 if legacy else absf(travel-Hammer.DISTANCE)<0.25,"legacy / new movement")
	expect(n.combat.hammer_stuns.has(g.id)!=legacy,"legacy no stun; new persisted stun")
	var after: Dictionary=n._snapshot.capture(n)
	expect(n._snapshot.validate(after).ok,"valid post-contact save")
	if not legacy:
		var bad: Dictionary=after.duplicate(true)
		bad.extensions.hammer_stuns[g.id]=2.0
		expect(not n._snapshot.validate(bad).ok,"forged longer stun rejected")
		bad=after.duplicate(true)
		bad.combat.threats[4].windup=0.1
		expect(not n._snapshot.validate(bad).ok,"stun cannot coexist with tell")
	n=await roundtrip(n,"hammer-land-"+str(legacy))
	expect(n._snapshot.capture(n)==after and (legacy or n.combat.threats[4].actor._hammer_stun_cue.visible),"exact landing and stun restore")
	g=n.combat.threats[4]
	n.combat.test_enemy_attacks=true
	n.combat.test_enemy_motion=true
	await step(n,92)
	expect(g.hp==hp-4 and n.combat.hammer_stuns.is_empty(),"no repeat and recovery after load")
	expect(n.world_audit().valid and n._snapshot.validate(n._snapshot.capture(n)).ok,"world ledger valid")
	observations.append({"kind":"disk","legacy":legacy,"travel":travel,"damage":hp-g.hp})
	n.free(); await process_frame

func run() -> void:
	model()
	await arena()
	await wall_leap()
	await disk(false)
	await disk(true)
	var proof: Dictionary={"checks":checks,"errors":errors,"observations":observations,"scope":"actual Q leap, radial collision, mass stun, no boss or road interruption, save parity for new/old actions"}
	print("CARLOS_HAMMER_SLAM ",JSON.stringify(proof))
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):
			var folder:=arg.trim_prefix("--output=")
			DirAccess.make_dir_recursive_absolute(folder)
			var file:=FileAccess.open(folder.path_join("hammer.json"),FileAccess.WRITE)
			if file!=null: file.store_string(JSON.stringify(proof,"\t"))
	quit(0 if errors.is_empty() else 1)
