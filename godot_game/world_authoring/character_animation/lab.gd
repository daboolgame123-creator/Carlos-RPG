extends Node2D
## Standalone lab. Movement uses the house lab's actual player controller.
const Art = preload("view.gd")
const Actor = preload("res://actor.gd")
const START := Vector2(657, 310)
const ZOOM: Array[float] = [1.0, 2.0, 4.0]
const DIRECTIONS: Array[Vector2] = [Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT, Vector2.UP]
const MODE_NAMES := ["اللعب", "الوقوف", "المشي"]
const TIER_NAMES := ["خفيفة", "متوازنة", "كاملة"]
const FACING_NAMES := ["أمام", "يسار", "يمين", "خلف"]

@onready var stage = $Stage
@onready var player: Actor = stage.player
@onready var camera: Camera2D = stage.camera
@onready var hud: Label = $Overlay/Panel/Readout
var painted: Art
var contact_shadow := Polygon2D.new()
var contrast := true
var slow := false
var zoom_index := 0
var mode := 0
var inspect_row := 0
var time_scale_before := 1.0

func _ready() -> void:
	time_scale_before = Engine.time_scale
	stage.set_physics_process(false)
	stage.set_process_unhandled_key_input(false)
	stage.get_node("Props/Slate").queue_free()
	stage.get_node("Props/Gallery").queue_free()
	camera.reparent(self)
	painted = Art.new()
	# The actor stays on the house Y-sort plane. Snap only the child view.
	player.add_child(painted)
	contact_shadow.polygon = PackedVector2Array([Vector2(-7,0), Vector2(-5,-2),
		Vector2(5,-2), Vector2(8,0), Vector2(6,2), Vector2(-5,2)])
	contact_shadow.color = Color(0.06, 0.09, 0.09, 0.38)
	contact_shadow.show_behind_parent = true
	painted.add_child(contact_shadow)
	reset()

func _exit_tree() -> void:
	Engine.time_scale = time_scale_before

func controls() -> Vector2:
	return Vector2(stage._axis(KEY_D, KEY_RIGHT, KEY_A, KEY_LEFT),
		stage._axis(KEY_S, KEY_DOWN, KEY_W, KEY_UP)).normalized()

func _physics_process(delta: float) -> void:
	step(controls(), delta)

func step(input: Vector2, delta: float) -> void:
	var before := player.position
	var steer := input if mode == 0 else Vector2.ZERO
	player.drive(steer, Actor.WALK, delta)
	var travel := player.position - before
	var heading := Vector2(player.facing) if mode == 0 else DIRECTIONS[inspect_row]
	if travel.length() > 0.04:
		heading = travel.normalized()
	painted.animate(travel, heading, delta, mode, Actor.WALK)
	update_view(delta)

func update_view(delta: float) -> void:
	var scale_factor := minf(get_window().size.x / 640.0, get_window().size.y / 360.0)
	var screen_scale := maxf(1.0, scale_factor) * ZOOM[zoom_index]
	# Snap only the renderable foot and the tracking camera to the same screen
	# grid. No ProjectSettings, physics transform or real movement is changed.
	var snapped := (player.global_position * screen_scale).round() / screen_scale
	painted.global_position = snapped
	camera.global_position = snapped - Vector2(0, 16)
	camera.zoom = Vector2.ONE * ZOOM[zoom_index]
	camera.force_update_scroll()
	stage.present(delta)
	painted.light(stage.night)
	hud.text = "%s   ·   %s   ·   %s   ·   %s   ·   %s" % [
		"C" if contrast else "الحالي", MODE_NAMES[mode], FACING_NAMES[painted.row],
		"22:00" if stage.night else "12:00", TIER_NAMES[stage.tier]]

func set_art(value: bool) -> void:
	contrast = value
	player.self_modulate.a = 0.0 if value else 1.0
	painted.visible = value

func reset() -> void:
	mode = 0
	inspect_row = 0
	zoom_index = 0
	slow = false
	Engine.time_scale = time_scale_before
	player.position = START
	player.facing = Vector2.DOWN
	player.reset_physics_interpolation()
	stage.set_quality(2)
	stage.set_night(false)
	painted.phase = 0.0
	painted.breath = 0.0
	painted.row = 0
	painted.show_frame(false, 0)
	$Overlay.visible = true
	set_art(true)
	update_view(0.0)

func _unhandled_key_input(event: InputEvent) -> void:
	if not event.pressed or event.echo:
		return
	match event.physical_keycode:
		KEY_N: stage.set_night(not stage.night)
		KEY_Q: stage.set_quality((stage.tier + 1) % 3)
		KEY_Z: zoom_index = (zoom_index + 1) % ZOOM.size()
		KEY_TAB: set_art(not contrast)
		KEY_C:
			mode = (mode + 1) % 3
			painted.animate(Vector2.ZERO, DIRECTIONS[inspect_row], 0.0, mode, Actor.WALK)
		KEY_F:
			inspect_row = (inspect_row + 1) % DIRECTIONS.size()
			if mode != 0:
				painted.animate(Vector2.ZERO, DIRECTIONS[inspect_row], 0.0, mode, Actor.WALK)
		KEY_X:
			slow = not slow
			Engine.time_scale = time_scale_before * (0.5 if slow else 1.0)
		KEY_H: $Overlay.visible = not $Overlay.visible
		KEY_R: reset()
		KEY_ESCAPE: get_tree().quit()
		_: return
	update_view(0.0)
	DisplayServer.window_set_title("Carlos RPG | P9 Character Animation" + (" | 0.5x" if slow else ""))
