extends "res://verify_cave_guardian.gd"
const Special=preload("res://player_special.gd")
const Projectile=preload("res://projectile.gd")
const Actor=preload("res://actor.gd")
const Pose=preload("res://combat_pose.gd")
const Cycle=preload("res://bow_cycle.gd")
const Audio=preload("res://combat_audio.gd")
var observations: Array[Dictionary]=[]

func press(n: Node,code: int) -> void:
	var key:=InputEventKey.new()
	key.physical_keycode=code
	key.pressed=true
	n._unhandled_input(key)

func timing(rate: int) -> void:
	var n=game()
	n.armory.attach_legacy(&"sword")
	expect(n.combat.equip(&"bow"),"owned bow")
	n.clock.rate=rate
	n.player.position=Vector2(1000,306)
	n.player.facing=Vector2.RIGHT
	await step(n,2)
	var origin: Vector2=n.player.position
	press(n,KEY_SPACE)
	Input.action_press(&"move_left"); Input.action_press(&"run")
	await step(n,5)
	Input.action_release(&"move_left"); Input.action_release(&"run")
	var pose: Dictionary=n.player.combat_pose()
	expect(pose.action==Pose.ARCHER_DRAW and pose.nocked and pose.bow_pull>3.0 and not pose.red,"ordinary string draw")
	expect(n.combat._shots.is_empty() and n.combat._pending_weapon==&"bow" and n.player.facing==Vector2.RIGHT and not n.player.running,"normal aim or preparation")
	expect(absf(n.player.position.x-origin.x+5.0*n.progression.walk_speed()*0.65/60.0)<0.2,"normal draw movement")
	expect(is_equal_approx(n.combat.resources.state.stamina,92.0),"normal draw cost")
	await step(n,6)
	expect(n.combat._shots.size()==1 and n.player.combat_pose().action==Pose.ARCHER_RELEASE,"ordinary projectile did not release")
	if not n.combat._shots.is_empty():
		var arrow: Node=n.combat._shots[0]
		expect(arrow.damage==2 and arrow.speed==Projectile.NORMAL_SPEED and arrow.direction==Vector2.RIGHT,"ordinary arrow changed")
	await step(n,180)
	expect(n.combat.resources.full(),"normal natural recovery")
	n.player.facing=Vector2.RIGHT
	origin=n.player.position
	press(n,KEY_Q)
	await step(n,1)
	expect(n.combat.special.active() and n.combat.special.state.direction==Vector2.RIGHT and is_equal_approx(n.combat.resources.state.stamina,80.0),"Q commitment")
	expect(n.hud._special_card.visible and n.hud._special_label.text.contains("سهم مركز"),"Q bow HUD")
	Input.action_press(&"move_left"); Input.action_press(&"run")
	press(n,KEY_V); press(n,KEY_SPACE); press(n,KEY_Q)
	await step(n,24)
	Input.action_release(&"move_left"); Input.action_release(&"run")
	pose=n.player.combat_pose()
	expect(pose.action==Pose.BOW_PIERCE_DRAW and pose.red and pose.nocked and pose.bow_pull>9.0 and pose.body.y>2.5,"focused draw pose")
	expect(n.player.position.is_equal_approx(origin) and n.combat.special.state.direction==Vector2.RIGHT and not n.dodge.active() and n.combat._shots.is_empty(),"charge moved/retargeted/fired early")
	expect(is_equal_approx(n.combat.resources.state.stamina,80.0) and not n.combat.can_switch_weapon(),"charge duplicate cost or switching")
	if rate==1:
		var saved: Dictionary=n._snapshot.capture(n)
		n=await roundtrip(n,"08e2a-bow-draw")
		expect(n._snapshot.capture(n)==saved and n.player.combat_pose()==pose,"focused charge restore")
	await step(n,13)
	expect(n.combat.special.active() and n.combat._shots.is_empty(),"early focus release")
	await step(n,1)
	expect(not n.combat.special.active() and n.combat._shots.size()==1 and n.player.combat_pose().action==Pose.BOW_PIERCE_RELEASE,"focused release timing")
	if not n.combat._shots.is_empty():
		var arrow: Node=n.combat._shots[0]
		expect(arrow.speed==Projectile.FOCUSED_SPEED and arrow.damage==4 and arrow.direction==Vector2.RIGHT and arrow.range_left>260.0 and arrow.piercing and arrow.pierced_id==&"","focused arrow definition")
	expect(n.combat._attack_cooldown>0.0 and not n.combat.can_switch_weapon(),"no release recovery")
	press(n,KEY_SPACE)
	await step(n,1)
	expect(n.combat._shots.size()==1 and n.combat.resources.state.stamina>=80.0,"release recovery bypass")
	if rate==1:
		var flight: Dictionary=n._snapshot.capture(n)
		for variant in range(6):
			var bad: Dictionary=flight.duplicate(true)
			match variant:
				0: bad.combat.shots[0].speed=461.0
				1: bad.combat.shots[0].damage=5
				2: bad.combat.shots[0].speed=Projectile.NORMAL_SPEED
				3: bad.combat.shots[0].range_left=300.0
				4: bad.combat.shots[0].pierced_id=&"unknown"
				5: bad.combat.shots[0].pierced_id=42
			expect(not n._snapshot.validate(bad).ok,"forged focused arrow accepted "+str(variant))
		n=await roundtrip(n,"08e2a-bow-flight")
		expect(n._snapshot.capture(n)==flight and n.combat._shots.size()==1,"focused airborne exact restore")
	await step(n,19)
	expect(n.combat.equip(&"axe"),"recovery should permit switch")
	var cooldown: float=n.combat.special.state.cooldown
	press(n,KEY_Q); await step(n,1)
	expect(cooldown>0.0 and not n.combat.special.active(),"shared Q cooldown reset by equip")
	await step(n,180)
	expect(n.combat._shots.is_empty() and n.combat.resources.full() and n.world_audit().valid,"flight expiry / resources / audit")
	observations.append({"world_rate":rate,"normal_windup":0.18,"focused_windup":0.65,"normal_damage":2,"focused_damage":4,"normal_cost":8,"focused_cost":20})
	n.free(); await process_frame

