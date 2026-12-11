extends "res://verify_cave_guardian.gd"
## P5A read-only baseline. Native game input/physics on an existing road;
## isolated straight corridors exercise actual Actor/MonsterActor shapes.
## A diameter-width corridor is measured, not a map production contract.
const LabActor = preload("res://actor.gd")
const LabMonster = preload("res://monster_actor.gd")
const LabDodge = preload("res://player_dodge.gd")
const LabMount = preload("res://mount.gd")
const LabResources = preload("res://combat_resources.gd")
const DT := 1.0/60.0
const ORIGIN := Vector2(1000,306)
var movement_rows: Array[Dictionary] = []
var corridor_rows: Array[Dictionary] = []
var camera_row: Dictionary = {}

func release_controls() -> void:
	for action in [&"move_left",&"move_right",&"move_up",&"move_down",&"run"]:
		Input.action_release(action)

func sample_camera(n: Node) -> void:
	n._activate_player_camera()
	var c: Camera2D = n._camera
	var center: Vector2 = c.get_screen_center_position()
	var rect: Rect2 = c.get_viewport_rect()
	camera_row = {
		"reference_width":ProjectSettings.get_setting("display/window/size/viewport_width"),
		"reference_height":ProjectSettings.get_setting("display/window/size/viewport_height"),
		"stretch":ProjectSettings.get_setting("display/window/stretch/mode"),
		"actual_viewport":[rect.size.x,rect.size.y],
		"center":[center.x,center.y],
		"zoom":[c.zoom.x,c.zoom.y],
		"limits":[c.limit_left,c.limit_top,c.limit_right,c.limit_bottom],
		"smoothing":c.position_smoothing_enabled,
		"physics_callback":c.process_callback == Camera2D.CAMERA2D_PROCESS_PHYSICS,
		"actor_y_sort":n._actors.y_sort_enabled,
		"renderer":ProjectSettings.get_setting("rendering/renderer/rendering_method"),
		"physics_hz":ProjectSettings.get_setting("physics/common/physics_ticks_per_second")
	}
	expect(camera_row.reference_width == 640 and camera_row.reference_height == 360,"reference resolution changed")
	expect(camera_row.physics_hz == 60 and camera_row.physics_callback,"physics/camera callback changed")
	expect(camera_row.actor_y_sort and c.get_parent() == n.player,"camera parent or actor order changed")

func movement_case(rate: int, mode: String) -> void:
	var n := game()
	# Real game._ready() registers actions before releasing them.
	release_controls()
	n.clock.rate = rate
	n.player.position = ORIGIN
	await physics_frame
	await physics_frame
	var start: Vector2 = n.player.position
	var stamina_before: float = n.combat.resources.state.stamina
	var hp_before: int = n.player.hp
	var ticks: int = 12 if mode == "roll" else 60
	var expected: float = n.progression.walk_speed()
	var cost: float = 0.0
	if mode == "run":
		expected = n.progression.run_speed()
		cost = LabResources.SPRINT_PER_SECOND
		Input.action_press(&"run")
	elif mode == "roll":
		expected = LabDodge.SPEED * LabDodge.DURATION
		cost = LabResources.DODGE_COST
	Input.action_press(&"move_right")
	if mode == "roll":
		var event := InputEventKey.new()
		event.physical_keycode = KEY_V
		event.pressed = true
		n._unhandled_input(event)
	var contacts := 0
	var active_ticks := 0
	for i in range(ticks):
		if n.dodge.active(): active_ticks += 1
		await step(n,1)
		contacts += n.player.get_slide_collision_count()
		if mode == "roll" and i == 0:
			Input.action_release(&"move_right")
			expect(n.dodge.active(),"roll committed at first tick")
	release_controls()
	var end: Vector2 = n.player.position
	var distance := end.distance_to(start)
	var stamina_used: float = stamina_before - n.combat.resources.state.stamina
	var label := "%s x%d" % [mode,rate]
	expect(absf(distance-expected)<0.6 and absf(end.y-start.y)<0.5,label+" displacement")
	expect(contacts==0 and n.player.hp==hp_before,label+" clear route and no damage")
	expect(absf(stamina_used-cost)<0.01,label+" stamina charge")
	if mode == "roll":
		expect(not n.dodge.active() and absf(n.dodge.state.cooldown-LabDodge.GAP)<0.00001,label+" end of roll and hidden gap")
	if rate==1 and mode=="walk": sample_camera(n)
	var gap_after: float = n.dodge.state.cooldown
	await step(n,1)
	expect(n.player.position.distance_to(end)<0.05,label+" release stops motion")
	expect(n.world_audit().valid and n._snapshot.validate(n._snapshot.capture(n)).ok,label+" world and snapshot valid")
	movement_rows.append({"mode":mode,"rate":rate,"ticks":ticks,"seconds":ticks*DT,"distance":distance,"expected_distance":expected,"stamina_used":stamina_used,"contacts":contacts,"active_ticks_before_step":active_ticks,"gap_after":gap_after})
	n.free()
	await process_frame

func make_body(kind: StringName, radius: float, holder: Node2D) -> CharacterBody2D:
	var body: CharacterBody2D
	if kind in [&"player",&"mounted_player"]:
		var player := LabActor.new()
		player.role = LabActor.ROLE_PLAYER
		player.position = Vector2(-80,0)
		holder.add_child(player)
		if kind==&"mounted_player": player.set_mounted(true)
		body = player
	else:
		var monster := LabMonster.new()
		monster.kind = kind
		monster.body_radius = radius
		monster.position = Vector2(-80,0)
		holder.add_child(monster)
		body = monster
	return body

