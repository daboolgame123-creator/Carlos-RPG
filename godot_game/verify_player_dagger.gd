extends "res://verify_cave_guardian.gd"
const Pose=preload("res://combat_pose.gd")
const Special=preload("res://player_special.gd")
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
	expect(pose.action==&"dagger_strike" and not pose.dagger_focused and not pose.has("support_hand"),"fast one-handed strike")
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
	var moved: float=origin.x-n.player.position.x
	expect(pose.action==&"dagger_focus_load" and pose.dagger_focused and pose.hand.x<5.0,"focused preparation pose")
	expect(absf(moved-5.0*n.progression.walk_speed()*Special.DAGGER_MOVE_FACTOR/60.0)<0.2,"focused dagger movement")
	expect(n.player.facing==Vector2.RIGHT and n.combat.special.state.direction==Vector2.RIGHT and not n.player.running and not n.dodge.active(),"focused aim or sprint/roll bypass")
	expect(is_equal_approx(n.combat.resources.state.stamina,88.0) and not n.combat.can_switch_weapon(),"focus duplicate cost or switch")
	if rate==1:
		var saved: Dictionary=n._snapshot.capture(n)
		n=await roundtrip(n,"08e2d-dagger-focus")
		expect(n._snapshot.capture(n)==saved and n.player.combat_pose()==pose,"focus windup restore")
	await step(n,4)
	expect(n.combat.special.active(),"early focused contact")
	await step(n,1)
	pose=n.player.combat_pose()
	expect(not n.combat.special.active() and n.combat.dagger_focus_recovering() and pose.action==&"dagger_focus_recover","Q contact and recovery")
	expect(is_equal_approx(n.combat._attack_cooldown,Special.DAGGER_RECOVERY),"recovery clock")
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
	observations.append({"rate":rate,"normal_cost":4,"focused_cost":12,"focused_walk_displacement":moved,"focused_windup":0.18,"focused_recovery":0.20})
	n.free(); await process_frame

func place(t: Dictionary,position: Vector2,heading: Vector2) -> void:
	t.actor.position=position
	t.actor.facing=heading
	t.position=position
	t.aim=heading

func settle(c: Node) -> void:
	for i in 190: c.tick(1.0/60.0)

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
	expect(c.begin_special(Vector2.RIGHT),"blocked focus")
	c.tick(0.17)
	expect(near.hp==6 and far.hp==10 and side.hp==4,"damage before commitment contact")
	c.tick(0.01)
	expect(near.hp==6 and far.hp==10 and side.hp==4 and c.progression.state.masteries[&"dagger"].xp==0,"blocked hit awarded damage")
	wall.free(); await physics_frame; await physics_frame
	settle(c)
	expect(c.begin_special(Vector2.RIGHT),"front focus")
	c.tick(0.18)
	expect(near.hp==4 and far.hp==10 and side.hp==4,"front focus wrong damage or nearest selection")
	expect(c.progression.state.masteries[&"dagger"].xp==20,"front damage attribution")
	settle(c)
	place(near,p.position+Vector2(21,0),Vector2.UP)
	await physics_frame; await physics_frame
	expect(c.begin_special(Vector2.RIGHT),"side facing focus")
	c.tick(0.18)
	expect(near.hp==2 and far.hp==10 and side.hp==4,"side-facing target received rear bonus")
	settle(c)
	place(near,p.position+Vector2(-22,0),Vector2.RIGHT)
	place(far,p.position+Vector2(22,0),Vector2.LEFT)
	await physics_frame; await physics_frame
	expect(c.begin_special(Vector2.RIGHT),"turning target focus")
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
	expect(c.begin_special(Vector2.RIGHT),"miss fixture")
	c.tick(0.18)
	expect(far.hp==6 and near.hp==2 and side.hp==4 and c.progression.state.masteries[&"dagger"].xp==80,"range/cone/rear miss awarded damage")
	observations.append({"front_damage":2,"side_facing_damage":2,"back_damage":3,"ordinary_back_damage":1,"mastery_xp":c.progression.state.masteries[&"dagger"].xp})
	scene.free(); await process_frame

func run() -> void:
	for rate in [1,2,4]: await timing(rate)
	await arena()
	var proof: Dictionary={"checks":checks,"errors":errors,"observations":observations,"godot":Engine.get_version_info().string,"method":"actual shop, queued input, real-time movement, disk restore and physical nearest-target contact; facing at impact determines focused back bonus"}
	print("CARLOS_PLAYER_DAGGER ",JSON.stringify(proof))
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):
			var folder:=arg.trim_prefix("--output=")
			DirAccess.make_dir_recursive_absolute(folder)
			var file:=FileAccess.open(folder.path_join("dagger.json"),FileAccess.WRITE)
			if file!=null: file.store_string(JSON.stringify(proof,"\t"))
	quit(0 if errors.is_empty() else 1)
