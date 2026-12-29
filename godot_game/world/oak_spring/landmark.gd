@tool
extends Node2D

const Terrain = preload("res://world/art_identity/terrain.gd")
const TINTS := [Color.WHITE, Color("#e7b99a"), Color("#879bbb")]

@export var source_id := ""
var terrain: Terrain
var _profile := 0
@onready var _wheel := get_node_or_null("Visual/Wheel") as Sprite2D
@onready var _sound := get_node_or_null("Visual/WaterDrive") as AudioStreamPlayer2D


func _ready() -> void:
	set_notify_local_transform(true)
	_register_visual()
	set_profile(_profile)
	set_process(_wheel != null and not Engine.is_editor_hint())


func configure_projection(projection: Terrain, _catalog: Resource) -> void:
	terrain = projection
	if is_node_ready():
		_register_visual()


func authoring_issue() -> String:
	return "" if is_zero_approx(rotation) else "أعد دوران المعلم إلى صفر."


func set_profile(index: int) -> void:
	_profile = index
	if is_node_ready():
		$Visual.modulate = TINTS[index]


func _notification(what: int) -> void:
	if what == NOTIFICATION_LOCAL_TRANSFORM_CHANGED and is_node_ready():
		_register_visual()


func _register_visual() -> void:
	if terrain != null:
		var foot := terrain.bounds.position + position
		$Visual.position = terrain.project(foot) - foot
		$Visual.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		for piece in $Visual.get_children():
			if piece is Polygon2D:
				piece.antialiased = false


func refresh_projection() -> void:
	_register_visual()


func _process(delta: float) -> void:
	var camera := get_viewport().get_camera_2d()
	if camera == null:
		return
	var distance := camera.get_screen_center_position().distance_to($Visual.global_position)
	if distance < 620.0:
		_wheel.rotation = fposmod(_wheel.rotation + delta * 1.08, TAU)
	if distance < _sound.max_distance and not _sound.playing:
		_sound.play()
	elif distance > _sound.max_distance + 15.0 and _sound.playing:
		_sound.stop()