func place(t: Dictionary,position: Vector2) -> void:
	t.actor.position=position
	t.position=position

func collision_arena() -> void:
	var scene:=Node2D.new()
	root.add_child(scene)
	var actors:=Node2D.new()
	scene.add_child(actors)
	var p:=Actor.new()
	p.role=Actor.ROLE_PLAYER
	p.position=Vector2(2400,300)
	p.hp=20; p.max_hp=20
	actors.add_child(p)
	var c:=Combat.new()
	c.player=p; c.actors=actors
	c.armory.attach_legacy(&"bow"); c.weapon_id=&"bow"
	c.inventory={&"gel":0,&"hide":0,&"iron_ore":0}
	scene.add_child(c)
	c.set_region_active(&"forest",true)
	for i in range(4):
		place(c.threats[i],Vector2(2000+i*40,150))
		c.road_claims[c.threats[i].id]=1
	var front: Dictionary=c.threats[0]
	var rear: Dictionary=c.threats[1]
	var third: Dictionary=c.threats[2]
	place(front,p.position+Vector2(70,0))
	place(rear,p.position+Vector2(140,0))
	place(third,p.position+Vector2(210,0))
	var wall:=StaticBody2D.new()
	wall.collision_layer=1; wall.collision_mask=0
	wall.position=p.position+Vector2(35,-12)
	var shape:=CollisionShape2D.new()
	var rect:=RectangleShape2D.new(); rect.size=Vector2(4,40)
	shape.shape=rect; wall.add_child(shape); scene.add_child(wall)
	await physics_frame; await physics_frame
	expect(c.begin_special(Vector2.RIGHT),"wall charge")
	c.tick(0.64)
	expect(front.hp==6 and c._shots.is_empty(),"damage before bow release")
	c.tick(0.01)
	for i in 50: c.tick(1.0/60.0)
	expect(front.hp==6 and rear.hp==10 and c._shots.is_empty(),"focused shot passed wall")
	wall.free(); await physics_frame; await physics_frame
	for i in 180: c.tick(1.0/60.0)
	expect(c.begin_special(Vector2.RIGHT),"clear charge")
	for i in 90: c.tick(1.0/60.0)
	expect(front.hp==2 and rear.hp==8 and third.hp==4 and c._shots.is_empty(),"piercing arrow hits first full, second half, never third")
	c.attack(Vector2.RIGHT)
	for i in 45: c.tick(1.0/60.0)
	expect(front.hp==0 and rear.hp==8 and third.hp==4,"ordinary projectile stops at first target")
	for i in 180: c.tick(1.0/60.0)
	# Another wall placed after the surviving first target. The second
	# target must not be struck, even with a large physics step.
	var barrier:=StaticBody2D.new()
	barrier.collision_layer=1; barrier.collision_mask=0
	barrier.position=p.position+Vector2(180,-12)
	var barrier_shape:=CollisionShape2D.new()
	var barrier_rect:=RectangleShape2D.new(); barrier_rect.size=Vector2(4,40)
	barrier_shape.shape=barrier_rect; barrier.add_child(barrier_shape); scene.add_child(barrier)
	await physics_frame; await physics_frame
	expect(c.begin_special(Vector2.RIGHT),"wall after first target")
	c.tick(0.65)
	expect(rear.hp==4 and third.hp==4 and c._shots.is_empty(),"piercing stops at wall after contact")
	barrier.free(); await physics_frame; await physics_frame
	for i in 180: c.tick(1.0/60.0)
	expect(c.special.begin(&"bow",Vector2.RIGHT,1) and c.resources.spend_stamina(20.0),"legacy focused fixture")
	c.tick(0.65)
	expect(rear.hp==0 and third.hp==4 and c._shots.is_empty(),"legacy focused projectile remains first-hit only")
	expect(c.bow_cycle.remaining==2,"all focused shots independent of the ordinary cycle")
	for i in 60: c.tick(1.0/60.0)
	c.attack(Vector2.LEFT)
	for i in 50: c.tick(1.0/60.0)
	expect(c.bow_cycle.remaining==1,"ordinary miss consumes second slot")
	c.attack(Vector2.RIGHT)
	for i in 75: c.tick(1.0/60.0)
	expect(third.hp==1,"real third arrow adds one damage, without piercing")
	expect(c.bow_cycle.remaining==0 and c.bow_cycle.reload_left>0.0,"third contact leaves re-ready interval")
	scene.free(); await process_frame

