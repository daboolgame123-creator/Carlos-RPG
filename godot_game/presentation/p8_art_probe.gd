extends SceneTree
## On a display, captures the actual game scene. Without a display this
## exercises only import, placement, fade and motion contracts, not pixels.
const GAME = preload("res://game.tscn")
const OFFSET := Vector2(1536,0)
var checks := 0
var failures: Array[String] = []
var rendered := false
var output := ""
var captures: Dictionary = {}
var images: Dictionary = {}

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("P8_ART_FAIL: " + label)

func capture(name: String) -> void:
	if not rendered: return
	await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	check(not img.is_empty() and img.get_width()>=640 and img.get_height()>=360,"rendered viewport for " + name)
	if img.is_empty(): return
	var cap_path := output.path_join(name + ".png")
	check(img.save_png(cap_path)==OK,"png written for " + name)
	captures[name] = {"pixels": [img.get_width(), img.get_height()], "sha256": FileAccess.get_sha256(cap_path)}
	images[name] = img

func paint_at(n: Node, local_foot: Vector2, hours: float) -> void:
	n.player.position = OFFSET + local_foot
	n.player.velocity = Vector2.ZERO
	n.player.reset_physics_interpolation()
	n.clock.hours = hours
	n._activate_player_camera()
	n._update_environment()
	# The probe deliberately disables the normal physics loop between shots.
	# Synchronize the real HUD after synthetic placement, without discoveries.
	n._update_context(false)
	n._sync_p8_sample_actor_views()
	n.hud._toast_timer.stop()
	n.hud._toast_card.hide()
	var art: Node2D = n._p8_bridge_art
	if is_instance_valid(art): art.update_art(n.player,n.clock.daylight(),0.24)
	await process_frame

