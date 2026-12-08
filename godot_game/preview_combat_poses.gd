extends SceneTree
## Render actual in-game poses; fixture positioning only.
const Scene=preload("res://game.tscn")
const Cave=preload("res://cave_interior.gd")
const Pose=preload("res://combat_pose.gd")
var world: Node
var folder:=""
var shots:=[]
var errors: Array[String]=[]

func _initialize() -> void: call_deferred("run")
func step(frames: int) -> void:
	for i in frames:
		world._physics_process(1.0/60.0)
		await physics_frame

func press(code: int) -> void:
	var event:=InputEventKey.new()
	event.physical_keycode=code
	event.pressed=true
	world._unhandled_input(event)

func shot(label: String) -> void:
	world._update_environment()
	world._update_context()
	world.hud._toast_card.hide()
	world._activate_player_camera()
	await process_frame; await process_frame; await RenderingServer.frame_post_draw
	var path:=folder.path_join(label+".png")
	var saved:=root.get_texture().get_image().save_png(path)==OK
	if not saved: errors.append("render "+label)
	var goblin: Dictionary=world.combat.threats[4]
	var enemy_pose: Dictionary=goblin.actor.goblin_pose() if is_instance_valid(goblin.actor) else {}
	var player_pose: Dictionary=world.player.combat_pose()
	var archer_data: Dictionary=world.combat.extra_threats[2]
	var archer_pose: Dictionary=archer_data.actor.archer_pose() if is_instance_valid(archer_data.actor) else {}
	var deep: Dictionary=world.combat.extra_threats[5]
	var deep_pose: Dictionary=deep.actor.archer_pose() if is_instance_valid(deep.actor) else {}
	var boss: Dictionary=world.combat.extra_threats[3]
	var boss_pose: Dictionary=boss.actor.guardian_pose() if is_instance_valid(boss.actor) else {}
	shots.append({"guardian_action":str(boss_pose.get("action","")),"guardian_mode":boss.step_clock,"guardian_charge":boss.lunge,"guardian_hp":boss.hp,"deep_archer_action":str(deep_pose.get("action","")),"deep_archer_red":deep_pose.get("red",false),"deep_archer_windup":deep.windup,"archer_action":str(archer_pose.get("action","")),"archer_windup":archer_data.windup,"name":label,"saved":saved,"player_action":str(player_pose.action),"goblin_action":str(enemy_pose.get("action","")),"player_hp":world.player.hp,"enemy_hp":goblin.hp,"windup":goblin.windup,"sword_angle":player_pose.weapon_angle,"goblin_angle":enemy_pose.get("weapon_angle",0.0)})

# Separate real encounter for the new enemy phases. Positioning the
# player is a fixture; do not set enemy timers, damage, pose or state.
func preview_enemy_defense() -> void:
	world.free()
	await process_frame
	world=Scene.instantiate()
	world.boot_mode=&"fresh"; world.persistence_enabled=false
	root.add_child(world)
	world.set_process(false); world.set_physics_process(false); world.clock.set_process(false)
	world.stream.ensure_region(&"hollow")
	world.player.position=Cave.OUTSIDE_PORTAL
	world._interact(); await step(2)
	var g: Dictionary=world.combat.threats[4]
	world.player.position=g.actor.position+Vector2(0,36)
	await step(1)
	world.player.position=g.actor.position+Vector2(20,0)
	world.player.facing=Vector2.LEFT
	await step(28)
	for i in range(50):
		if g.actor.evade_progress>=0.0: break
		await step(1)
	if g.actor.goblin_pose().action!=Pose.GOBLIN_EVADE:
		errors.append("actual enemy evade preparation not reached")
		return
	var origin: Vector2=g.actor.position
	await step(4)
	await shot("13-goblin-evade-preparation")
	if g.actor.goblin_pose().action!=Pose.GOBLIN_EVADE or g.actor.position.distance_to(origin)>0.1:
		errors.append("evade preparation did not stay stationary")
	await step(10)
	await shot("14-goblin-evade-motion")
	if g.actor.goblin_pose().action!=Pose.GOBLIN_EVADE or g.actor.position.distance_to(origin)<=0.1:
		errors.append("evade motion not rendered")
	# Observe the open cycle then a pressured guard from either attack.
	# No test changes any enemy timer, decision or pose.
	for i in range(300):
		world.player.position=g.actor.position+Vector2(0,30)
		world.player.facing=Vector2.UP
		await step(1)
		if g.actor.guarding: break
	if g.actor.goblin_pose().action!=Pose.GUARD:
		errors.append("actual enemy guard not reached")
		return
	await shot("15-goblin-club-brace")

