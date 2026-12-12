extends SceneTree
## One uncut route drawn by the real game, using ordinary WASD/Shift/V/LMB.
## Only the starting placement and clock are synthetic. No enemy state, health,
## colliders, attack speed or move speeds are injected.
const GAME = preload("res://game.tscn")
const COMBAT = preload("res://combat.gd")
const OFFSET := Vector2(1536,0)
const LEGACY_EDGE := 1090.0
const MOVES := [&"move_left",&"move_right",&"move_up",&"move_down",&"run"]
var output := ""
var n: Node
var road_wolf: Dictionary = {}
var errors: Array[String] = []
var checks := 0
var tick := 0
var rendered := false
var views: Dictionary = {}
var phases: Dictionary = {}
var legs: Array[Dictionary] = []
var draw_counts: Array[float] = []
var sample_figure_continuous := true
var hp_change: int = 0
var player_min_hp := 100
var wolf_warning := false
var saw_hero_attack := false
var saw_dodge := false
var saw_roll_recovery := false
var weapon_phases: Dictionary = {}
var actor_facing: Dictionary = {}
var move_headings: Dictionary = {}
var saw_independent_aim := false

func _initialize() -> void:
	call_deferred("_run")

func check(value: bool, name: String) -> void:
	checks += 1
	if not value: errors.append(name)

func drive(d: Vector2, sprint := false) -> void:
	for action in MOVES: Input.action_release(action)
	if d.x < -0.4: Input.action_press(&"move_left")
	if d.x > 0.4: Input.action_press(&"move_right")
	if d.y < -0.4: Input.action_press(&"move_up")
	if d.y > 0.4: Input.action_press(&"move_down")
	if sprint and d != Vector2.ZERO: Input.action_press(&"run")

func cardinal(direction: Vector2) -> String:
	if absf(direction.x)>absf(direction.y): return "east" if direction.x>0 else "west"
	return "south" if direction.y>0 else "north"

func measure() -> void:
	tick += 1
	player_min_hp=mini(player_min_hp,n.player.hp)
	if n.stream.region_at(n.player.position).id==&"forest" and not n.player._bridge_figure:
		sample_figure_continuous=false
	var facing: Vector2 = n.player.facing
	if n.player.moving:
		actor_facing[cardinal(facing)]=true
		var motion: Vector2 = n.player.velocity
		if motion.length()>12.0:
			move_headings[cardinal(motion)]=true
			if saw_hero_attack and motion.normalized().dot(facing)<0.25: saw_independent_aim=true
	saw_dodge = saw_dodge or n.dodge.active()
	if saw_dodge and not n.dodge.active() and n.dodge.state.cooldown>0.0:
		saw_roll_recovery=true
	if n.combat.sword_combo.active():
		saw_hero_attack=true
		var phase:=str(n.combat.sword_combo.phase())
		weapon_phases[phase]=int(weapon_phases.get(phase,0))+1
	if not road_wolf.is_empty() and is_instance_valid(road_wolf.actor):
		var phase := str(COMBAT.ordinary_attack_phase(road_wolf))
		phases[phase]=int(phases.get(phase,0))+1
		wolf_warning = wolf_warning or float(road_wolf.windup)>0.0
		hp_change = maxi(hp_change,int(road_wolf.actor.max_hp-road_wolf.hp))
	if rendered and tick%8==0:
		draw_counts.append(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))

func frame() -> void:
	await physics_frame
	await process_frame
	measure()

func pause_ticks(count: int) -> void:
	drive(Vector2.ZERO)
	for i in count: await frame()

func go(target: Vector2, name: String, sprint := false, limit := 150) -> bool:
	var first: Vector2 = n.player.position-OFFSET
	var begin := tick
	for i in limit:
		var d: Vector2 = target - (n.player.position-OFFSET)
		if d.length()<=7.0: break
		drive(Vector2(0 if absf(d.x)<5 else signf(d.x),0 if absf(d.y)<5 else signf(d.y)),sprint)
		await frame()
	drive(Vector2.ZERO)
	var finish: Vector2 = n.player.position-OFFSET
	var ok := finish.distance_to(target)<=7.0
	legs.append({"name":name,"from":[first.x,first.y],"end":[finish.x,finish.y],"at_tick":tick,"ticks":tick-begin,"reached":ok})
	check(ok,"reachable: "+name)
	return ok

