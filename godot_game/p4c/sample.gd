extends Node2D
## P4C only: one isolated scene over the existing Actor/Combat/Dodge runtime.
## Does not instantiate game.gd, SaveStore, an economy, or a personal session.
const Actor=preload("res://actor.gd")
const Combat=preload("res://combat.gd")
const Dodge=preload("res://player_dodge.gd")
const Resources=preload("res://combat_resources.gd")
const Prop=preload("res://p4c/prop.gd")
const View=preload("res://p4c/actor_view.gd")
const Ground=preload("res://p4c/ground.gd")
const Audio=preload("res://p4c/surface_audio.gd")
const ORIGIN:=Vector2(1900,0)
var player: CharacterBody2D
var enemy: CharacterBody2D
var combat:=Combat.new()
var dodge:=Dodge.new()
var actors:=Node2D.new()
var props: Array[Node2D]=[]
var views: Array[Node2D]=[]
var ambient:=CanvasModulate.new()
var lights: Array[PointLight2D]=[]
var painted:=Node2D.new()
var status:=Label.new()
var audio:=Audio.new()
var dynamic:=false
var night:=false
var attack_pending:=false
var roll_pending:=false
var automated:=false
var automation_move:=Vector2.ZERO
var aim_active:=false
var last_step:=0.0
var total_distance:=0.0
var cue_count:=0
var was_warning:=false
var last_attack_hp:=7
var spawn_time_usec:=0

func _ready() -> void:
	var start:=Time.get_ticks_usec()
	var window:=get_window()
	window.content_scale_size=Vector2i(640,360)
	window.content_scale_mode=Window.CONTENT_SCALE_MODE_VIEWPORT
	window.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_KEEP
	window.content_scale_stretch=Window.CONTENT_SCALE_STRETCH_INTEGER
	texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
	var ground:=Ground.new()
	ground.position=ORIGIN
	ground.z_index=-20
	add_child(ground)
	actors.y_sort_enabled=true
	add_child(actors)
	for spec in [["oak",Vector2(143,208)],["oak",Vector2(523,137)],["oak",Vector2(91,344)],["arch",Vector2(326,192)],["rocks",Vector2(435,135)],["rocks",Vector2(576,330)],["ferns",Vector2(207,192)],["ferns",Vector2(441,296)],["ferns",Vector2(61,244)],["ferns",Vector2(573,178)],["ferns",Vector2(378,326)]]:
		var prop:=Prop.new()
		prop.configure(spec[0],ORIGIN+spec[1],actors,float(props.size()))
		props.append(prop)
	# World boundary, stone plinths, trunks and pond use the same physics in A/B.
	for rect in [Rect2(-10,-10,660,10),Rect2(-10,360,660,10),Rect2(-10,0,10,360),Rect2(640,0,10,360)]:
		var wall:=Prop.new()
		wall.position=ORIGIN
		add_child(wall)
		wall.body(rect)
	var pond:=StaticBody2D.new()
	pond.position=ORIGIN+Ground.POND.get_center()
	pond.collision_layer=1
	var pond_shape:=CollisionShape2D.new()
	var poly:=ConvexPolygonShape2D.new()
	var points:=PackedVector2Array()
	for i in 24: points.append(Vector2(cos(TAU*i/24.0)*61,sin(TAU*i/24.0)*38))
	poly.points=points
	pond_shape.shape=poly
	pond.add_child(pond_shape)
	add_child(pond)
	player=Actor.new()
	player.role=Actor.ROLE_PLAYER
	player.position=ORIGIN+Vector2(297,276)
	player.max_hp=8
	player.hp=8
	actors.add_child(player)
	combat.player=player
	combat.actors=actors
	combat.inventory={}
	# Existing goblin profile represents a hostile sword combatant, not a new species.
	combat.threats=[combat._threat(&"p4c_raider",&"forest",&"goblin",ORIGIN+Vector2(375,261))]
	combat.extra_threats=[]
	add_child(combat)
	# Body animation contains the blade; suppress the old small-body weapon ink.
	combat._effect.self_modulate=Color(1,1,1,0)
	combat.set_region_active(&"forest",true)
	enemy=combat.threats[0].actor
	for subject in [player,enemy]:
		var view:=View.new()
		view.configure(subject,subject==enemy)
		var ink:=CanvasItemMaterial.new()
		ink.light_mode=CanvasItemMaterial.LIGHT_MODE_UNSHADED
		view.material=ink
		views.append(view)
		# Only the art adapter draws the body; preserve damage sparks and text.
		if subject==enemy and is_instance_valid(subject._warning_overlay): subject._warning_overlay.hide()
	var camera:=Camera2D.new()
	camera.process_callback=Camera2D.CAMERA2D_PROCESS_PHYSICS
	camera.position=ORIGIN+Vector2(320,180)
	camera.position_smoothing_enabled=false
	add_child(camera)
	camera.make_current()
	add_child(ambient)
	painted.position=ORIGIN
	painted.z_index=-2
	add_child(painted)
	painted.draw.connect(paint_pools)
	make_light(ORIGIN+Vector2(-50,-80),1000.0)
	make_light(ORIGIN+Vector2(353,184),230.0)
	make_light(ORIGIN+Vector2(504,226),170.0)
	# Small sconces give the light positions an explicit visual source.
	var torches:=Node2D.new()
	torches.position=ORIGIN
	add_child(torches)
	torches.draw.connect(func() -> void:
		for p in [Vector2(353,184),Vector2(504,226)]:
			torches.draw_rect(Rect2(p-Vector2(2,9),Vector2(4,12)),Color("#453b32"))
			torches.draw_rect(Rect2(p-Vector2(2,12),Vector2(4,4)),Color("#eac27a")))
	add_child(audio)
	build_ui()
	set_style(false,false)
	spawn_time_usec=Time.get_ticks_usec()-start