func preview_reactive_guard() -> void:
	world.free()
	await process_frame
	world=Scene.instantiate()
	world.boot_mode=&"fresh"; world.persistence_enabled=false
	root.add_child(world)
	world.set_process(false); world.set_physics_process(false); world.clock.set_process(false)
	world.stream.ensure_region(&"hollow")
	world.player.position=Cave.OUTSIDE_PORTAL
	world._interact(); await step(2)
	var g: Dictionary=world.combat.threats[4]
	world.player.position=g.actor.position+Vector2(0,32)
	await step(1)
	world.combat.attack(Vector2.UP)
	await step(6)
	if g.hp!=5 or g.windup<=0.0:
		errors.append("reactive preview initial sword hit not confirmed")
		return
	for i in range(80):
		if g.actor.guarding: break
		world.player.facing=Vector2.DOWN
		await step(1)
	if not g.actor.guarding:
		errors.append("reactive preview guard not reached")
		return
	await shot("16-goblin-after-hit-brace")
	await step(7)
	var hp: int=g.hp
	world.combat.attack((g.actor.position-world.player.position).normalized())
	await step(6)
	if g.hp!=hp-1 or g.actor.hit_feedback.kind!=&"armor" or world.combat.hit_audio.last_kind!=&"armor":
		errors.append("reactive preview metallic guard contact missing")
		return
	await shot("17-goblin-guard-metal-impact")

func preview_cave_archer() -> void:
	world.free()
	await process_frame
	world=Scene.instantiate()
	world.boot_mode=&"fresh"; world.persistence_enabled=false
	root.add_child(world)
	world.set_process(false); world.set_physics_process(false); world.clock.set_process(false)
	world.lifecycle.advance(world.clock.hours,world.player.position)
	world.stream.ensure_region(&"hollow")
	world.player.position=Cave.OUTSIDE_PORTAL
	world._interact(); await step(2)
	var a: Dictionary=world.combat.extra_threats[2]
	world.player.position=Cave.ORIGIN+Vector2(848,270)
	await step(1)
	if a.windup<=0.0 or a.actor.uses_ground_warning():
		errors.append("physical bow preview tell missing")
		return
	await shot("18-archer-raise-bow")
	await step(16)
	if a.actor.archer_pose().action!=Pose.ARCHER_DRAW:
		errors.append("physical bow preview draw missing")
		return
	await shot("19-archer-draw-string")
	var released:=false
	for i in range(45):
		released=world.combat.enemy_shots.any(func(arrow: Dictionary) -> bool: return arrow.owner==a.id)
		if released: break
		await step(1)
	if not released or a.actor.archer_pose().action!=Pose.ARCHER_RELEASE or a.actor._warn_time!=0.0:
		errors.append("physical bow preview release missing: "+str({"owned_arrow":released,"windup":a.windup,"warning":a.actor._warn_time,"swing":a.actor.swing,"pose":a.actor.archer_pose().action}))
		return
	await shot("20-archer-release")
	var deep: Dictionary=world.combat.extra_threats[5]
	world.player.position=Cave.DEEP_ARCHER_HOME-Vector2(165,0)
	await step(1)
	if deep.actor.archer_pose().action!=Pose.ARCHER_RED_DRAW:
		errors.append("red bow tell preview missing")
		return
	await step(25)
	await shot("21-archer-red-draw")
	var red:=false
	for i in range(60):
		red=world.combat.enemy_shots.any(func(arrow: Dictionary) -> bool: return arrow.owner==deep.id and arrow.damage==2)
		if red: break
		await step(1)
	if not red or deep.actor.archer_pose().action!=Pose.ARCHER_RED_RELEASE:
		errors.append("red arrow release preview missing")
		return
	await shot("22-archer-red-release")
	# Keep the fixture at close range after the release to capture actual
	# evasion and then the actual committed kick (no forced enemy state).
	var captured_evade:=false
	for i in range(100):
		world.player.position=deep.actor.position-Vector2(24,0)
		await step(1)
		if deep.actor.evade_progress>0.40 and not captured_evade:
			await shot("23-archer-evade")
			captured_evade=true
		if deep.actor.archer_pose().action==Pose.ARCHER_KICK: break
	if not captured_evade: errors.append("archer evade preview missing")
	if deep.actor.archer_pose().action!=Pose.ARCHER_KICK:
		errors.append("kick preparation preview missing")
		return
	await step(12)
	await shot("24-archer-kick-prepare")
	for i in range(30):
		if deep.actor.archer_pose().action==Pose.ARCHER_KICK_IMPACT: break
		await step(1)
	if deep.actor.archer_pose().action!=Pose.ARCHER_KICK_IMPACT:
		errors.append("kick contact preview missing")
		return
	await shot("25-archer-kick-impact")

