extends Node2D

# A disposable view of a real economic task. Inventories, work and deadlines live
# in the economy, so unloading this node never completes or cancels a task.
const ACTIVITIES := [&"mine", &"farm", &"chop", &"bake", &"smith", &"trade", &"hungry"]
const OUTLINE := Color("#303039")
const HANDLE := Color("#a46e46")
const METAL := Color("#b4c5c7")
const GOLD := Color("#e8bd69")
const FRAME_SECONDS := 0.125

var activity: StringName = &"idle"
var frame_index := 0
var _timer: Timer

func _ready() -> void:
	name = "WorkActivity"
	_timer = Timer.new()
	_timer.wait_time = FRAME_SECONDS
	_timer.timeout.connect(_on_frame)
	add_child(_timer)
	_refresh()

func set_activity(value: StringName) -> void:
	var next: StringName = value if value in ACTIVITIES else &"idle"
	if activity == next:
		return
	activity = next
	frame_index = 0
	_refresh()

func _refresh() -> void:
	visible = activity != &"idle"
	if is_instance_valid(_timer):
		if visible:
			_timer.start()
		else:
			_timer.stop()
	queue_redraw()

func _on_frame() -> void:
	frame_index = (frame_index + 1) % 8
	queue_redraw()

func _draw() -> void:
	var lifted := frame_index < 3 or frame_index >= 6
	match activity:
		&"mine":
			# The raised pick and the contact flash have distinct silhouettes.
			_tool(-0.85 if lifted else 0.65, false)
			if frame_index == 3 or frame_index == 4:
				_sparks(Vector2(22, -3), METAL)
		&"chop":
			_tool(-0.85 if lifted else 0.65, true)
			if frame_index == 3 or frame_index == 4:
				_sparks(Vector2(22, -3), HANDLE.lightened(0.2))
		&"farm":
			var reach := 3.0 if frame_index < 4 else 0.0
			draw_line(Vector2(5, -14), Vector2(21 + reach, -3), OUTLINE, 4.0)
			draw_line(Vector2(5, -14), Vector2(21 + reach, -3), HANDLE, 2.0)
			_pix(19 + reach, -3, 8, 3, METAL)
			_pix(22 + reach, -1, 2, 3, METAL.darkened(0.3))
			if frame_index == 4:
				_sparks(Vector2(25, 2), Color("#96805a"))
		&"bake":
			# A flour-dusted board and hands kneading a real pending bread batch.
			_pix(9, -8, 21, 3, OUTLINE)
			_pix(10, -8, 19, 2, HANDLE)
			_pix(13, -12, 11, 4, GOLD)
			_pix(15, -13, 7, 2, GOLD.lightened(0.25))
			var hand_y := -14.0 if lifted else -11.0
			_pix(9, hand_y, 5, 3, Color("#efbc89"))
			_pix(22, hand_y, 5, 3, Color("#efbc89"))
			if frame_index == 3:
				_pix(13, -17, 2, 2, Color("#eee0bd"))
				_pix(25, -15, 1, 2, Color("#eee0bd"))
		&"smith":
			_pix(11, -6, 17, 4, OUTLINE)
			_pix(13, -6, 12, 2, METAL.darkened(0.28))
			_pix(16, -2, 6, 3, OUTLINE)
			_pix(14, -8, 8, 2, Color("#e7a160"))
			draw_set_transform(Vector2(9, -15), -0.8 if lifted else 0.55)
			_pix(0, -1, 12, 3, OUTLINE)
			_pix(0, 0, 11, 2, HANDLE)
			_pix(9, -5, 6, 9, OUTLINE)
			_pix(10, -4, 4, 7, METAL)
			draw_set_transform(Vector2.ZERO)
			if frame_index == 3 or frame_index == 4:
				_sparks(Vector2(21, -8), Color("#ffcc78"))
		&"trade":
			var bob := 1 if frame_index % 4 < 2 else 0
			_pix(7, -13 - bob, 11, 12, OUTLINE)
			_pix(8, -12 - bob, 9, 10, Color("#a87e52"))
			_pix(10, -15 - bob, 5, 3, Color("#d6b77e"))
			_pix(10, -11 - bob, 5, 2, Color("#70523d"))
		&"hungry":
			# A need indicator, separate from the work silhouettes.
			_pix(5, -38, 18, 10, OUTLINE)
			_pix(6, -37, 16, 8, Color("#e7ddbe"))
			_pix(7, -28, 3, 2, OUTLINE)
			_pix(10, -34, 8, 4, GOLD)
			_pix(12, -35, 4, 2, GOLD.lightened(0.2))

func _tool(angle: float, axe: bool) -> void:
	draw_set_transform(Vector2(8, -15), angle)
	_pix(0, -1, 18, 4, OUTLINE)
	_pix(0, 0, 17, 2, HANDLE)
	if axe:
		_pix(13, -7, 7, 8, OUTLINE)
		_pix(14, -6, 5, 6, METAL)
		_pix(19, -5, 2, 5, METAL.lightened(0.25))
	else:
		_pix(13, -6, 4, 12, OUTLINE)
		_pix(14, -5, 2, 10, METAL)
		_pix(12, -6, 2, 2, METAL)
		_pix(16, 4, 2, 2, METAL)
	draw_set_transform(Vector2.ZERO)

func _sparks(center: Vector2, color: Color) -> void:
	var spread := 2.0 if frame_index == 3 else 5.0
	_pix(center.x - spread, center.y - 4, 2, 2, color)
	_pix(center.x + spread, center.y - 2, 2, 1, color.lightened(0.2))
	_pix(center.x + 1, center.y - spread - 4, 1, 2, color)

func _pix(x: float, y: float, width: float, height: float, color: Color) -> void:
	draw_rect(Rect2(x, y, width, height), color)
