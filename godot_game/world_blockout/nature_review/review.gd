extends "res://world_blockout/surface.gd"

const Exploration = preload("res://exploration_ledger.gd")
const Clock = preload("res://world_clock.gd")
const Quality = preload("res://presentation/p8d_slice_quality.gd")
const Landscape = preload("res://world_blockout/nature_review/landscape.gd")
const REVIEW_SAVE := "user://saves/tests/p9-nature-review"

@onready var clock := Clock.new()
@onready var light := CanvasModulate.new()
var landscape: Node2D
var quality := Quality.BALANCED
var breeze_time := 0.0

func _review_spawn() -> Vector2:
	return Vector2(28130,37212)

func _review_save_path() -> String:
	return REVIEW_SAVE

func _ready() -> void:
	if not preview_spawn.is_finite():
		preview_spawn = _review_spawn()
	super()
	store = Store.new(_validate_save, _review_save_path())
	preview_spawn = Vector2.INF
	_load_checkpoint()
	clock.hours = 11.0
	add_child(clock)
	add_child(light)
	landscape = Landscape.new()
	add_child(landscape)
	landscape.configure(stream.plan)
	light.color = current_light()

func current_light() -> Color:
	var daylight: Color = clock.daylight()
	if Exploration.weather(clock.hours) == &"mist":
		return daylight.lerp(Color("#b8c7c3"), 0.15)
	return daylight

func _process(delta: float) -> void:
	light.color = current_light()
	breeze_time += delta
	RenderingServer.global_shader_parameter_set(&"art02_breeze",
		Vector4(breeze_time, quality, player.position.x, player.position.y))
	landscape.advance(player.position, light.color, delta, quality)

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_N:
			clock.hours = 6.25 if event.shift_pressed else (22.0 if clock.hour < 19.0 else 11.0)
			get_viewport().set_input_as_handled()
			return
		if event.physical_keycode in [KEY_1, KEY_2, KEY_3]:
			quality = Quality.normalize(event.physical_keycode - KEY_1)
			get_viewport().set_input_as_handled()
			return
	super(event)