func preview_guardian() -> void:
	world.free()
	await process_frame
	world=Scene.instantiate()
	world.boot_mode=&"fresh"; world.persistence_enabled=false
	root.add_child(world)
	world.set_process(false); world.set_physics_process(false); world.clock.set_process(false)
	world.lifecycle.advance(world.clock.hours,world.player.position)
	world.stream.ensure_region(&"hollow")
	world.player.position=Cave.OUTSIDE_PORTAL
	world._interact(); await step(2)
	var boss: Dictionary=world.combat.extra_threats[3]
	world.player.position=Cave.GUARDIAN_HOME+Vector2(36,0)
	await step(20)
	if boss.step_clock!=1.0 or boss.actor.guardian_pose().action!=&"prepare" or boss.actor.uses_ground_warning():
		errors.append("guardian sweep body preview missing")
		return
	if not boss.actor.guardian_cue_active(): errors.append("guardian sweep range cue missing")
	await shot("26-guardian-sweep-prepare")
	for i in range(40):
		if boss.actor.guardian_pose().action==&"impact": break
		await step(1)
	if boss.actor.guardian_pose().action!=&"impact":
		errors.append("guardian sweep impact preview missing")
		return
	await shot("27-guardian-sweep-impact")
	for i in range(90):
		if boss.step_clock==2.0 and boss.windup>0.0: break
		await step(1)
	if boss.step_clock!=2.0 or boss.windup<=0.0:
		errors.append("guardian slam preview missing")
		return
	await step(37)
	if not boss.actor.guardian_cue_active(): errors.append("guardian slam range cue missing")
	await shot("28-guardian-slam-raised")
	world.player.position=Cave.GUARDIAN_HOME+Vector2(0,-72)
	for i in range(30):
		if boss.actor.guardian_pose().action==&"impact": break
		await step(1)
	if boss.actor.guardian_pose().action!=&"impact":
		errors.append("guardian slam impact preview missing")
		return
	await step(5)
	await shot("29-guardian-slam-debris")
	# Wound through actual combat settlement, not a raw HP or mode write.
	world.combat.damage_threat(boss,boss.actor,6,&"sword")
	for i in range(130):
		if boss.step_clock==4.0 and boss.windup>0.0: break
		await step(1)
	if boss.step_clock!=4.0 or boss.windup<=0.0:
		errors.append("guardian phase two charge preview missing")
		return
	await step(32)
	if not boss.actor.guardian_cue_active(): errors.append("guardian charge range cue missing")
	await shot("30-guardian-charge-prepare")
	world.player.position=Cave.GUARDIAN_HOME+Vector2(60,-72)
	for i in range(50):
		if boss.lunge>0.0: break
		await step(1)
	if boss.lunge<=0.0:
		errors.append("guardian physical rush preview missing")
		return
	await step(9)
	await shot("31-guardian-charge-motion")
	for i in range(35):
		if boss.actor.guardian_pose().action==&"recover": break
		await step(1)
	if boss.actor.guardian_pose().action!=&"recover":
		errors.append("guardian recovery preview missing")
		return
	await shot("32-guardian-charge-recovery")

