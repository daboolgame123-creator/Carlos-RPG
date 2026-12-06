extends "res://verify_cave_guardian.gd"
const Pose = preload("res://combat_pose.gd")

func press(n: Node,keycode: int) -> void:
	var key:=InputEventKey.new()
	key.physical_keycode=keycode
	key.pressed=true
	n._unhandled_input(key)

func sampling() -> void:
	for action in [Pose.IDLE,Pose.SWORD,Pose.ROLL,Pose.GUARD,Pose.SPECIAL,Pose.GOBLIN,Pose.GOBLIN_HEAVY,Pose.GOBLIN_HEAVY_IMPACT,Pose.GOBLIN_EVADE]:
		for aim in [Vector2.RIGHT,Vector2.LEFT,Vector2.UP,Vector2.DOWN,Vector2(1,1).normalized()]:
			for progress in [0.0,0.25,0.5,0.75,1.0]:
				var pose:=Pose.sample(action,aim,progress)
				expect(pose.body.is_finite() and pose.hand.is_finite() and pose.scale.is_finite() and is_finite(pose.angle) and is_finite(pose.weapon_angle),"invalid pose "+str(action))
				expect(pose.action==action and pose.roll==(action==Pose.ROLL) and pose.body.length()<=12.0 and pose.hand.length()<=30.0,"unbounded pose "+str(action))
	var start:=Pose.sample(Pose.SWORD,Vector2.RIGHT,0.0)
	var middle:=Pose.sample(Pose.SWORD,Vector2.RIGHT,0.38)
	var end:=Pose.sample(Pose.SWORD,Vector2.RIGHT,1.0)
	expect(start.hand!=middle.hand and start.weapon_angle!=middle.weapon_angle and middle.body!=end.body,"sword does not animate body and weapon")
	expect(end.body.is_zero_approx() and is_zero_approx(end.angle) and end.hand.is_equal_approx(Pose.sample(Pose.IDLE,Vector2.RIGHT,0.0).hand),"sword fails to return to idle")
	var load_pose:=Pose.sample(Pose.GOBLIN,Vector2.RIGHT,1.0)
	expect(load_pose.body.x<0.0 and load_pose.weapon_angle<0.0 and load_pose.hand!=start.hand,"goblin windup fails to load club")
	var roll:=Pose.sample(Pose.ROLL,Vector2.RIGHT,0.5)
	expect(roll.roll and is_equal_approx(roll.angle,PI) and roll.scale.y<1.0,"roll lacks tucked silhouette")
	var roll_start:=Pose.sample(Pose.ROLL,Vector2.RIGHT,0.0)
	var roll_end:=Pose.sample(Pose.ROLL,Vector2.RIGHT,1.0)
	expect(roll_start.joints.head!=roll.joints.head and roll_start.joints.front_knee!=roll.joints.front_knee and roll_start.joints.front_hand!=roll.joints.front_hand,"roll rotates a rigid body without articulated joints")
	expect(roll_start.joints==roll_end.joints and is_equal_approx(roll_end.angle,TAU),"roll does not unfold into standing pose")
	expect(roll.joints.front_knee!=roll.joints.back_knee and roll.joints.front_foot!=roll.joints.back_foot,"roll legs collapsed into a single shape")

