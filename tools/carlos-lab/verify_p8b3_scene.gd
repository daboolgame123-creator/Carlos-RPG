extends SceneTree
## Real forest scene, clean synthetic character only. No edits to combat
## state: inputs, normal streaming and ordinary enemy response are exercised.
const SCENE = preload("res://game.tscn")
const COMBAT = preload("res://combat.gd")
const HeroArt = preload("res://presentation/classic_hero_art.gd")
var checks := 0
var errors: Array[String]=[]
var renders: Dictionary={}
var dir := ""
var rendered := false
var n: Node

func _initialize() -> void:
	call_deferred("_run")

func expect(ok: bool, label: String) -> void:
	checks+=1
	if not ok: errors.append(label)

func find_enemy(id: StringName) -> Dictionary:
	for threat in n.combat.threats:
		if threat.id==id: return threat
	return {}

func settle(point: Vector2, hour: float) -> void:
	n.player.position=point
	n.player.velocity=Vector2.ZERO
	n.player.reset_physics_interpolation()
	n.clock.hours=hour
	n._activate_player_camera()
	n._update_context(false)
	n._update_environment()
	n.hud._toast_card.hide()
	n._update_p8_review_presentation(0.24)
	await process_frame

func shot(name: String) -> void:
	if not rendered: return
	# Let the first draw of freshly mounted canvas shaders finish. Sample a
	# settled viewport, not the initial texture-only frame.
	for i in 4:
		await process_frame
		await RenderingServer.frame_post_draw
	var picture:=root.get_texture().get_image()
	var file:=dir.path_join(name+".png")
	expect(not picture.is_empty() and picture.save_png(file)==OK,"viewport screenshot "+name)
	renders[name]={"width":picture.get_width(),"height":picture.get_height(),"sha256":FileAccess.get_sha256(file)}

func prove_visible_canopy(name: String, art: Node2D) -> void:
	if not rendered: return
	var frame_with:=Image.load_from_file(dir.path_join(name+".png"))
	art.visible=false
	for i in 3:
		await process_frame
		await RenderingServer.frame_post_draw
	var frame_without:=root.get_texture().get_image()
	art.visible=true
	var difference:=0
	if frame_with.get_size()==frame_without.get_size():
		for y in range(frame_with.get_height()/4,frame_with.get_height()*4/5,8):
			for x in range(frame_with.get_width()/4,frame_with.get_width()*4/5,8):
				var a:=frame_with.get_pixel(x,y)
				var b:=frame_without.get_pixel(x,y)
				if absf(a.r-b.r)+absf(a.g-b.g)+absf(a.b-b.b)>0.065:
					difference+=1
	expect(difference>35,name+" contains actual drawn canopy (not the texture-only first frame)")

func tick() -> void:
	await physics_frame
	await process_frame

func traverse(direction: StringName, goal: float) -> bool:
	Input.action_press(direction)
	for i in 120:
		await tick()
		if not n.player.uses_classic_player_art():
			Input.action_release(direction)
			return false
		if (direction==&"move_left" and n.player.position.x<goal) or (direction==&"move_right" and n.player.position.x>goal):
			Input.action_release(direction)
			return true
	Input.action_release(direction)
	return false