func live_disk(rate: int) -> void:
	var n=game()
	n.armory.grant_test_weapons()
	expect(n.combat.equip(&"bow"),"owned bow for penetration")
	n.stream.ensure_region(&"hollow")
	n.player.position=Cave.OUTSIDE_PORTAL
	n._interact(); await step(n,2)
	n.clock.rate=rate
	var front: Dictionary=n.combat.threats[4]
	var rear: Dictionary={}
	for enemy in n.combat.all_threats():
		if enemy.id==Cave.ARCHER_ID: rear=enemy; break
	if rear.is_empty() or not is_instance_valid(rear.actor):
		expect(false,"active cave archer fixture")
		n.free(); await process_frame; return
	n.combat.test_enemy_motion=true
	n.combat.test_enemy_attacks=true
	n.combat.test_enemy_survive=true
	n.player.position=front.actor.position+Vector2(0,64)
	place(rear,front.actor.position+Vector2(0,-64))
	n.player.facing=Vector2.UP
	n._activate_player_camera()
	await step(n,2)
	var hp1: int=front.hp
	var hp2: int=rear.hp
	press(n,KEY_Q)
	await step(n,38)
	expect(front.hp==hp1 and rear.hp==hp2 and n.combat._shots.is_empty(),"no pre-release damage")
	for i in range(12):
		if front.hp<hp1: break
		await step(n,1)
	expect(front.hp==hp1-4 and rear.hp==hp2,"first full damage before second")
	if n.combat._shots.size()!=1:
		expect(false,"first contact continues in flight")
		n.free(); await process_frame; return
	var shot: Node=n.combat._shots[0]
	expect(shot.piercing and shot.pierced_id==front.id,"stable first hit identity")
	if rate==1:
		var saved: Dictionary=n._snapshot.capture(n)
		var bad: Dictionary=saved.duplicate(true)
		bad.combat.shots[0].pierced_id=&"forged_target"
		expect(not n._snapshot.validate(bad).ok,"unknown pierced ID rejected")
		n=await roundtrip(n,"bow-after-first-penetration")
		front=n.combat.threats[4]
		for enemy in n.combat.all_threats():
			if enemy.id==Cave.ARCHER_ID: rear=enemy; break
		n.combat.test_enemy_motion=true
		n.combat.test_enemy_attacks=true
		n.combat.test_enemy_survive=true
		expect(n._snapshot.capture(n)==saved and n.combat._shots[0].pierced_id==front.id,"exact saved flight and hit identity")
	await step(n,30)
	expect(front.hp==hp1-4 and rear.hp==hp2-2 and n.combat._shots.is_empty(),"no repeat first, half second, projectile removed")
	await step(n,190)
	expect(n.world_audit().valid and n._snapshot.validate(n._snapshot.capture(n)).ok and n.combat.resources.full(),"post-flight ledger and resource recovery")
	observations.append({"rate":rate,"first_damage":hp1-front.hp,"second_damage":hp2-rear.hp})
	n.free(); await process_frame

