extends Camera2D

@export_range(0.10, 1.0, 0.01) var minimum_zoom := 0.15
@export_range(1.0, 4.0, 0.01) var maximum_zoom := 2.50
@export_range(0.15, 2.50, 0.01) var home_zoom := 0.68
@export_range(1.0, 30.0, 0.5) var zoom_response := 12.0

var target_zoom := 0.68

func _ready() -> void:
	reset_view()
	zoom = Vector2.ONE * target_zoom

func adjust_zoom(wheel_steps: float) -> void:
	if is_finite(wheel_steps):
		target_zoom = clampf(target_zoom * pow(1.18, clampf(wheel_steps, -8.0, 8.0)), minimum_zoom, maximum_zoom)

func reset_view() -> void:
	target_zoom = clampf(home_zoom, minimum_zoom, maximum_zoom)

func _process(delta: float) -> void:
	var next := lerpf(zoom.x, target_zoom, 1.0 - exp(-zoom_response * delta))
	if absf(next - target_zoom) < 0.001:
		next = target_zoom
	if next != zoom.x:
		zoom = Vector2.ONE * next