func _run() -> void:
	var args:=OS.get_cmdline_user_args()
	rendered=DisplayServer.get_name()!="headless"
	if args.is_empty() or OS.get_environment("CARLOS_P8B3_TEST")!="1" or DirAccess.dir_exists_absolute(ProjectSettings.globalize_path("user://saves")):
		quit(2); return
	dir=args[0]
	if not dir.is_absolute_path() or not DirAccess.make_dir_recursive_absolute(dir)==OK or ("--render" in args and not rendered):
		quit(2); return
	n=SCENE.instantiate()
	n.boot_mode=&"fresh"
	n.persistence_enabled=false
	n.character_id="p8b3scene"
	n.initial_character_name="اختبار حافة الغابة"
	root.add_child(n)
	current_scene=n
	n.set_physics_process(false)
	expect(n.session_started and not n.persistence_enabled,"synthetic non-persistent product scene")
	expect(n.player.uses_classic_player_art(),"P8R player identity already active at village origin")
	var walk := HeroArt.gait(0.25,1.0,0.0,Vector2.RIGHT)
	var run := HeroArt.gait(0.25,1.0,1.0,Vector2.RIGHT)
	var idle := HeroArt.gait(0.25,0.0,0.0,Vector2.RIGHT)
	expect(run.left.x > walk.left.x and run.left.y < walk.left.y and run.lean > walk.lean,
		"running uses a longer lifted step and forward center of mass")
	expect(idle.left == Vector2(-4,-1) and idle.right == Vector2(4,-1),
		"resting feet return to their ground anchors")
	var sword: Node2D = n.player.held_weapon_view
	var pose: Dictionary = n.player.render_combat_pose()
	var grip: Transform2D = sword.held_transform(pose)
	expect(grip.origin == pose.hand.round(), "idle grip uses the rendered blade origin")
	n.player.set_sword_combo_presentation(1,0.28,Vector2.LEFT)
	pose = n.player.render_combat_pose()
	grip = sword.held_transform(pose)
	expect(grip.origin == pose.hand.round() and grip.x.is_equal_approx(Vector2.from_angle(pose.weapon_angle)),
		"moving arm and sword use one grip through the attack pose")
	n.player.set_sword_combo_presentation(0,0.0,Vector2.ZERO)
	expect(n.stream.ensure_region(&"forest"),"real forest mounted")
	var art: Node2D=n._p8_bridge_art
	var behind:=Vector2(2492,375)
	await settle(behind,11.0)
	expect(art.player_cover(n.player)>0.45,"real canopy overlap used")
	await shot("canopy-day")
	await prove_visible_canopy("canopy-day",art)
	await settle(behind,23.0)
	expect(art.player_cover(n.player)>0.45,"same canopy overlap after dark")
	await shot("canopy-night")
	await prove_visible_canopy("canopy-night",art)
	await settle(Vector2(2492,414),23.0)
	var selected_tree: Node2D=art.covers[art.TREES.find(Vector2(956,394))]
	expect(not selected_tree.slots.has(str(n.player.get_instance_id())),"player no longer fades the selected canopy from its front")
	await shot("canopy-front")
	# Ensure the production streaming boundary, farther than the old
	# texture edge, does not affect the ranger silhouette.
	await settle(Vector2(1568,306),11.0)
	n.set_physics_process(true)
	var west:=await traverse(&"move_left",1518.0)
	expect(west and n.current_region==&"oak","walked from forest into oak without visual switch")
	var east:=await traverse(&"move_right",1565.0)
	expect(east and n.current_region==&"forest","walked back into forest without visual switch")
	n.set_physics_process(false)
	await settle(Vector2(2666,273),11.0)
	var slime:=find_enemy(&"slime_spring")
	var wolf:=find_enemy(&"wolf_road")
	var elsewhere:=find_enemy(&"bear_ruins")
	expect(not slime.is_empty() and is_instance_valid(slime.actor) and slime.actor.uses_classic_creature_art(),"spring slime uses P8R body art")
	expect(not wolf.is_empty() and is_instance_valid(wolf.actor) and wolf.actor.uses_classic_creature_art(),"road wolf uses P8R body art")
	expect(not elsewhere.is_empty() and is_instance_valid(elsewhere.actor) and not elsewhere.actor.uses_classic_creature_art(),"bear retains its species art")
	await shot("spring-slime")
	var alive:=not slime.is_empty() and is_instance_valid(slime.actor)
	var native_tell:=false
	if alive:
		n.set_physics_process(true)
		for i in 105:
			await tick()
			if float(slime.windup)>0.0:
				native_tell=true
				break
		n.set_physics_process(false)
	expect(native_tell,"slime naturally enters its authored anticipation")
	await shot("spring-slime-tell")
	var before: Dictionary=n._snapshot.capture(n)
	art.set_decorative_motion(false)
	var after: Dictionary=n._snapshot.capture(n)
	expect(before==after and not art.decorative_motion,"decorative quality does not enter simulation or save")
	art.set_decorative_motion(true)
	n.stream._unmount(&"forest")
	expect(n.player.uses_classic_player_art() and not is_instance_valid(n._p8_bridge_art),"unmount clears only forest presentation")
	_finish()

func _finish() -> void:
	if is_instance_valid(n): n.free()
	await process_frame
	var row:={"checks":checks,"errors":errors,"rendered":rendered,"captures":renders}
	var payload:=JSON.stringify(row)
	var f:=FileAccess.open(dir.path_join("p8b3-scene.json"),FileAccess.WRITE)
	if f==null: quit(2); return
	f.store_line(payload)
	print("P8B3_SCENE ",payload)
	quit(0 if errors.is_empty() else 1)
