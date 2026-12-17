extends Node2D
## A short cosmetic trail. Settlement is already complete when this node starts.

const DURATION := 0.48
const PARTICLES := 6
var _target: Node2D
var _elapsed := 0.0

func _ready() -> void:
	z_index = 9

func launch(point: Vector2, target: Node2D) -> void:
	global_position = point + Vector2(0, -8)
	_target = target

func _process(delta: float) -> void:
	_elapsed += delta
	if _elapsed >= DURATION or not is_instance_valid(_target) or global_position.distance_squared_to(_target.global_position) > 320.0 * 320.0:
		queue_free()
		return
	queue_redraw()

func _draw() -> void:
	if not is_instance_valid(_target): return
	var destination := to_local(_target.global_position + Vector2(0, -10))
	for index in PARTICLES:
		var progress := clampf((_elapsed - float(index) * 0.015) / 0.40, 0.0, 1.0)
		if progress <= 0.0 or progress >= 1.0: continue
		var spread := Vector2(float(index) - 2.5, -3.0 - float(index % 3)) * 5.0
		var point := destination * progress + spread * sin(progress * PI)
		var opacity := minf(progress * 7.0, (1.0 - progress) * 5.0)
		draw_circle(point, 1.8 - progress * 0.6, Color(0.63, 0.91, 0.84, opacity))
