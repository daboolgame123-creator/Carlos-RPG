extends "res://verify_cave_guardian.gd"
const Pose=preload("res://combat_pose.gd")
const Special=preload("res://player_special.gd")
const Hammer=preload("res://hammer_action.gd")
var observations: Array[Dictionary]=[]

func press(n: Node,code: int) -> void:
	var key:=InputEventKey.new()
	key.physical_keycode=code
	key.pressed=true
	n._unhandled_input(key)

func timing(rate: int) -> void:
	var n=game()
	n.armory.attach_legacy(&"sword")
	expect(n.combat.equip(&"axe"),"owned axe")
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
	expect(pose.action==&"axe_load" and pose.has("support_hand") and pose.weapon_angle<0.0,"normal two-handed load")
	expect(n.combat._pending_weapon==&"axe" and n.player.facing==Vector2.RIGHT and not n.player.running,"normal aim changed")
	var normal_distance: float=origin.x-n.player.position.x
	expect(absf(normal_distance-6.0*n.progression.walk_speed()*0.55/60.0)<0.2,"normal draw movement")
	expect(is_equal_approx(n.combat.resources.state.stamina,88.0),"normal axe cost")
	if rate==1:
		var saved: Dictionary=n._snapshot.capture(n)
		n=await roundtrip(n,"08e2b-axe-load")
		expect(n._snapshot.capture(n)==saved and n.player.combat_pose()==pose,"ordinary axe load restore")
	press(n,KEY_V); press(n,KEY_SPACE); press(n,KEY_Q)
	await step(n,5)
	expect(n.combat._pending_weapon==&"axe" and not n.dodge.active() and not n.combat.special.active() and is_equal_approx(n.combat.resources.state.stamina,88.0),"normal preparation overlap")
	await step(n,2)
	expect(n.combat._pending_weapon==&"" and n.player.combat_pose().action==&"axe_recover","normal axe follow-through")
	await step(n,180)
	expect(n.combat.resources.full() and n.player.combat_pose().action==Pose.IDLE,"ordinary recovery")
	n.player.facing=Vector2.RIGHT
	origin=n.player.position
	press(n,KEY_Q); await step(n,1)
	expect(n.combat.special.active() and is_equal_approx(n.combat.resources.state.stamina,72.0),"focus cost")
	Input.action_press(&"move_left"); Input.action_press(&"run")
	press(n,KEY_SPACE); press(n,KEY_V); press(n,KEY_Q)
	await step(n,17)
	Input.action_release(&"move_left"); Input.action_release(&"run")
	pose=n.player.combat_pose()
	expect(pose.action==&"hammer_load" and pose.axe_heavy and pose.weapon_angle<-1.0 and pose.hand.y<-12.0,"focused overhead load")
	expect(n.player.position.is_equal_approx(origin) and not n.dodge.active() and n.combat.special.state.direction==Vector2.RIGHT,"focus retargeted or moved")
	expect(is_equal_approx(n.combat.resources.state.stamina,72.0) and not n.combat.can_switch_weapon(),"focus duplicate cost")
	if rate==1:
		var loaded: Dictionary=n._snapshot.capture(n)
		n=await roundtrip(n,"08e2b-axe-focus")
		expect(n._snapshot.capture(n)==loaded and n.player.combat_pose()==pose,"focused load restore")
	await step(n,7)
	expect(n.combat.special.hammer_active() and n.player.position.is_equal_approx(origin),"charge stayed planted")
	await step(n,9)
	expect(n.combat.special.hammer_active() and n.player.combat_pose().action==&"hammer_leap" and n.player.position.x-origin.x>10.0 and n.player.facing==Vector2.RIGHT,"real committed leap")
	if rate==1:
		var airborne: Dictionary=n._snapshot.capture(n)
		n=await roundtrip(n,"hammer-mid-leap")
		expect(n._snapshot.capture(n)==airborne and n.player.combat_pose().action==&"hammer_leap","leap disk parity")
	await step(n,7)
	expect(n.combat.special.active(),"early slam")
	await step(n,1)
	expect(not n.combat.special.active() and n.combat.axe_focus_recovering() and n.player.combat_pose().action==&"hammer_land","missing committed landing")
	expect(absf(n.player.position.x-origin.x-Hammer.DISTANCE)<0.25,"actual leap distance")
	expect(is_equal_approx(n.combat._attack_cooldown,Hammer.RECOVERY),"focused recovery clock")
	if rate==1:
		var recovery: Dictionary=n._snapshot.capture(n)
		pose=n.player.combat_pose()
		n=await roundtrip(n,"08e2b-axe-focus-recover")
		expect(n._snapshot.capture(n)==recovery and n.player.combat_pose()==pose,"focus recovery restore")
	origin=n.player.position
	Input.action_press(&"move_left"); Input.action_press(&"run")
	press(n,KEY_V); press(n,KEY_SPACE); press(n,KEY_Q)
	await step(n,8)
	expect(n.player.position.is_equal_approx(origin),"impact ring remains planted")
	await step(n,6)
	Input.action_release(&"move_left"); Input.action_release(&"run")
	var recovery_distance: float=origin.x-n.player.position.x
	expect(n.combat.axe_focus_recovering() and not n.dodge.active() and not n.player.running and not n.combat.can_switch_weapon(),"focused recovery bypass")
	expect(absf(recovery_distance-6.0*n.progression.walk_speed()*0.45/60.0)<0.2 and n.player.facing==Vector2.RIGHT,"focused recovery movement")
	expect(absf(n.combat.resources.state.stamina-(72.0+20.0*(Hammer.WINDUP+14.0/60.0-0.60)))<0.1,"recovery charged again or regenerated incorrectly")
	await step(n,14)
	expect(not n.combat.axe_focus_recovering() and n.combat.can_switch_weapon() and n.player.combat_pose().action==Pose.IDLE,"focus recovery did not end")
	expect(n.combat.equip(&"sword"),"switch after full recovery")
	press(n,KEY_Q); await step(n,1)
	expect(not n.combat.sword_focus_active() and n.combat.special.state.cooldown>0.0,"shared focus cooldown bypass")
	await step(n,180)
	expect(n.combat.resources.full() and n.world_audit().valid,"natural resource recovery / world audit")
	observations.append({"rate":rate,"normal_draw_displacement":normal_distance,"focused_recovery_displacement":recovery_distance,"normal_cost":12,"focus_cost":28,"normal_windup":0.20,"focus_windup":Hammer.WINDUP,"focus_recovery":Hammer.RECOVERY,"leap":Hammer.DISTANCE})
	n.free(); await process_frame

func run() -> void:
	for rate in [1,2,4]: await timing(rate)
	var proof: Dictionary={"checks":checks,"errors":errors,"observations":observations,"godot":Engine.get_version_info().string,"method":"actual input, motion, phase clocks and disk restore; damage/armor/nearest contact checked by existing special suite"}
	print("CARLOS_PLAYER_AXE ",JSON.stringify(proof))
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):
			var folder:=arg.trim_prefix("--output=")
			DirAccess.make_dir_recursive_absolute(folder)
			var file:=FileAccess.open(folder.path_join("axe.json"),FileAccess.WRITE)
			if file!=null: file.store_string(JSON.stringify(proof,"\t"))
	quit(0 if errors.is_empty() else 1)
