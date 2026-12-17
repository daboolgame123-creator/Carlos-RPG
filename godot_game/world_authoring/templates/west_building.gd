extends Node2D

@onready var wheel := get_node_or_null("Wheel") as Sprite2D
@onready var drive := get_node_or_null("Drive") as AudioStreamPlayer2D
@onready var window := $Window as Polygon2D

func _ready() -> void:
	if drive != null:
		drive.tree_exiting.connect(drive.stop)

func present(observer: Vector2, daylight: Color, delta: float) -> void:
	window.visible = daylight.r < 0.80
	window.modulate.a = (1.0 - smoothstep(0.49, 0.80, daylight.r)) * 0.88
	if wheel != null:
		wheel.rotation = fposmod(wheel.rotation + delta * 1.18, TAU)
	if drive != null:
		var distance := observer.distance_to(drive.global_position)
		# At the audible limit, retain one playback while the listener crosses the edge.
		if drive.playing and distance > drive.max_distance + 16.0:
			drive.stop()
		elif not drive.playing and distance < drive.max_distance:
			drive.play()