func preview_player_bow() -> void:
	world.free()
	await process_frame
	world=Scene.instantiate()
	world.boot_mode=&"fresh"; world.persistence_enabled=false
	root.add_child(world)
	world.set_process(false); world.set_physics_process(false); world.clock.set_process(false)
	world.armory.attach_legacy(&"sword")
	if not world.combat.equip(&"bow"): errors.append("player bow fixture"); return
	world.player.position=Vector2(1000,306)
	world.player.facing=Vector2.RIGHT
	await step(2)
	press(KEY_SPACE); await step(5)
	if world.player.combat_pose().action!=Pose.ARCHER_DRAW: errors.append("player bow draw missing")
	await shot("33-player-bow-draw")
	await step(7)
	if world.player.combat_pose().action!=Pose.ARCHER_RELEASE: errors.append("player bow release missing")
	await shot("34-player-bow-release")
	await step(45)
	world.player.facing=Vector2.RIGHT
	press(KEY_Q); await step(25)
	if world.player.combat_pose().action!=Pose.BOW_PIERCE_DRAW: errors.append("player kneeling focus draw missing")
	await shot("35-player-focused-bow-draw")
	await step(15)
	if world.player.combat_pose().action!=Pose.BOW_PIERCE_RELEASE: errors.append("player piercing release missing")
	await shot("36-player-focused-bow-release")

func preview_player_axe() -> void:
	world.free()
	await process_frame
	world=Scene.instantiate()
	world.boot_mode=&"fresh"; world.persistence_enabled=false
	root.add_child(world)
	world.set_process(false); world.set_physics_process(false); world.clock.set_process(false)
	world.armory.attach_legacy(&"sword")
	if not world.combat.equip(&"axe"): errors.append("player axe fixture"); return
	world.player.position=Vector2(1000,306)
	world.player.facing=Vector2.RIGHT
	await step(2)
	press(KEY_SPACE); await step(9)
	if world.player.combat_pose().action!=&"axe_load": errors.append("ordinary axe load missing")
	await shot("37-player-axe-load")
	await step(5)
	if world.player.combat_pose().action!=&"axe_recover": errors.append("ordinary axe recovery missing")
	await shot("38-player-axe-impact")
	press(KEY_SPACE); await step(1)
	await step(16)
	if world.player.combat_pose().action!=&"hammer_finish_load": errors.append("hammer second preparation missing")
	await shot("38b-player-hammer-second-load")
	await step(14)
	if world.player.combat_pose().action!=&"hammer_finish_recover": errors.append("hammer second impact missing")
	await shot("38c-player-hammer-second-impact")
	await step(60)
	world.player.facing=Vector2.RIGHT
	press(KEY_Q); await step(18)
	if world.player.combat_pose().action!=&"hammer_load": errors.append("hammer load missing")
	await shot("39-player-hammer-load")
	await step(16)
	if world.player.combat_pose().action!=&"hammer_leap": errors.append("hammer leap missing")
	await shot("39b-player-hammer-leap")
	await step(8)
	if world.player.combat_pose().action!=&"hammer_land": errors.append("hammer landing missing")
	await shot("40-player-hammer-impact")
	await step(11)
	await shot("41-player-hammer-recovery")

