extends Node2D
## Unsaved fixture around a live Game instance. The normal input paths stay wired.
const Game = preload("res://game.tscn")
const Combat = preload("res://combat.gd")
const Combo = preload("res://sword_combo.gd")
const View = preload("view.gd")
const Gait = preload("res://world_authoring/character_animation/view.gd")
const Binds = preload("res://controller_bindings.gd")
const START := Vector2(2554, 305)
const POST := START + Vector2(31, 0)
const DUMMY := &"sword_review_post"
const TIER_NAMES := ["خفيفة", "متوازنة", "كاملة"]
const STATUS := {&"ready":"استعداد",&"walk":"مشي",&"windup":"تهيئة",&"impact":"تنفيذ",
	&"recovery":"تعافٍ",&"guard":"صد",&"roll":"مراوغة",&"hurt":"إصابة",&"death":"سقوط"}

var world
var dummy: Dictionary
var wolf: Dictionary
var model: View
var post_ink: Node2D
var post_actor: Node2D
var mobile_actor: Node2D
var use_c := true
var show_geometry := true
var show_hud := true
var wolf_active := false
var slow := false
var zoomed := false
var tick := 0
var time := 0.0
var impact := {}
var hit_points: Array[Vector2] = []
var tick_damage := 0
var last_damage := 0
var drawn_impact_tick := -1
var has_renderer := false
var death_tick := -1
var time_scale_before := 1.0

func _ready() -> void:
	process_priority = 100
	time_scale_before = Engine.time_scale
	has_renderer = DisplayServer.get_name() != "headless"
	if has_renderer:
		RenderingServer.frame_post_draw.connect(_presented)
	reset()

func _exit_tree() -> void:
	Engine.time_scale = time_scale_before

func reset() -> void:
	var tier: int = 2 if not is_instance_valid(world) else world._slice_quality
	if is_instance_valid(world):
		world._slice_audio.suspend()
		world.free()
	world = Game.instantiate()
	world.boot_mode = &"fresh"
	world.persistence_enabled = false
	world.save_directory = "user://sword-animation-lab/session"
	# Preferences are read in memory from a deliberately unused location.
	world.controller_settings_path = "user://sword-animation-lab/controller.cfg"
	world.slice_quality_path = "user://sword-animation-lab/quality.cfg"
	dummy = world.combat._threat(DUMMY, &"forest", &"slime", POST)
	dummy.hp = 40
	dummy.loot = false
	world.combat.threats.append(dummy)
	world.combat.road_claims[DUMMY] = 1
	wolf = world.combat.threats[0]
	world.combat.road_claims[wolf.id] = 1
	add_child(world, true)
	world.set_physics_process(false)
	world.stream.ensure_region(&"forest")
	world.player.position = START
	world.player.facing = Vector2.RIGHT
	world.player.reset_physics_interpolation()
	world.clock.hours = 12.0
	world._set_slice_quality(tier)
	world._activate_player_camera()
	world._update_context()
	world._update_environment()
	world.combat.set_momentum_mode(false)
	world.combat.sword_contact_resolved.connect(_contact)
	world.player.damaged.connect(_player_damaged)
	post_actor = null
	mobile_actor = null
	_bind_targets()
	model = View.new()
	world.player.add_child(model)
	model.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	$Geometry.lab = self
	$Geometry.z_index = 2
	$Geometry.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	tick = 0
	time = 0.0
	impact = {}
	hit_points.clear()
	tick_damage = 0
	last_damage = 0
	drawn_impact_tick = -1
	death_tick = -1
	$Overlay/Defeat.left = 0.0
	$Overlay/Defeat.queue_redraw()
	zoomed = false
	wolf_active = false
	set_candidate(use_c)
	model.sample(world.player, world.combat.sword_combo, {}, Vector2.ZERO, 0.0)
	update_diagnostics()

func set_candidate(value: bool) -> void:
	use_c = value
	_apply_candidate()

func _apply_candidate() -> void:
	var show_c: bool = use_c and world.combat.weapon_id == &"sword"
	world.player.self_modulate.a = 0.0 if show_c else 1.0
	world.player.held_weapon_view.visible = not show_c
	model.visible = show_c

func set_wolf(value: bool) -> void:
	wolf_active = value
	if value:
		world.combat.road_claims.erase(wolf.id)
	else:
		world.combat.road_claims[wolf.id] = 1
		wolf.windup = 0.0
		wolf.lunge = 0.0
		if is_instance_valid(wolf.actor):
			wolf.actor.show_warning(0.0,1.0,wolf.aim)

func _bind_targets() -> void:
	# The live world unloads these actors on defeat/exit. Reattach decoration
	# and observation on the replacement actor rather than retaining its node.
	var fixed: Variant = dummy.actor
	if is_instance_valid(fixed) and fixed != post_actor:
		post_actor = fixed
		post_actor.self_modulate.a = 0.0
		post_actor.damaged.connect(_target_damaged.bind(post_actor))
		post_ink = Node2D.new()
		post_actor.add_child(post_ink)
		post_ink.draw.connect(_draw_post)
	var moving: Variant = wolf.actor
	if is_instance_valid(moving) and moving != mobile_actor:
		mobile_actor = moving
		mobile_actor.damaged.connect(_target_damaged.bind(mobile_actor))