func cycle_model() -> void:
	var cycle:=Cycle.new()
	expect(cycle.capture().is_empty() and cycle.remaining==3,"legacy/full cycle has no extension")
	for count in [2,1,0]:
		expect(cycle.release() and cycle.remaining==count,"release consumes exactly one slot")
	expect(not cycle.release() and cycle.reload_left==Cycle.RELOAD,"fourth release rejected")
	cycle.advance(0.50)
	var saved:=cycle.capture()
	expect(Cycle.valid(saved) and saved.remaining==0 and is_equal_approx(saved.reload,0.60),"partial reload valid")
	var restored:=Cycle.new()
	restored.restore(saved)
	expect(restored.capture()==saved,"cycle model exact restore")
	restored.advance(0.60)
	expect(restored.remaining==3 and restored.capture().is_empty(),"reload restores all three together")
	for bad in [{"version":1,"remaining":3,"reload":0.0},{"version":1,"remaining":0,"reload":0.0},{"version":1,"remaining":1,"reload":0.1},{"version":1,"remaining":0,"reload":1.2},{"version":1,"remaining":1.5,"reload":0.0},{"version":1,"remaining":1,"reload":INF},{"version":2,"remaining":1,"reload":0.0}]:
		expect(not Cycle.valid(bad),"malformed cycle rejected")

