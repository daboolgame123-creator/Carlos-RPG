extends Node2D
## The lab owns its render nodes, camera and physics. It opens no game or save.

const Cover := preload("res://presentation/depth_cover.gd")
const BridgeArt := preload("res://presentation/p8_bridge_art.gd")
const Clock := preload("res://world_clock.gd")
const FIELD := Rect2(Vector2.ZERO, Vector2(1024, 1024))
const START := Vector2(371, 466)

var baked_image: Image
var pilot_enabled := true
var night := false
var breeze := 0.0
var covers: Array[Node2D] = []
@onready var player := $Subjects/Carlos
@onready var camera: Camera2D = $Camera2D

func _enter_tree() -> void:
	$Subjects/Carlos.role = &"player"

func _ready() -> void:
	if baked_image != null:
		var sprite := Sprite2D.new()
		sprite.centered = false
		sprite.texture = ImageTexture.create_from_image(baked_image)
		$Ground.add_child(sprite)
		baked_image = null
	for subject in $Subjects.get_children():
		if subject is Cover:
			covers.append(subject)
	_build_water_boundary()
	set_lighting(false)
	aim_camera()

func _build_water_boundary() -> void:
	var layout: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://world_authoring/hybrid_lab/layout.json"))
	for south in [false, true]:
		var left := PackedVector2Array()
		var right := PackedVector2Array()
		for sample in layout.river:
			if (south and sample[1] < layout.crossing[1]) or (not south and sample[1] > layout.crossing[0]):
				continue
			# Keep collision inside the visibly wet band, accounting for edge noise.
			left.append(Vector2(sample[0] - sample[2] + 4, sample[1]))
			right.append(Vector2(sample[0] + sample[2] - 4, sample[1]))
		right.reverse()
		var boundary := CollisionPolygon2D.new()
		boundary.polygon = left + right
		$WaterBoundary.add_child(boundary)

func set_lighting(value: bool) -> void:
	night = value
	var clock := Clock.new()
	clock.hours = 22.0 if night else 12.0
	$Light.color = clock.daylight()
	clock.free()
	$Subjects/ReedHouse.set_daylight($Light.color)

func aim_camera() -> void:
	camera.position = player.position + Vector2(143, 16)

func move_player(direction: Vector2, delta: float) -> void:
	player.drive(direction.limit_length(), player.WALK, delta, false)
	var inset := FIELD.grow(-8)
	player.position = player.position.clamp(inset.position, inset.end)
	aim_camera()

func present(delta: float) -> void:
	breeze += delta
	var foot: Vector2 = player.global_position
	RenderingServer.global_shader_parameter_set(&"art02_breeze", Vector4(breeze, 2, foot.x, foot.y))
	var subjects := BridgeArt.sample_subjects($Subjects, player)
	for cover in covers:
		cover.advance_subjects(subjects, delta)

func _physics_process(delta: float) -> void:
	if not pilot_enabled:
		return
	var arrows := Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
	var keys := Vector2(
		float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A)),
		float(Input.is_physical_key_pressed(KEY_S)) - float(Input.is_physical_key_pressed(KEY_W)))
	move_player(arrows if not arrows.is_zero_approx() else keys, delta)
	present(delta)

func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	match event.physical_keycode:
		KEY_1: camera.zoom = Vector2(0.68, 0.68)
		KEY_2: camera.zoom = Vector2.ONE
		KEY_N: set_lighting(not night)
		KEY_R:
			player.position = START
			player.reset_physics_interpolation()