func preview_player_spear() -> void:
	world.free()
	await process_frame
	world=Scene.instantiate()
	world.boot_mode=&"fresh"; world.persistence_enabled=false
	root.add_child(world)
	world.set_process(false); world.set_physics_process(false); world.clock.set_process(false)
	world.clock.hours=7.7
	world.player.position=Vector2(354,274)
	world.residents[&"salma"].unbind()
	world.residents[&"salma"].position=world.residents[&"salma"].definition.route[-1]
	world.residents[&"salma"]._waypoint=world.residents[&"salma"].definition.route.size()-1
	if not world.armory.buy(&"oak_spear",&"oak") or not world.combat.equip(&"spear"): errors.append("player spear fixture"); return
	world.player.position=Vector2(1000,306)
	world.player.facing=Vector2.RIGHT
	await step(2)
	press(KEY_SPACE); await step(6)
	if world.player.combat_pose().action!=&"spear_load": errors.append("ordinary spear load missing")
	await shot("42-player-spear-load")
	await step(2)
	if world.player.combat_pose().action!=&"spear_recover": errors.append("ordinary spear contact missing")
	await shot("43-player-spear-contact")
	press(KEY_SPACE); await step(10)
	if not world.combat.spear_finish_active(): errors.append("second ordinary spear missing")
	await step(6)
	await shot("43a-player-spear-extended-load")
	await step(5)
	await shot("43b-player-spear-extended-contact")
	await step(60)
	world.player.facing=Vector2.RIGHT
	press(KEY_Q); await step(9)
	if world.player.combat_pose().action!=&"spear_flurry": errors.append("focused spear load missing")
	await shot("44-player-spear-focus-load")
	await step(13)
	if not world.combat.special.spear_active(): errors.append("first spear thrust missing")
	await shot("45a-player-spear-first")
	await step(5)
	await shot("45b-player-spear-retract")
	await step(8)
	if not world.combat.special.spear_active(): errors.append("second spear thrust missing")
	await shot("45c-player-spear-second")
	await step(12)
	if world.player.combat_pose().action!=&"spear_focus_recover": errors.append("third spear thrust missing")
	await shot("45d-player-spear-third")
	await step(8)
	await shot("46-player-spear-recovery")
	await step(180)
	var event:=InputEventMouseMotion.new()
	event.position=world.get_canvas_transform()*(world.player.position+Vector2(0,-12)+Vector2(120,0))
	world._unhandled_input(event)
	Input.action_press(&"move_left")
	await step(6)
	Input.action_release(&"move_left")
	if not world._aim.visible or world.player.facing.dot(Vector2.RIGHT)<0.99: errors.append("independent aim marker missing")
	await shot("46a-player-spear-retreat-aim")
	press(KEY_Q); await step(9)
	if not world._aim.committed: errors.append("committed aim cue missing")
	await shot("46b-player-spear-committed-aim")
	world._aim.clear()

func preview_player_dagger() -> void:
	world.free()
	await process_frame
	world=Scene.instantiate()
	world.boot_mode=&"fresh"; world.persistence_enabled=false
	root.add_child(world)
	world.set_process(false); world.set_physics_process(false); world.clock.set_process(false)
	world.clock.hours=7.7
	world.player.position=Vector2(354,274)
	world.residents[&"salma"].unbind()
	world.residents[&"salma"].position=world.residents[&"salma"].definition.route[-1]
	world.residents[&"salma"]._waypoint=world.residents[&"salma"].definition.route.size()-1
	if not world.armory.buy(&"oak_dagger",&"oak") or not world.combat.equip(&"dagger"): errors.append("player dagger fixture"); return
	world.player.position=Vector2(1000,306)
	world.player.facing=Vector2.RIGHT
	await step(2)
	press(KEY_SPACE); await step(1)
	if world.player.combat_pose().action!=&"dagger_strike": errors.append("ordinary dagger contact missing")
	await shot("47-player-dagger-strike")
	await step(5)
	await shot("48-player-dagger-retract")
	await step(60)
	world.player.facing=Vector2.RIGHT
	await shot("48a-player-dagger-pair-idle")
	press(KEY_Q); await step(6)
	if world.player.combat_pose().action!=&"dagger_rush": errors.append("focused dual dagger preparation missing")
	await shot("49-player-dagger-focus-load")
	await step(6)
	await shot("49a-player-dagger-approach")
	await step(5)
	if not world.combat.special.dagger_active(): errors.append("first dagger contact missing")
	await shot("50-player-dagger-first-contact")
	await step(9)
	if world.player.combat_pose().action!=&"dagger_pair_recover": errors.append("second dagger contact missing")
	await shot("50a-player-dagger-second-contact")
	await step(7)
	await shot("51-player-dagger-focus-recover")

