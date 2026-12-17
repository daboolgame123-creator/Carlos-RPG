extends Node2D

@onready var wheel := get_node_or_null("Wheel") as Sprite2D
@onready var drive := get_node_or_null("Drive") as AudioStreamPlayer2D
@onready var window := $Window as Polygon2D

func _ready() -> void:
	if drive != null:
		var loop := drive.stream.duplicate() as AudioStreamWAV
		loop.loop_mode = AudioStreamWAV.LOOP_FORWARD
		loop.loop_end = int(loop.get_length() * loop.mix_rate)
		drive.stream = loop
		drive.tree_exiting.connect(drive.stop)
		drive.play()

func present(daylight: Color, delta: float) -> void:
	window.visible = daylight.r < 0.80
	window.modulate.a = (1.0 - smoothstep(0.49, 0.80, daylight.r)) * 0.88
	if wheel != null:
		wheel.rotation = fposmod(wheel.rotation + delta * 1.18, TAU)