func add_corridor_wall(holder: Node2D, y: float) -> void:
	var wall := StaticBody2D.new()
	wall.position = Vector2(0,y)
	wall.collision_layer = 1
	wall.collision_mask = 0
	var shape := RectangleShape2D.new()
	shape.size = Vector2(120,40)
	var collider := CollisionShape2D.new()
	collider.shape = shape
	wall.add_child(collider)
	holder.add_child(wall)

func corridor_case(kind: StringName, radius: float, gap: float) -> void:
	var holder := Node2D.new()
	root.add_child(holder)
	add_corridor_wall(holder,gap/2.0+20.0)
	add_corridor_wall(holder,-gap/2.0-20.0)
	var body = make_body(kind,radius,holder)
	await physics_frame
	await physics_frame
	var feet := body.get_child(0) as CollisionShape2D
	var actual_radius: float = (feet.shape as CircleShape2D).radius
	var start: Vector2 = body.position
	var contacts := 0
	var lateral := 0.0
	var traveled := 0.0
	var elapsed := 0
	for i in range(100):
		var before: Vector2 = body.position
		body.drive(Vector2.RIGHT,LabActor.WALK,DT)
		traveled += before.distance_to(body.position)
		contacts += body.get_slide_collision_count()
		lateral = maxf(lateral,absf(body.position.y))
		elapsed = i+1
		await physics_frame
		if body.position.x >= 80.0: break
	var passed: bool = body.position.x>=80.0 and lateral<1.0
	var label := "%s gap %.1f" % [kind,gap]
	expect(is_equal_approx(actual_radius,radius),label+" actual circle radius")
	expect(body.collision_layer==(2 if kind in [&"player",&"mounted_player"] else 4),label+" body layer")
	expect(body.collision_mask==(5 if kind in [&"player",&"mounted_player"] else 1),label+" body mask")
	expect(body.position.is_finite(),label+" finite position")
	if gap>2.0*radius: expect(passed and contacts==0,label+" wide centered passage")
	elif gap<2.0*radius: expect(not passed and contacts>0,label+" narrow centered passage blocked")
	# Exactly diameter is deliberately observational, not a pass/fail rule.
	corridor_rows.append({"kind":str(kind),"radius":actual_radius,"diameter":actual_radius*2.0,"gap":gap,"layer":body.collision_layer,"mask":body.collision_mask,"safe_margin":body.safe_margin,"centerline_passed":passed,"ticks":elapsed,"contacts":contacts,"lateral_max":lateral,"travel":traveled,"dx":body.position.x-start.x,"final":[body.position.x,body.position.y]})
	holder.free()
	await process_frame

func diagonal_case() -> void:
	var holder := Node2D.new()
	root.add_child(holder)
	var body = make_body(&"player",7.0,holder)
	await physics_frame
	await physics_frame
	var start: Vector2 = body.position
	Input.action_press(&"move_right")
	Input.action_press(&"move_down")
	var direction := Input.get_vector(&"move_left",&"move_right",&"move_up",&"move_down")
	for i in range(60):
		body.drive(direction,LabActor.WALK,DT)
		await physics_frame
	release_controls()
	var end: Vector2 = body.position
	var offset := end-start
	expect(absf(offset.length()-LabActor.WALK)<0.6 and absf(offset.x-offset.y)<0.5,"normalized diagonal isolated movement")
	movement_rows.append({"mode":"diagonal_fixture","rate":1,"ticks":60,"seconds":1.0,"distance":offset.length(),"expected_distance":LabActor.WALK,"dx":offset.x,"dy":offset.y})
	holder.free()
	await process_frame

func run() -> void:
	var output := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="): output=arg.trim_prefix("--output=")
	if output.is_empty():
		printerr("P5A requires --output=<isolated evidence directory>")
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(output)
	for rate in [1,2,4]:
		for mode in ["walk","run","roll"]:
			await movement_case(rate,mode)
	await diagonal_case()
	var bodies: Dictionary = {&"player":7.0,&"mounted_player":10.0}
	for kind in Combat.SPECIES:
		bodies[kind] = float(Combat.SPECIES[kind].radius)
	for kind in bodies:
		var radius: float = bodies[kind]
		for gap in [2.0*radius-2.0,2.0*radius,2.0*radius+2.0]:
			await corridor_case(kind,radius,gap)
	expect(movement_rows.size()==10 and corridor_rows.size()==30,"complete baseline matrix")
	var proof := {"schema":1,"godot":Engine.get_version_info().string,"checks":checks,"errors":errors,"movement":movement_rows,"corridors":corridor_rows,"camera":camera_row,"configured":{"walk_base":LabActor.WALK,"run_base":LabActor.RUN,"mount_speed":LabMount.SPEED,"roll_speed":LabDodge.SPEED,"roll_duration":LabDodge.DURATION,"roll_gap":LabDodge.GAP,"roll_cost":LabResources.DODGE_COST,"sidestep_duration":LabDodge.STEP_DURATION,"sidestep_speed":LabDodge.STEP_SPEED,"sidestep_gap":LabDodge.STEP_GAP,"sidestep_cost":LabDodge.STEP_COST},"limits":"Fixed-tick lab, not real FPS, camera presentation or final widths; mounted corridor measures shape only."}
	var file := FileAccess.open(output.path_join("p5a-baseline.json"),FileAccess.WRITE)
	if file == null:
		expect(false,"baseline output")
	else:
		file.store_string(JSON.stringify(proof,"\t"))
		file.close()
	print("CARLOS_P5A_BASELINE ",JSON.stringify(proof))
	quit(0 if errors.is_empty() else 1)