func difference(a: Image,b: Image) -> int:
	var count := 0
	if a.get_size()!=b.get_size(): return count
	for y in range(8,a.get_height(),5):
		for x in range(8,a.get_width(),5):
			var aa := a.get_pixel(x,y)
			var bb := b.get_pixel(x,y)
			if absf(aa.r-bb.r)+absf(aa.g-bb.g)+absf(aa.b-bb.b)>0.06:
				count += 1
	return count

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var i := args.find("--out")
	if i>=0 and i+1<args.size(): output = args[i+1]
	rendered = DisplayServer.get_name()!="headless"
	if OS.get_environment("CARLOS_P8_ART_TEST")!="1" or DirAccess.dir_exists_absolute(ProjectSettings.globalize_path("user://saves")):
		check(false,"explicit fresh isolated Godot user root required")
		_finish(); return
	if rendered and (not output.is_absolute_path() or DirAccess.make_dir_recursive_absolute(output)!=OK):
		check(false,"render proof requires an absolute output directory")
		_finish(); return
	if "--require-render" in args and not rendered:
		check(false,"rendered gate requires an actual display")
		_finish(); return
	var n := GAME.instantiate()
	n.boot_mode = &"fresh"
	n.persistence_enabled = false
	n.character_id = "p8bridgeqa"
	n.initial_character_name = "رحّالة الغابة"
	root.add_child(n)
	current_scene = n
	n.set_physics_process(false)
	n.set_process(false)
	n.clock.set_process(false)
	check(n.session_started and not n.persistence_enabled,"real fresh Game scene with saving disabled")
	check(n.stream.ensure_region(&"forest"), "production region mount")
	var art: Node2D = n._p8_bridge_art
	check(is_instance_valid(art),"forest mounts presentation sample")
	if not is_instance_valid(art):
		_finish(); return
	check(art.get_parent()==n._actors and art.y_sort_enabled and n._actors.y_sort_enabled,"shared Y-sort across entities and canopy")
	check(art.ground.get_parent()==n.stream.loaded[&"forest"],"terrain patch follows streaming region")
	check(art.position==OFFSET and art.ground.position==Vector2.ZERO,"canonical map origin, no new geometry coordinate set")
	check(art.covers.size()==art.TREES.size() and art.TREES.size()>22 and art.lights.size()==2,"all art tree covers and two bounded lights")
	var forest: Node2D = n.stream.loaded[&"forest"]
	var colliders := forest.get_node("TerrainColliders").get_children()
	for cover in art.covers:
		var foot: Vector2 = cover.position
		var matches := colliders.filter(func(c: Node) -> bool: return c is CollisionShape2D and c.position==foot and c.shape is RectangleShape2D and c.shape.size==Vector2(8,16))
		check(matches.size()==1,"tree visual pivot matches one exact existing trunk collider at " + str(foot))
		check(not cover.get_children().any(func(child: Node) -> bool: return child is CollisionObject2D),"canopy adds no collision at "+str(foot))
	for foot in art.ROCKS:
		var matches := colliders.filter(func(c: Node) -> bool: return c is CollisionShape2D and c.position==foot and c.shape is RectangleShape2D and c.shape.size==Vector2(22,10))
		check(matches.size()==1,"rock visual anchored to exact existing collider at " + str(foot))
	check(not art.lights[0].shadow_enabled and not art.lights[1].shadow_enabled,"lamps do not introduce dynamic shadow casting")
	await paint_at(n,Vector2(775,306),11.0)
	check(n.player._bridge_figure and art.lights[0].energy==0.0,"live player proof and lamps not emitting in daylight")
	await capture("bridge-day")
	var day_time: float = art.flow.get_shader_parameter("flow_time")
	art.update_art(n.player,n.clock.daylight(),0.51)
	check(float(art.flow.get_shader_parameter("flow_time"))>day_time,"river shader receives bounded local animation time")
	await capture("bridge-day-flow-advanced")
	# Stationary water must differ while geometry and body coordinates stay put.
	await paint_at(n,Vector2(775,306),23.0)
	check(art.lights[0].energy>0.0 and art.lights[0].energy<0.5 and n._light.color!=Color.WHITE,"night clock dims full scene and gives low-energy localized lamps")
	await capture("bridge-night")
	await paint_at(n,Vector2(956,375),11.0)
	var cover: Node2D = art.covers[art.TREES.find(Vector2(956,394))]
	check(cover.alpha_at(Vector2(0,-35))<0.4,"upper crown locally fades before the player passes behind")
	check(cover.alpha_at(Vector2.ZERO)==1.0,"opaque trunk and exact foot contact")
	await capture("tree-behind")
	await paint_at(n,Vector2(956,414),11.0)
	check(cover.alpha_at(Vector2(0,-35))==1.0 and cover.slots.is_empty(),"restored full canopy once observer is in front")
	await capture("tree-front")
	await paint_at(n,Vector2(775,306),11.0)
	art.visible=false
	art.ground.visible=false
	n.player.use_bridge_figure(false)
	if is_instance_valid(n._p8_bridge_wolf): n._p8_bridge_wolf.use_bridge_figure(false)
	await capture("bridge-inherited-reference")
	art.visible=true
	art.ground.visible=true
	if is_instance_valid(n._p8_bridge_wolf): n._p8_bridge_wolf.use_bridge_figure(true)
	if rendered and images.size()==6:
		var a: Image = images["bridge-day"]
		var night: Image = images["bridge-night"]
		var ref: Image = images["bridge-inherited-reference"]
		var motion: Image = images["bridge-day-flow-advanced"]
		var compared := difference(a,ref)
		var altered := difference(a,night)
		var animated := difference(a,motion)
		check(compared>1200,"sample changes actual game-rendered pixels from inherited art")
		check(altered>1200,"measured render differs between midday and night")
		check(animated>6,"visible live river or foliage change in consecutive samples")
		captures["grid_difference_stride_5"] = {"environment_vs_inherited":compared,"day_vs_night":altered,"motion_delta":animated}
	# The real wolf guarding the eastward road, not a posed replica.
	# Each step calls production physics with no injected AI state or timing.
	await paint_at(n,Vector2(1047,306),11.0)
	await capture("bridge-east-seam")
	var wolf: Dictionary = {}
	for threat in n.combat.threats:
		if threat.id==&"wolf_road": wolf=threat
	check(not wolf.is_empty() and is_instance_valid(wolf.get("actor")), "inherited wolf mounted on the east road")
	if not wolf.is_empty() and is_instance_valid(wolf.get("actor")):
		var warning := 0
		var wolf_pos: Vector2 = wolf.actor.position
		for tick in range(180):
			n._physics_process(1.0/60.0)
			await physics_frame
			if float(wolf.windup)>0.0 and wolf.actor._warn_time>0.0:
				warning=tick+1
				wolf_pos = wolf.actor.position
				break
		check(warning>0,"ordinary proximity stimulates a real inherited wolf attack warning")
		if warning>0:
			art.update_art(n.player,n.clock.daylight(),1.0/60.0)
			await capture("bridge-live-warning")
			captures["warning_tick"]={"physics_ticks":warning,"enemy":[wolf_pos.x,wolf_pos.y],"windup":wolf.windup}
	await paint_at(n,art.ARCH_FOOT+Vector2(0,-16),11.0)
	check(is_instance_valid(art.arch_cover) and art.arch_cover.position==art.ARCH_FOOT,"one anchored decorative ruins arch")
	await capture("ruins-arch-day")
	await paint_at(n,art.ARCH_FOOT+Vector2(0,-16),23.0)
	await capture("ruins-arch-night")
	n.stream._unmount(&"forest")
	check(not is_instance_valid(n._p8_bridge_art) and not n.player._bridge_figure,"unmount removes proof art and restores inherited portrait")
	check(n.stream.ensure_region(&"forest") and n._p8_bridge_art!=art,"remount creates a fresh single presentation set")
	n.free()
	await process_frame
	_finish()

func _finish() -> void:
	var data := {"checks":checks,"passed":checks-failures.size(),"failures":failures,"rendered":rendered,"captures":captures,
		"godot":Engine.get_version_info().string,"display":DisplayServer.get_name(),"gpu":RenderingServer.get_video_adapter_name()}
	var encoded := JSON.stringify(data)
	if not output.is_empty() and output.is_absolute_path():
		DirAccess.make_dir_recursive_absolute(output)
		var file := FileAccess.open(output.path_join("proof.json"),FileAccess.WRITE)
		if file!=null: file.store_string(encoded+"\n")
	print("P8_ART " + encoded)
	quit(0 if failures.is_empty() else 1)