func make_light(point: Vector2,size: float) -> void:
	var gradient:=Gradient.new()
	gradient.colors=PackedColorArray([Color.WHITE,Color(1,1,1,0)])
	var texture:=GradientTexture2D.new()
	texture.width=256
	texture.height=256
	texture.gradient=gradient
	texture.fill=GradientTexture2D.FILL_RADIAL
	texture.fill_from=Vector2(0.5,0.5)
	texture.fill_to=Vector2(1,0.5)
	var light:=PointLight2D.new()
	light.position=point
	light.texture=texture
	light.texture_scale=size/256.0
	light.shadow_enabled=true
	light.shadow_filter=Light2D.SHADOW_FILTER_NONE
	light.shadow_color=Color(0.07,0.09,0.13,0.42)
	add_child(light)
	lights.append(light)

func set_style(use_dynamic: bool,is_night: bool) -> void:
	dynamic=use_dynamic
	night=is_night
	ambient.color=Color("#61718e") if night else Color("#efebd9")
	for i in lights.size():
		lights[i].enabled=dynamic and (night or i==0)
		lights[i].energy=(0.23 if night else 0.20) if i==0 else 0.68
		lights[i].color=Color("#9caece") if i==0 and night else Color("#ffce86")
	for prop in props: prop.set_mode(dynamic)
	painted.visible=night and not dynamic
	painted.queue_redraw()
	update_status()

func paint_pools() -> void:
	for point in [Vector2(353,184),Vector2(504,226)]:
		for i in range(8,0,-1):
			painted.draw_circle(point,float(i)*8,Color(0.8,0.60,0.32,0.022))

func build_ui() -> void:
	var canvas:=CanvasLayer.new()
	add_child(canvas)
	var panel:=PanelContainer.new()
	panel.position=Vector2(10,8)
	var style:=StyleBoxFlat.new()
	style.bg_color=Color(0.055,0.075,0.085,0.90)
	style.content_margin_left=10
	style.content_margin_right=10
	style.content_margin_top=5
	style.content_margin_bottom=5
	panel.add_theme_stylebox_override("panel",style)
	canvas.add_child(panel)
	status.add_theme_font_size_override("font_size",12)
	panel.add_child(status)
	var help:=Label.new()
	help.position=Vector2(12,312)
	help.add_theme_font_size_override("font_size",11)
	help.text="WASD حركة · Shift ركض · V مراوغة · Space/نقر هجوم\nTab أسلوب A/B · N نهار/ليل · R إعادة المواجهة · Esc خروج"
	help.add_theme_color_override("font_shadow_color",Color.BLACK)
	help.add_theme_constant_override("shadow_offset_x",1)
	help.add_theme_constant_override("shadow_offset_y",1)
	canvas.add_child(help)