func three_arrow_cycle(rate: int) -> void:
	var n=game()
	n.armory.grant_test_weapons()
	expect(n.combat.equip(&"bow"),"cycle owned bow")
	n.clock.rate=rate
	n.player.position=Vector2(1000,306)
	n.player.facing=Vector2.RIGHT
	await step(n,2)
	expect(n._momentum_view.visible and not n._momentum_view.show_gauge and n._momentum_view.displayed_arrows==3 and n.hud._special_card.visible,"three marks in timer mode")
	for index in range(2):
		n.combat.attack(Vector2.RIGHT)
		await step(n,5)
		expect(n.combat.bow_cycle.remaining==3-index and n.player.combat_pose().action==Pose.ARCHER_DRAW,"first two retain standard draw and slot until release")
		await step(n,6)
		expect(n.combat.bow_cycle.remaining==2-index and n._momentum_view.displayed_arrows==2-index,"slot consumed at launch")
		await step(n,52)
	expect(n.combat.equip(&"sword") and n.combat.bow_cycle.remaining==1,"swap keeps third slot")
	n._update_context(false)
	expect(not n._momentum_view.visible,"non-bow timer mode no overhead marks")
	expect(n.combat.equip(&"bow") and n.combat.bow_cycle.remaining==1,"reequip cannot refill")
	expect(n.combat.set_momentum_mode(true),"momentum display alongside arrow marks")
	n._update_context(false)
	expect(n._momentum_view.show_gauge and n._momentum_view.displayed_arrows==1 and not n.hud._special_card.visible,"one red mark beside original gauge")
	var old_stamina: float=n.combat.resources.state.stamina
	n.combat.attack(Vector2.RIGHT)
	await step(n,10)
	expect(n.combat._pending_weapon==&"bow" and n.combat._shots.is_empty() and n.combat.bow_cycle.remaining==1,"third still drawing beyond ordinary tell")
	expect(n.player.combat_pose().action==Pose.BOW_THIRD_DRAW and n.player.combat_pose().red and n.player.combat_pose().nocked,"distinct red third pose")
	expect(is_equal_approx(n.combat.resources.state.stamina,old_stamina-8.0),"same ordinary stamina cost")
	expect(not n.combat.equip(&"axe") and not n.combat.can_roll_during_attack(),"third draw committed")
	if rate==1:
		var saved: Dictionary=n._snapshot.capture(n)
		expect(saved.extensions[&"bow_cycle"].remaining==1,"pending third saved")
		var bad: Dictionary=saved.duplicate(true)
		bad.extensions.erase(&"bow_cycle")
		expect(not n._snapshot.validate(bad).ok,"third draw cannot be restored without cycle")
		n=await roundtrip(n,"bow-third-draw")
		expect(n.player.combat_pose().action==Pose.BOW_THIRD_DRAW and n._snapshot.capture(n)==saved,"third pose and charge exactly restored")
	await step(n,7)
	expect(n.combat._shots.is_empty() and n.combat._pending_weapon==&"bow","no early third release")
	for i in range(3):
		if n.combat._pending_weapon==&"": break
		await step(n,1)
	expect(n.combat._shots.size()==1 and n.combat.bow_cycle.remaining==0 and n._momentum_view.displayed_arrows==0,"third release starts reload")
	if not n.combat._shots.is_empty():
		var arrow: Node=n.combat._shots[0]
		expect(arrow.third and not arrow.piercing and arrow.speed==Projectile.NORMAL_SPEED and arrow.damage==3 and arrow.direction==Vector2.RIGHT,"third projectile identity")
		expect(n.combat.hit_audio.last_kind==Audio.BOW_THIRD_RELEASE,"distinct release audio event")
		if rate==1:
			var flight: Dictionary=n._snapshot.capture(n)
			var bad: Dictionary=flight.duplicate(true)
			bad.combat.shots[0].third=false
			expect(not n._snapshot.validate(bad).ok,"forged third marker rejected")
			bad=flight.duplicate(true)
			bad.combat.shots[0].damage=4
			expect(not n._snapshot.validate(bad).ok,"forged third damage rejected")
			n=await roundtrip(n,"bow-third-flight")
			expect(n._snapshot.capture(n)==flight and n.combat._shots.size()==1 and n.combat._shots[0].third,"third projectile and reload disk parity")
	await step(n,20)
	expect(n.combat.bow_cycle.remaining==0 and n.combat.bow_cycle.reload_left>0.0,"reload survives recovery")
	var before: float=n.combat.resources.state.stamina
	n.combat.attack(Vector2.RIGHT)
	expect(n.combat._pending_weapon==&"" and n.combat.resources.state.stamina==before,"fourth click during reload does not consume stamina")
	var position_before: Vector2=n.player.position
	Input.action_press(&"move_left")
	await step(n,8)
	Input.action_release(&"move_left")
	expect(n.player.position.distance_to(position_before)>8.0 and n.combat.bow_cycle.remaining==0,"reload allows walking")
	var remaining: float=n.combat.bow_cycle.reload_left
	expect(n.combat.equip(&"axe") and n.combat.equip(&"bow") and n.combat.bow_cycle.reload_left==remaining,"swap cannot reset reload")
	if rate==1:
		n=await roundtrip(n,"bow-reload")
		expect(n.combat.bow_cycle.remaining==0 and is_equal_approx(n.combat.bow_cycle.reload_left,remaining),"reload clock resumes exactly")
	await step(n,ceili(remaining*60.0)+1)
	expect(n.combat.bow_cycle.remaining==3 and n._momentum_view.displayed_arrows==3 and not n._snapshot.capture(n).extensions.has(&"bow_cycle"),"real-time full reload removes extension")
	n.combat.momentum.points=100
	expect(n.combat.begin_special(Vector2.RIGHT),"focused bow still available")
	await step(n,90)
	expect(n.combat.bow_cycle.remaining==3 and n.combat.momentum.points==0,"focus spends momentum but no ordinary slots")
	expect(n.world_audit().valid and n._snapshot.validate(n._snapshot.capture(n)).ok,"cycle world audit and save valid")
	observations.append({"rate":rate,"ordinary_draw":0.18,"third_draw":0.30,"third_damage":3,"reload_seconds":Cycle.RELOAD,"cycle_cost":24})
	n.free(); await process_frame

func run() -> void:
	cycle_model()
	for rate in [1,2,4]:
		await timing(rate)
		await three_arrow_cycle(rate)
		await live_disk(rate)
	await collision_arena()
	var proof: Dictionary={"checks":checks,"errors":errors,"observations":observations,"godot":Engine.get_version_info().string,"method":"real Q/normal input; three ordinary releases, longer red third draw, hit and miss accounting, reload movement and switch, overhead marks, third draw/flight/reload disk parity x1/x2/x4; versioned kneeling and legacy bow; bounded two-target swept collision"}
	print("CARLOS_PLAYER_BOW ",JSON.stringify(proof))
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):
			var folder:=arg.trim_prefix("--output=")
			DirAccess.make_dir_recursive_absolute(folder)
			var file:=FileAccess.open(folder.path_join("bow.json"),FileAccess.WRITE)
			if file!=null: file.store_string(JSON.stringify(proof,"\t"))
	quit(0 if errors.is_empty() else 1)