func capture(name: String) -> void:
	if not rendered: return
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	var file := output.path_join(name+".png")
	check(not img.is_empty() and img.save_png(file)==OK,"actual screenshot: "+name)
	views[name]={"sha256":FileAccess.get_sha256(file),"width":img.get_width(),"height":img.get_height(),"tick":tick}

func press_dodge() -> void:
	var key := InputEventKey.new()
	key.physical_keycode=KEY_V
	key.pressed=true
	n._unhandled_input(key)

func click_wolf() -> void:
	if road_wolf.is_empty() or not is_instance_valid(road_wolf.actor): return
	click_world(road_wolf.actor.position)

func click_world(point: Vector2) -> void:
	var click := InputEventMouseButton.new()
	click.button_index=MOUSE_BUTTON_LEFT
	click.pressed=true
	click.position=n.get_canvas_transform()*(point+COMBAT.AIM_OFFSET)
	n._unhandled_input(click)

func perf() -> void:
	# Separate uncapped sample from the movie. Static world/camera frame
	# workload only, measured after warm-up, on this runner/driver.
	n.set_physics_process(false)
	Engine.max_fps=0
	var elapsed: Array[float] = []
	for i in 90: await RenderingServer.frame_post_draw
	var previous := Time.get_ticks_usec()
	for i in 180:
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		elapsed.append(float(now-previous)/1000.0)
		previous=now
	elapsed.sort()
	var samples := {"frames":elapsed.size(),"median_ms":elapsed[89],"p95_ms":elapsed[170],
		"max_ms":elapsed[-1],"draw_calls":Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		"adapter":RenderingServer.get_video_adapter_name(),"width":root.size.x,"height":root.size.y}
	var f := FileAccess.open(output.path_join("perf.json"),FileAccess.WRITE)
	if f==null: quit(1); return
	f.store_line(JSON.stringify(samples))
	print("P8B2_PERF ",JSON.stringify(samples))
	quit(0)