func update_status() -> void:
	if not is_instance_valid(player): return
	status.text="CARLOS / P4C   ·   %s   ·   %s\nالصحة %d/8   ·   التحمل %d   ·   الخصم %d/7" % ["B ضوء وظل ديناميكي" if dynamic else "A ظلال مرسومة","ليل" if night else "نهار",player.hp,roundi(combat.resources.state.stamina),enemy.hp]

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_TAB: set_style(not dynamic,night)
			KEY_N: set_style(dynamic,not night)
			KEY_R: reset_encounter()
			KEY_SPACE: attack_pending=true
			KEY_V: roll_pending=true
			KEY_ESCAPE: get_tree().quit()
	if event is InputEventMouseMotion: aim_active=true
	if event is InputEventMouseButton and event.pressed:
		if event.button_index==MOUSE_BUTTON_LEFT: attack_pending=true; aim_active=true
		if event.button_index==MOUSE_BUTTON_RIGHT: roll_pending=true

func movement() -> Vector2:
	if automated: return automation_move
	return Vector2(float(Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT))-float(Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT)),float(Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN))-float(Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP))).normalized()

func begin_roll(heading: Vector2) -> bool:
	if player.hp<=0 or not combat.can_roll_during_attack() or combat.guard.active() or combat.special.active(): return false
	if not combat.resources.can_spend_stamina(Resources.DODGE_COST): return false
	if not dodge.begin(heading): return false
	combat.commit_roll_cancel()
	combat.resources.spend_stamina(Resources.DODGE_COST)
	return true

func _physics_process(delta: float) -> void:
	var direction:=movement()
	var aim: Vector2=(get_global_mouse_position()-player.position-Combat.AIM_OFFSET).normalized() if aim_active and not automated else player.facing
	if roll_pending:
		roll_pending=false
		begin_roll(direction if not direction.is_zero_approx() else aim)
	if attack_pending:
		attack_pending=false
		if not dodge.active(): combat.attack(aim)
	var speed: float=Actor.WALK
	var sprint:=not automated and Input.is_physical_key_pressed(KEY_SHIFT) and not direction.is_zero_approx() and not combat.sword_combo.active() and not dodge.active() and combat.resources.can_spend_stamina(Resources.SPRINT_PER_SECOND*delta)
	if sprint: speed=Actor.RUN
	if combat.sword_combo.active(): speed*=combat.sword_movement_factor()
	if dodge.active():
		direction=dodge.state.direction
		speed=dodge.motion_speed()*minf(1.0,float(dodge.state.remaining)/maxf(delta,Dodge.EPS))
	player.show_dodge(dodge.active())
	combat.sync_combat_presentation(dodge.progress())
	var before: Vector2=player.position
	player.drive(direction if player.hp>0 else Vector2.ZERO,speed,delta)
	var traveled:=before.distance_to(player.position)
	total_distance+=traveled
	if sprint and traveled>0.04: combat.resources.spend_stamina(Resources.SPRINT_PER_SECOND*delta)
	if total_distance-last_step>18.0:
		last_step=total_distance
		audio.step(absf(player.position.x-ORIGIN.x-305)<60)
	dodge.advance(delta)
	if not dodge.active() and not aim.is_zero_approx():
		var locked: Vector2=combat.committed_heading()
		player.face_aim(locked if not locked.is_zero_approx() else (aim if aim_active else player.facing))
	combat.tick(delta)
	var warning: bool=enemy._warn_time>0.0
	if warning and not was_warning: cue_count+=1; audio.tell()
	was_warning=warning
	for view in views: view.sync(delta)
	for prop in props: prop.update_cover(player.position,delta)
	update_status()

func reset_encounter() -> void:
	# Explicit sample-only reset; no save, loot or progression writes.
	combat._clear_attacks()
	dodge.reset()
	combat.resources.state=Resources.initial()
	player.hp=8
	player.position=ORIGIN+Vector2(297,276)
	player.reset_physics_interpolation()
	combat.pursuit_memory.clear()
	combat.goblin_poise.clear(&"p4c_raider")
	var threat: Dictionary=combat.threats[0]
	threat.merge(combat._threat(&"p4c_raider",&"forest",&"goblin",ORIGIN+Vector2(375,261)),true)
	threat.actor=enemy
	enemy.hp=7
	enemy.position=threat.home
	enemy.collision_layer=4
	enemy._hurtbox.collision_layer=8
	enemy.reset_physics_interpolation()
	enemy.show_warning(0,1,Vector2.LEFT)

func gameplay_signature() -> Dictionary:
	return {"player":player.position,"hp":player.hp,"enemy":enemy.position,"enemy_hp":enemy.hp,"stamina":combat.resources.state.duplicate(true),"dodge":dodge.state.duplicate(true),"threat":combat.threats[0].duplicate(true),"player_layers":Vector2i(player.collision_layer,player.collision_mask),"enemy_layers":Vector2i(enemy.collision_layer,enemy.collision_mask)}