func preview_sword_feel() -> void:
	world.free()
	await process_frame
	world=Scene.instantiate()
	world.boot_mode=&"fresh"; world.persistence_enabled=false
	root.add_child(world)
	world.set_process(false); world.set_physics_process(false); world.clock.set_process(false)
	world.stream.ensure_region(&"hollow")
	world.player.position=Cave.OUTSIDE_PORTAL
	world._interact(); await step(2)
	var g: Dictionary=world.combat.threats[4]
	if not is_instance_valid(g.actor): errors.append("feel goblin fixture"); return
	world.player.position=g.actor.position-Vector2(30,0)
	world.player.facing=Vector2.RIGHT
	await step(1)
	press(KEY_SPACE); await step(2)
	await shot("52-sword-feel-load")
	await step(3)
	if not world.player.sword_contact_visible() or not g.actor.hit_feedback.sword_reaction: errors.append("feel actual contact missing")
	await shot("53-sword-feel-contact")
	await step(2)
	await shot("54-sword-feel-release")
	await step(6)
	await shot("55-sword-feel-recovery")

func preview_goblin_poise() -> void:
	world.free()
	await process_frame
	world=Scene.instantiate()
	world.boot_mode=&"fresh"; world.persistence_enabled=false
	root.add_child(world)
	world.set_process(false); world.set_physics_process(false); world.clock.set_process(false)
	world.stream.ensure_region(&"hollow")
	world.player.position=Cave.OUTSIDE_PORTAL
	world._interact(); await step(2)
	var g: Dictionary=world.combat.threats[4]
	if not is_instance_valid(g.actor): errors.append("poise goblin fixture"); return
	world.player.position=g.actor.position+Vector2(0,32)
	world.player.facing=Vector2.UP
	await step(1)
	press(KEY_SPACE); await step(10)
	await shot("56-goblin-poise-first-light")
	press(KEY_SPACE); await step(16)
	if g.actor.goblin_pose().action!=&"goblin_stagger": errors.append("actual poise break missing"); return
	await shot("57-goblin-poise-break")
	await step(24)
	if g.actor.goblin_pose().action!=&"goblin_stagger" or not g.actor._stagger_cue.visible: errors.append("readable break lost before recovery")
	await shot("58-goblin-poise-recovery")
	for i in range(45):
		if g.windup>0.0: break
		await step(1)
	if g.windup<=0.0 or g.actor._stagger_cue.visible: errors.append("protected tell missing or stale break cue")
	await shot("59-goblin-poise-counter-tell")

func preview_goblin_utility() -> void:
	world.free()
	await process_frame
	world=Scene.instantiate()
	world.boot_mode=&"fresh"; world.persistence_enabled=false
	root.add_child(world)
	world.set_process(false); world.set_physics_process(false); world.clock.set_process(false)
	world.stream.ensure_region(&"hollow")
	world.player.position=Cave.OUTSIDE_PORTAL
	world._interact(); await step(2)
	var g: Dictionary=world.combat.threats[4]
	world.player.position=g.actor.position+Vector2(0,36)
	world.player.facing=Vector2.UP
	await step(1)
	world.player.position=g.actor.position+Vector2(30,0)
	world.player.facing=Vector2.RIGHT
	await step(28)
	for i in range(24):
		if g.step_clock in [13.0,14.0]: break
		await step(1)
	if g.step_clock not in [13.0,14.0]:
		errors.append("live utility flank missing"); return
	world._open_developer_panel()
	world._developer_option(&"poise_debug")
	world.developer_panel.close()
	world._refresh_poise_readout()
	await shot("62-utility-flank-choice")
	await step(9)
	await shot("63-utility-committed-flank")

func preview_goblin_pressure() -> void:
	world.free()
	await process_frame
	world=Scene.instantiate()
	world.boot_mode=&"fresh"; world.persistence_enabled=false
	root.add_child(world)
	world.set_process(false); world.set_physics_process(false); world.clock.set_process(false)
	world.stream.ensure_region(&"hollow")
	world.player.position=Cave.OUTSIDE_PORTAL
	world._interact(); await step(2)
	var g: Dictionary=world.combat.threats[4]
	world.player.position=g.actor.position+Vector2(0,72)
	Input.action_press(&"move_down"); await step(1)
	Input.action_release(&"move_down")
	await step(15)
	if g.actor.goblin_pose().action!=&"goblin_rush": errors.append("live rush pose missing")
	await shot("64-goblin-rush")
	world.free(); await process_frame
	world=Scene.instantiate()
	world.boot_mode=&"fresh"; world.persistence_enabled=false
	root.add_child(world)
	world.set_process(false); world.set_physics_process(false); world.clock.set_process(false)
	world.stream.ensure_region(&"hollow")
	world.player.position=Cave.OUTSIDE_PORTAL
	world._interact(); await step(2)
	g=world.combat.threats[4]
	world.player.position=g.actor.position+Vector2(0,22)
	world.player.facing=Vector2.UP
	await step(1); await step(28)
	for i in range(30):
		if g.windup>0.0: break
		await step(1)
	await step(12)
	if g.actor.goblin_pose().action!=&"goblin_followup": errors.append("live reverse tell missing")
	await shot("65-goblin-second-tell")
	await step(14)
	await shot("66-goblin-second-contact")