func _draw_post() -> void:
	var wood := Color("#8b5939")
	var nod: Vector2 = dummy.actor.hit_feedback.offset()
	post_ink.draw_rect(Rect2(-8,-2,16,4),Color("#333a2c"))
	if dummy.hp == 0:
		post_ink.draw_rect(Rect2(-7,-4,14,4),wood.darkened(0.35))
		return
	post_ink.draw_rect(Rect2(Vector2(-3,-24)+nod,Vector2(6,24)),Color("#3d2a24"))
	post_ink.draw_rect(Rect2(Vector2(-2,-24)+nod,Vector2(4,23)),wood)
	var plate := Vector2(0,-18)+nod
	post_ink.draw_circle(plate,9.0,Color("#372820"))
	post_ink.draw_circle(plate,7.5,Color("#b5804f"))
	post_ink.draw_arc(plate,5.0,0,TAU,16,Color("#e3bc7d"),2)
	post_ink.draw_circle(plate,2.0,Color("#792f38"))

func _contact(move: int, version: int, origin: Vector2, aim: Vector2, reach: float, cone: float) -> void:
	impact = {"move":move,"version":version,"origin":origin,"aim":aim,"reach":reach,
		"cone":cone,"tick":tick,"time":time,"hp_loss":tick_damage,
		"points":hit_points.duplicate()}
	last_damage = tick_damage

func visual_contact() -> Dictionary:
	var stamp: int = impact.get("tick",-1)
	if stamp < 0:
		return {}
	# If two physics steps precede a rendered frame, show the latest release
	# once. Its simulation tick and damage do not move with the renderer.
	return impact if (has_renderer and stamp > drawn_impact_tick) or (not has_renderer and stamp == tick) else {}

func _presented() -> void:
	if not visual_contact().is_empty():
		drawn_impact_tick = impact.tick
		$Geometry.queue_redraw()

func _target_damaged(amount: int, actor: Node2D) -> void:
	tick_damage += amount
	hit_points.append(actor.global_position)

func _player_damaged(_amount: int) -> void:
	# The real Game still performs the normal instant return and resource reset.
	if world.player.hp == 0:
		death_tick = tick
		var row := Gait.direction_row(world.player.facing,model.row)
		if use_c:
			$Overlay/Defeat.show_fall(row)

func _physics_process(delta: float) -> void:
	step(delta)

func step(delta: float) -> void:
	tick += 1
	time += delta
	tick_damage = 0
	hit_points.clear()
	$Overlay/Defeat.advance(delta)
	var before: Vector2 = world.player.position
	world._physics_process(delta)
	var travel: Vector2 = world.player.position - before
	if death_tick == tick:
		travel = Vector2.ZERO
	_apply_candidate()
	var this_contact := visual_contact()
	model.sample(world.player,world.combat.sword_combo,this_contact,travel,delta)
	# Keep the held weapon and body aligned to this tick, even if the render
	# transform of the surrounding world uses interpolation.
	_bind_targets()
	if is_instance_valid(post_ink):
		post_ink.queue_redraw()
	$Geometry.queue_redraw()
	update_diagnostics()

func _process(_delta: float) -> void:
	# HUD layout runs during the game's process step. Reposition afterwards
	# so a toast cannot obscure the sword at inspection zoom.
	if is_instance_valid(world) and not world._modal_open():
		world.hud._toast_card.position.y = 270.0

func update_diagnostics() -> void:
	if not show_hud:
		return
	var action: Dictionary = world.combat.sword_combo.state
	var view_state: StringName = &"death" if death_tick == tick else model.label
	var move: int = int(impact.move) if view_state == &"impact" else action.move
	var info := STATUS.get(view_state,str(view_state)) as String
	var timing := ""
	if action.move > 0:
		var t_contact := Combo.contact_time(action.move,action.period)
		var elapsed: float = action.elapsed
		timing = "   \u2066%d / %.0f ms\u2069" % [roundi(elapsed*1000.0),t_contact*1000.0]
	$Overlay/Panel/Phase.text = "%s · %s %s%s  |  HP %d  ·  STA %.0f  |  %s%s" % [
		"C" if use_c else "الحالي",info,str(move) if move else "",timing,
		world.player.hp,world.combat.resources.state.stamina,TIER_NAMES[world._slice_quality],"  ¼×" if slow else ""]
	$Overlay/Panel/Contact.text = "آخر تنفيذ   %s     |     الذئب %s    |    %s" % [
		"\u2066%.3f s · %d HP · tick %d\u2069" % [impact.time,last_damage,impact.tick] if not impact.is_empty() else "—",
		"نشط" if wolf_active else "متوقف","زخم" if world.combat.momentum.enabled else "مؤقت"]

func _input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo or not is_instance_valid(world):
		return
	match event.physical_keycode:
		KEY_F2: show_geometry = not show_geometry
		KEY_F4: set_wolf(not wolf_active)
		KEY_F6: set_candidate(not use_c)
		KEY_F9: reset.call_deferred()
		KEY_F10:
			slow = not slow
			Engine.time_scale = time_scale_before * (0.25 if slow else 1.0)
		KEY_F12:
			show_hud = not show_hud
			$Overlay/Panel.visible = show_hud
		KEY_J: world.combat.set_momentum_mode(not world.combat.momentum.enabled)
		KEY_B:
			zoomed = not zoomed
			world._camera.zoom = Vector2.ONE * (2.0 if zoomed else 1.0)
		_: return
	get_viewport().set_input_as_handled()
