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
	await step(n,1)
	expect(n.combat._pending_weapon==&"" and n.player.combat_pose().action==&"spear_recover","normal contact tick")
	expect(is_equal_approx(n.combat.resources.state.stamina,91.0),"normal double charge")
	await step(n,180)
	expect(n.combat.resources.full() and n.player.combat_pose().action==Pose.IDLE,"normal recovery")
	n.player.facing=Vector2.RIGHT
	origin=n.player.position
	press(n,KEY_Q); await step(n,1)
	expect(n.combat.special.active() and is_equal_approx(n.combat.resources.state.stamina,82.0),"Q cost")
	expect(n.hud._special_label.text.contains("طعنة مركزة"),"Q HUD")
	Input.action_press(&"move_left"); Input.action_press(&"run")
	press(n,KEY_SPACE); press(n,KEY_V); press(n,KEY_Q)
	await step(n,15)
	Input.action_release(&"move_left"); Input.action_release(&"run")
	pose=n.player.combat_pose()
	expect(pose.action==&"spear_focus_load" and pose.spear_focused and pose.hand.x<2.0,"focused linear load")
	expect(n.player.position.is_equal_approx(origin) and not n.dodge.active() and n.combat.special.state.direction==Vector2.RIGHT,"Q movement or retarget")
	expect(is_equal_approx(n.combat.resources.state.stamina,82.0) and not n.combat.can_switch_weapon(),"Q duplicate cost or switch")
	if rate==1:
		var saved: Dictionary=n._snapshot.capture(n)
		n=await roundtrip(n,"08e2c-spear-focus")
		expect(n._snapshot.capture(n)==saved and n.player.combat_pose()==pose,"Q load restore")
	await step(n,3)
	expect(n.combat.special.active(),"early focused contact")
	await step(n,1)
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
	expect(is_equal_approx(n.combat.resources.state.stamina,82.0) and not n.combat.can_switch_weapon(),"Q recovery attack or switch")
	# Unlike the heavy axe, allow a funded roll after spear contact.
	# The original cooldown must remain; no refund or repeated hit.
	press(n,KEY_V); await step(n,1)
	expect(n.dodge.active() and is_equal_approx(n.combat.resources.state.stamina,64.0),"post-contact escape not funded correctly")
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
	expect(c.begin_special(Vector2.RIGHT),"wall Q")
	c.tick(0.31)
	expect(near.hp==6 and far.hp==10 and side.hp==4,"early Q damage")
	c.tick(0.01)
	expect(near.hp==6 and far.hp==10 and side.hp==4 and c.progression.state.masteries[&"spear"].xp==0,"wall or miss awarded damage/mastery")
	wall.free(); await physics_frame; await physics_frame
	settle(c)
	expect(c.begin_special(Vector2.RIGHT),"near Q")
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
	expect(c.begin_special(Vector2.RIGHT),"tip Q")
	c.tick(0.32)
	expect(far.hp==6 and near.hp==3 and side.hp==4,"tip damage 4, nearest-only or aim incorrect")
	expect(c.progression.state.masteries[&"spear"].xp==70 and c.progression.state.encounters[far.id].player_damage==4,"tip damage not credited exactly")
	settle(c)
	place(far,p.position+Vector2(86,0))
	# This target is in distance but outside the narrow focused cone.
	place(side,p.position+Vector2(55,20))
	await physics_frame; await physics_frame
	expect(c.begin_special(Vector2.RIGHT),"range and cone miss")
	c.tick(0.32)
	expect(far.hp==6 and side.hp==4 and near.hp==3 and c.progression.state.masteries[&"spear"].xp==70,"focused range/cone or rear rejection")
	observations.append({"near_damage":6-near.hp,"tip_damage":10-far.hp,"side_untouched":side.hp==4,"mastery_xp":c.progression.state.masteries[&"spear"].xp})
	scene.free(); await process_frame

func run() -> void:
	for rate in [1,2,4]: await timing(rate)
	await arena()
	var proof: Dictionary={"checks":checks,"errors":errors,"observations":observations,"godot":Engine.get_version_info().string,"method":"real shop and input, phase clocks, disk restore, actual wall/range/cone/nearest contacts, credited spear mastery; isolated geometry fixture"}
	print("CARLOS_PLAYER_SPEAR ",JSON.stringify(proof))
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):
			var folder:=arg.trim_prefix("--output=")
			DirAccess.make_dir_recursive_absolute(folder)
			var file:=FileAccess.open(folder.path_join("spear.json"),FileAccess.WRITE)
			if file!=null: file.store_string(JSON.stringify(proof,"\t"))
	quit(0 if errors.is_empty() else 1)
