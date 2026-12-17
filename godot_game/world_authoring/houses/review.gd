extends Node2D
## Standalone art review. No world simulation, session menu or save writer.
const Actor = preload("res://actor.gd")
const Clock = preload("res://world_clock.gd")
const Quality = preload("res://presentation/p8d_slice_quality.gd")
const Bridge = preload("res://presentation/p8_bridge_art.gd")
const Ambiance = preload("res://presentation/p8d_ambiance.gd")
const Cover = preload("res://presentation/depth_cover.gd")

var player: Actor
var camera := Camera2D.new()
var tier := Quality.FULL
var night := false
var breeze := 0.0
var clock := Clock.new()

func _ready() -> void:
	clock.managed = true
	add_child(clock)
	player = preload("res://actor.tscn").instantiate()
	player.role = Actor.ROLE_PLAYER
	player.tint = Color("#516d8b")
	player.light = Color("#9fc0c1")
	player.position = $Start.position
	$Props.add_child(player)
	camera.process_callback = Camera2D.CAMERA2D_PROCESS_PHYSICS
	camera.limit_left = 0
	camera.limit_top = 0
	camera.limit_right = 960
	camera.limit_bottom = 576
	player.add_child(camera)
	set_quality(Quality.FULL)
	set_night(false)

func set_quality(value: int) -> void:
	tier = Quality.normalize(value)
	for prop in $Props.get_children():
		if prop is Cover and not prop.has_method("set_daylight"):
			prop.set_idle_static(tier == Quality.LOW)
	DisplayServer.window_set_title("Carlos RPG   ·   P9    |    N  ☀ / ☾    |    Q  " + Quality.NAMES[tier])

func set_night(value: bool) -> void:
	night = value
	clock.hours = 22.0 if night else 12.0
	$Light.color = clock.daylight()
	for prop in $Props.get_children():
		if prop.has_method("set_daylight"):
			prop.set_daylight($Light.color)

func _unhandled_key_input(event: InputEvent) -> void:
	if not event.pressed or event.echo: return
	match event.physical_keycode:
		KEY_N: set_night(not night)
		KEY_Q: set_quality((tier + 1) % 3)
		KEY_R:
			player.position = $Start.position
			player.reset_physics_interpolation()
		KEY_ESCAPE: get_tree().quit()

func _axis(positive: Key, alternate: Key, negative: Key, other: Key) -> float:
	return float(Input.is_physical_key_pressed(positive) or Input.is_key_pressed(alternate)) \
		- float(Input.is_physical_key_pressed(negative) or Input.is_key_pressed(other))

func _physics_process(delta: float) -> void:
	var direction := Vector2(_axis(KEY_D, KEY_RIGHT, KEY_A, KEY_LEFT), _axis(KEY_S, KEY_DOWN, KEY_W, KEY_UP))
	var sprint := Input.is_key_pressed(KEY_SHIFT)
	player.drive(direction.normalized(), Actor.RUN if sprint else Actor.WALK, delta, sprint)
	present(delta)

func present(delta: float) -> void:
	breeze += delta
	var foot := player.global_position
	RenderingServer.global_shader_parameter_set(&"art02_breeze", Vector4(breeze,tier,foot.x,foot.y))
	var subjects := Bridge.sample_subjects($Props, player)
	var cover := 0.0
	for prop in $Props.get_children():
		if prop is Cover:
			prop.advance_subjects(subjects, delta)
			if not prop.slots.is_empty():
				cover = maxf(cover, 1.0 - prop.alpha_at(prop.to_local(foot - Vector2(0,19))))
		elif prop.has_method("present"):
			prop.present(foot, $Light.color, delta)
	var darkness := float(night)
	player.use_p8b3_visibility(darkness, Ambiance.readable_canopy(clampf(cover / 0.70, 0.0, 1.0), darkness))