func run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="): folder=arg.trim_prefix("--output=")
	if folder.is_empty() or DisplayServer.get_name()=="headless": quit(2); return
	DirAccess.make_dir_recursive_absolute(folder)
	world=Scene.instantiate()
	world.boot_mode=&"fresh"; world.persistence_enabled=false
	root.add_child(world)
	world.set_process(false); world.set_physics_process(false); world.clock.set_process(false)
	world.stream.ensure_region(&"hollow")
	world.player.position=Cave.OUTSIDE_PORTAL
	world._interact(); await step(2)
	world.player.position=Cave.GOBLIN_HOME+Vector2(0,36)
	await step(1)
	await shot("01-goblin-start")
	await step(20)
	await shot("02-goblin-loaded")
	await step(9)
	await shot("03-goblin-impact")
	world.player.facing=Vector2.UP
	press(KEY_SPACE); await step(1)
	await shot("04-sword-preparation")
	await step(4)
	await shot("05-sword-contact")
	await step(6)
	press(KEY_SPACE); await step(1)
	await step(8)
	await shot("05b-sword-reverse-preparation")
	await step(6)
	await shot("05c-sword-reverse-contact")
	await step(9)
	press(KEY_SPACE); await step(1)
	await step(8)
	await shot("05d-sword-third-preparation")
	await step(9)
	await shot("05e-sword-third-contact")
	await step(26)
	press(KEY_F); await step(1)
	await shot("06-sword-guard")
	await step(24)
	Input.action_press(&"move_down"); press(KEY_V); await step(1)
	Input.action_release(&"move_down")
	await shot("07a-roll-crouch")
	await step(5)
	await shot("07-ground-roll")
	await step(4)
	await shot("07b-roll-unfold")
	await step(3)
	await shot("08-roll-recovery")
	world.player.facing=Vector2.UP
	press(KEY_Q); await step(1)
	await shot("09-focus-preparation")
	await step(10)
	if not world.player.combat_pose().has("sweep_aim"): errors.append("actual sword sweep charge cue missing")
	await shot("10-focus-loaded")
	await step(11)
	if not world.player.combat_pose().has("sweep_aim"): errors.append("actual sword sweep contact arc missing")
	await shot("11-focus-contact")
	await step(9)
	await shot("12-focus-recovery")
	await preview_enemy_defense()
	await preview_reactive_guard()
	await preview_cave_archer()
	await preview_guardian()
	await preview_player_bow()
	await preview_player_axe()
	await preview_player_spear()
	await preview_player_dagger()
	await preview_sword_feel()
	await preview_goblin_poise()
	world._open_developer_panel()
	world._developer_option(&"enemy_survive")
	world._developer_option(&"stamina")
	world._developer_option(&"poise_debug")
	await shot("60-developer-tools")
	world.developer_panel.close()
	world._refresh_poise_readout()
	await shot("61-poise-diagnostic")
	world._open_developer_panel()
	world._developer_action(&"reset")
	world.developer_panel.close()
	await preview_goblin_utility()
	await preview_goblin_pressure()
	var proof:={"shots":shots,"errors":errors,"method":"actual rendered Godot game frames; fixture start only; no final visual acceptance","godot":Engine.get_version_info().string}
	var file:=FileAccess.open(folder.path_join("preview.json"),FileAccess.WRITE)
	if file==null: errors.append("preview json")
	else: file.store_string(JSON.stringify(proof,"\t"))
	print("CARLOS_COMBAT_POSE_PREVIEW ",JSON.stringify(proof))
	world.free()
	quit(0 if errors.is_empty() else 1)
