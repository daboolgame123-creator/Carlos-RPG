extends Control

signal close_requested
signal destination_requested(point: Vector2)

const Plan = preload("res://world_blockout/surface_plan.gd")
const INK := Color("#f0e8d2")
const MAP_NAMES := [
	["الشمال", Vector2(38500, 4200)], ["الغرب", Vector2(15500, 24600)],
	["الوسط", Vector2(36700, 27100)], ["الشرق", Vector2(65200, 33000)],
	["الجنوب", Vector2(42400, 70300)]
]

var plan: RefCounted
var player: Node2D
var developer_mode := false
var gate_open := false
var map_zoom := 1.0
var _center := Vector2(37500, 37500)
var _clip: Control
var _plot: Control
var _footer: Label
var _status := ""
var _press := Vector2.INF
var _pan_button := 0
var _dragged := false

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var background := ColorRect.new()
	background.color = Color("#172522")
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(background)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_clip = Control.new()
	_clip.clip_contents = true
	_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_clip)
	_plot = Control.new()
	_plot.mouse_filter = Control.MOUSE_FILTER_STOP
	_clip.add_child(_plot)
	_plot.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_plot.draw.connect(_draw_map)
	_plot.gui_input.connect(_handle_plot)
	var title := Label.new()
	title.text = "خريطة السطح"
	add_child(title)
	title.reset_size()
	title.position = Vector2(12, 7)
	_button("إغلاق", -66, close_requested.emit)
	_button("إعادة العرض", -172, reset_view)
	_footer = Label.new()
	_footer.add_theme_font_size_override("font_size", 12)
	_footer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_footer)
	resized.connect(_layout)
	visibility_changed.connect(_reset_pointer)
	_layout()

func _button(text: String, right: float, callback: Callable) -> void:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	add_child(button)
	button.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	button.offset_left = right
	button.offset_right = right + (56 if right == -66 else 100)
	button.offset_top = 4
	button.pressed.connect(callback)

func _layout() -> void:
	_clip.position = Vector2(10, 38)
	_clip.size = (size - Vector2(20, 70)).max(Vector2.ONE)
	_footer.size.x = maxf(size.x - 24.0, 1.0)
	_footer.position = Vector2(12, size.y - 26)
	refresh()

func refresh() -> void:
	if not is_instance_valid(_plot):
		return
	_plot.queue_redraw()
	_refresh_footer()

func _refresh_footer() -> void:
	if not _status.is_empty():
		_footer.text = _status
	elif developer_mode:
		_footer.text = "البكرة للتكبير · اسحب للتحريك · انقر للانتقال · البرتقالي للأبراج"
	else:
		_footer.text = "البكرة للتكبير · اسحب للتحريك · البرتقالي للأبراج"

func set_status(message: String) -> void:
	_status = message
	_refresh_footer()

func reset_view() -> void:
	map_zoom = 1.0
	_center = plan.bounds.get_center()
	set_status("")
	_plot.queue_redraw()

func _reset_pointer() -> void:
	_pan_button = 0
	_press = Vector2.INF
	_dragged = false
	if visible:
		set_status("")

func _scale_factor() -> float:
	return minf(_plot.size.x / plan.bounds.size.x, _plot.size.y / plan.bounds.size.y) * map_zoom

func world_to_plot(point: Vector2) -> Vector2:
	return _plot.size * 0.5 + (point - _center) * _scale_factor()

func plot_to_world(point: Vector2) -> Vector2:
	return _center + (point - _plot.size * 0.5) / _scale_factor()

func _handle_plot(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		if _pan_button != 0:
			_dragged = _dragged or event.position.distance_to(_press) > 4.0
			if _dragged:
				_center = (_center - event.relative / _scale_factor()).clamp(plan.bounds.position, plan.bounds.end)
				set_status("")
				_plot.queue_redraw()
		else:
			_describe(event.position)
		_plot.accept_event()
	elif event is InputEventMouseButton:
		match event.button_index:
			MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
				if event.pressed:
					var focus := plot_to_world(event.position)
					map_zoom = clampf(map_zoom * (1.22 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.22), 1.0, 12.0)
					_center = (_center + focus - plot_to_world(event.position)).clamp(plan.bounds.position, plan.bounds.end)
					set_status("")
					_plot.queue_redraw()
			MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE:
				if event.pressed:
					_pan_button = event.button_index
					_press = event.position
					_dragged = false
				elif event.button_index == _pan_button:
					var click: bool = not _dragged and event.position.distance_to(_press) <= 4.0
					_pan_button = 0
					if click and developer_mode and event.button_index == MOUSE_BUTTON_LEFT:
						destination_requested.emit(plot_to_world(event.position))
		_plot.accept_event()

func _describe(local: Vector2) -> void:
	var at := plot_to_world(local)
	if not plan.bounds.has_point(at):
		set_status("")
		return
	var closest := ""
	var distance := 10.0
	for id in plan.sites:
		var candidate := world_to_plot(plan.sites[id].access_position).distance_to(local)
		if candidate < distance:
			distance = candidate
			closest = id
	set_status("%s    X %.0f  Y %.0f" % [closest, at.x, at.y])

func _draw_map() -> void:
	_plot.draw_rect(Rect2(Vector2.ZERO, _plot.size), Color("#202d2c"))
	var factor := _scale_factor()
	_plot.draw_set_transform(world_to_plot(Vector2.ZERO), 0.0, Vector2.ONE * factor)
	_plot.draw_rect(plan.bounds, Plan.WATER)
	for feature in plan.features:
		if feature.color.a > 0.0 and feature.bounds.get_area() >= 100000.0 and not feature.gate:
			_plot.draw_colored_polygon(feature.poly, feature.color)
	_plot.draw_set_transform(Vector2.ZERO)
	for route: PackedVector2Array in plan.routes.values():
		var line := PackedVector2Array()
		for at in route:
			line.append(world_to_plot(at))
		_plot.draw_polyline(line, Color("#e4c894"), 1.35, true)
	for label in MAP_NAMES:
		var at := world_to_plot(label[1])
		# TextLine shapes the Arabic labels before drawing them on the map.
		_draw_label(label[0], at)
	for site in plan.sites.values():
		var at := world_to_plot(site.access_position)
		var role: String = site.get("gate_role", "")
		if role in ["mandatory", "optional"]:
			var radius := 3.1 if role == "mandatory" else 2.15
			_plot.draw_rect(Rect2(at - Vector2.ONE * radius, Vector2.ONE * radius * 2.0), Color("#fc986a"))
		else:
			_plot.draw_circle(at, 1.55, INK)
	_plot.draw_arc(world_to_plot(plan.gate), 5.0, 0.0, TAU, 20, Color("#8ee3a6") if gate_open else Color("#ff9475"), 1.5, true)
	var current := world_to_plot(player.position)
	_plot.draw_circle(current, 6.0, Color("#293935"))
	_plot.draw_circle(current, 3.9, Color.WHITE)

func _draw_label(value: String, point: Vector2) -> void:
	var line := TextLine.new()
	line.add_string(value, ThemeDB.fallback_font, 13)
	line.draw_outline(_plot.get_canvas_item(), point - Vector2(line.get_size().x * 0.5, 0), 3, Color("#26312c"))
	line.draw(_plot.get_canvas_item(), point - Vector2(line.get_size().x * 0.5, 0), INK)