func _run() -> void:
	var args:=OS.get_cmdline_user_args()
	var oi:=args.find("--out")
	if oi>=0 and oi+1<args.size(): output=args[oi+1]
	rendered=DisplayServer.get_name()!="headless"
	if OS.get_environment("CARLOS_P8_ART_TEST")!="1" or DirAccess.dir_exists_absolute(ProjectSettings.globalize_path("user://saves")) or not output.is_absolute_path():
		check(false,"isolated user and explicit absolute proof directory required"); _finish(); return
	if "--require-render" in args and not rendered:
		check(false,"actual rendering required"); _finish(); return
	if rendered and DirAccess.make_dir_recursive_absolute(output)!=OK:
		check(false,"could not create proof directory"); _finish(); return
	n=GAME.instantiate()
	n.boot_mode=&"fresh"
	n.persistence_enabled=false
	n.character_id="p8b2artqa"
	n.initial_character_name="رحّالة الغابة"
	root.add_child(n)
	current_scene=n
	check(n.session_started and not n.persistence_enabled,"production scene, synthetic and no saving")
	check(n.stream.ensure_region(&"forest"),"forest mounted")
	n.player.position=OFFSET+Vector2(708,306)
	n.player.velocity=Vector2.ZERO
	n.player.reset_physics_interpolation()
	n.clock.hours=23.0 if "--night" in args else 11.0
	n._activate_player_camera()
	n._update_context(false)
	n._update_environment()
	if n.has_method("_sync_p8_sample_actor_views"): n._sync_p8_sample_actor_views()
	n.hud._toast_card.hide()
	if "--perf" in args:
		if not rendered: quit(1); return
		await perf()
		return
	for threat in n.combat.threats:
		if threat.id==&"wolf_road": road_wolf=threat
	check(not road_wolf.is_empty() and is_instance_valid(road_wolf.actor),"real road wolf spawned")
	await pause_ticks(15)
	await capture("bridge-start")
	await go(Vector2(822,306),"bridge walk east")
	await go(Vector2(932,306),"bridge run east",true)
	await go(Vector2(932,375),"turn south to back of tree")
	await go(Vector2(956,375),"behind canopy")
	await capture("moving-behind-tree")
	# Ordinary attack drawn under the canopy; the road wolf is not moved
	# or scripted into this framing. The real encounter follows below.
	click_world(n.player.position+Vector2(65,-24))
	await pause_ticks(7)
	check(n.combat.sword_combo.active(),"ordinary attack draws behind canopy")
	await capture("attack-behind-tree")
	await pause_ticks(7)
	await go(Vector2(932,376),"left around trunk")
	await go(Vector2(932,414),"below trunk")
	await go(Vector2(965,414),"in front of canopy")
	await capture("moving-in-front")
	await go(Vector2(931,414),"walk west")
	await go(Vector2(930,306),"walk north back to road")
	# Roll while aiming toward the threat but moving west. Nothing overrides
	# the wolf's normal warning, recovery decisions or AI.
	await go(Vector2(1015,306),"approach wolf",false,140)
	for i in 100:
		if wolf_warning: break
		await frame()
	await capture("wolf-encounter-start")
	drive(Vector2.LEFT)
	press_dodge()
	await pause_ticks_after_roll()
	for i in 200:
		if hp_change>0 and road_wolf.hp<=0: break
		if not road_wolf.is_empty() and is_instance_valid(road_wolf.actor):
			var d: Vector2 = road_wolf.actor.position-n.player.position
			drive(d.normalized() if d.length()>30 else Vector2.ZERO)
			if d.length()<43 and not n.combat.sword_combo.active(): click_wolf()
		await frame()
	await pause_ticks(14)
	await capture("wolf-encounter")
	# Cross beyond the original texture rectangle, then return on the same
	# path. The live actor must not switch sprite sets during either crossing.
	var y := 291.0
	await go(Vector2(1032,y),"upper lane for east exit",false,115)
	await go(Vector2(1142,y),"east transition crossing",true,125)
	check(n.player.position.x>OFFSET.x+LEGACY_EDGE,"crossed the prior visual seam eastward")
	await capture("east-transition")
	await go(Vector2(1004,y),"walk back from east transition",false,135)
	check(n.player.position.x<OFFSET.x+LEGACY_EDGE and sample_figure_continuous,"one rendered player across both crossings")
	await pause_ticks(21)
	check(move_headings.size()==4,"four cardinal directions under ordinary motion")
	check(saw_independent_aim,"movement stayed independent of mouse aim")
	check(wolf_warning,"ordinary threat naturally warned")
	check(saw_hero_attack and hp_change>0,"native mouse click committed and hit the road wolf")
	check(weapon_phases.has("recovery"),"ordinary sword recovery observed")
	check(saw_dodge and saw_roll_recovery,"native V entered dodge and inherited recovery")
	check(n.clock.rate==1 and Engine.time_scale==1.0 and n.player.hp>0,"normal world/game speed; no synthetic death reset")
	_finish()

func pause_ticks_after_roll() -> void:
	for i in 6: await frame()
	if n.dodge.active(): await capture("roll")
	await pause_ticks(23)
	await capture("roll-recovery")

func _finish() -> void:
	drive(Vector2.ZERO)
	var result := {"errors":errors,"checks":checks,"rendered":rendered,"frames":tick,"legs":legs,
		"facing":actor_facing.keys(),"movement_headings":move_headings.keys(),"aim_independent":saw_independent_aim,"captures":views,"wolf_phases":phases,"ordinary_hit_damage":hp_change,"player_min_hp":player_min_hp,"remaining_wolf_hp":road_wolf.get("hp",-1),"sword_phases":weapon_phases,
		"draw_call_max":draw_counts.max() if not draw_counts.is_empty() else 0,
		"adapter":RenderingServer.get_video_adapter_name()}
	var encoded:=JSON.stringify(result)
	if output.is_absolute_path() and DirAccess.make_dir_recursive_absolute(output)==OK:
		var f:=FileAccess.open(output.path_join("live-proof.json"),FileAccess.WRITE)
		if f!=null: f.store_line(encoded)
	print("P8B2_LIVE ",encoded)
	quit(0 if errors.is_empty() else 1)