func player_actions() -> void:
	var n=game()
	n.player.position=Vector2(1000,306)
	await physics_frame; await physics_frame
	expect(n.player.combat_pose().action==Pose.IDLE,"fresh player not idle")
	n.combat.attack(Vector2.RIGHT)
	var contact: Dictionary=n.player.combat_pose()
	expect(contact.action==&"sword_combo_1" and n.combat._pending_weapon==&"" and n.combat._attack_cooldown>0.0,"sword preparation pose lost")
	await step(n,6)
	var follow: Dictionary=n.player.combat_pose()
	expect(follow.action==&"sword_combo_1" and follow.hand!=contact.hand and follow.body!=contact.body,"sword body/weapon did not advance")
	var saved: Dictionary=n._snapshot.capture(n)
	n=await roundtrip(n,"sword-presentation")
	expect(n.player.combat_pose()==follow and n._snapshot.capture(n)==saved,"pose failed to derive from restored effect")
	await step(n,30)
	expect(n.player.combat_pose().action==Pose.IDLE,"sword recovery did not finish")
	var before: Vector2=n.player.position
	Input.action_press(&"move_right"); press(n,KEY_V)
	await step(n,1)
	Input.action_release(&"move_right")
	expect(n.player.combat_pose().roll,"roll visual did not activate")
	await step(n,5)
	var rolled: Dictionary=n.player.combat_pose()
	expect(rolled.roll and rolled.angle>1.0 and rolled.angle<TAU,"roll did not rotate")
	var rolling: Dictionary=n._snapshot.capture(n)
	n=await roundtrip(n,"roll-presentation")
	expect(n.dodge.active() and n.player.combat_pose().roll and n._snapshot.capture(n)==rolling,"roll restore not derived")
	await physics_frame; await physics_frame
	await step(n,6)
	expect(absf(n.player.position.x-before.x-68.0)<0.6,"presentation altered dodge displacement")
	await step(n,1)
	expect(n.player.combat_pose().action==Pose.IDLE,"roll did not return to idle")
	await step(n,45)
	n.player.facing=Vector2.RIGHT
	press(n,KEY_F); await step(n,1)
	var guarded: Dictionary=n.player.combat_pose()
	expect(guarded.action==Pose.GUARD and is_equal_approx(guarded.weapon_angle,PI*0.5),"guard blade pose missing")
	await step(n,73)
	press(n,KEY_Q); await step(n,9)
	expect(n.player.combat_pose().action==&"sword_combo_4" and n.player.combat_pose().body.length()>0.1,"focused sword pose did not prepare")
	expect(n.world_audit().valid and n._snapshot.validate(n._snapshot.capture(n)).ok,"presentation changed model validity")
	n.free(); await process_frame

func goblin_actions() -> void:
	var n=game()
	n.stream.ensure_region(&"hollow"); n.player.position=Cave.OUTSIDE_PORTAL
	n._interact(); await step(n,2)
	var enemy: Dictionary=n.combat.threats[4]
	n.player.position=Cave.GOBLIN_HOME+Vector2(0,36)
	await step(n,1)
	expect(enemy.windup>0.0 and enemy.actor.goblin_pose().action==Pose.GOBLIN,"actual goblin did not prepare")
	var start: Dictionary=enemy.actor.goblin_pose()
	var hp: int=n.player.hp
	await step(n,16)
	var loaded: Dictionary=enemy.actor.goblin_pose()
	expect(loaded.action==Pose.GOBLIN and loaded.body!=start.body and loaded.weapon_angle!=start.weapon_angle and n.player.hp==hp,"goblin preparation did not animate")
	var saved: Dictionary=n._snapshot.capture(n)
	n=await roundtrip(n,"goblin-presentation")
	enemy=n.combat.threats[4]
	expect(enemy.actor.goblin_pose()==loaded and n._snapshot.capture(n)==saved,"goblin pose lost on restore")
	await step(n,13)
	expect(n.player.hp==hp-1 and enemy.actor.goblin_pose().action==Pose.SWORD,"impact pose/damage mismatch")
	n.player.position=enemy.actor.position+Vector2(20,0)
	n.player.facing=Vector2.LEFT
	# After the quick impact there must still be a stationary opening.
	# The new committed evade starts after 0.24s of recovery, not during the
	# original recovery. Assert both sides of that transition and exit.
	await step(n,12)
	expect(enemy.actor.evade_progress<0.0 and not enemy.actor.guarding,"quick recovery lost its punishable opening")
	var rested: Vector2=enemy.actor.position
	await step(n,4)
	expect(enemy.actor.goblin_pose().action==Pose.GOBLIN_EVADE and enemy.actor.position==rested,"evade did not begin with a stationary crouch")
	await step(n,22)
	expect(enemy.actor.goblin_pose().action==Pose.IDLE and enemy.actor.evade_progress<0.0,"goblin evade pose stuck")
	expect(n.world_audit().valid,"goblin presentation altered ledger")
	n.free(); await process_frame

func run() -> void:
	sampling()
	await player_actions()
	await goblin_actions()
	print("CARLOS_COMBAT_POSES ",JSON.stringify({"checks":checks,"errors":errors,"godot":Engine.get_version_info().string,"method":"pure body/hand sampling; actual sword, roll, guard, special and goblin impact; disk parity"}))
	quit(0 if errors.is_empty() else 1)
