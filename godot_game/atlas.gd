extends CanvasLayer

const Map = preload("res://atlas_canvas.gd")
const PANEL := Color("#172d24")
const INSET := Color("#0d211a")
const BORDER := Color("#748366")
const BRASS := Color("#b9a46a")
const GOLD := Color("#f0d998")
const TEXT := Color("#e6e9d1")
const MUTED := Color("#bdc9af")

var _regions: Array = []
var _places: Array = []
var _discovered: Array[StringName] = []
var _player_position := Vector2.ZERO
var _selected: StringName = &""
var _listed: Array[Dictionary] = []
var _font := SystemFont.new()
var _overlay: ColorRect
var _map: Map
var _picker: OptionButton
var _detail_title: Label
var _detail: Label


func _ready() -> void:
	layer = 20
	_font.font_names = PackedStringArray(["Tahoma", "Noto Sans Arabic", "Segoe UI", "DejaVu Sans"])
	_overlay = ColorRect.new()
	_overlay.color = Color("#06110dc2")
	_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_overlay.layout_direction = Control.LAYOUT_DIRECTION_LTR
	add_child(_overlay)
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var panel := _panel(_overlay, Rect2(15, 14, 610, 332), PANEL, BRASS)
	_label(panel, Rect2(343, 8, 251, 24), "أطلس الطريق", 18, GOLD)
	_label(panel, Rect2(343, 32, 251, 16), "المواقع المكتشفة على امتداد الطريق", 11, MUTED)
	_button(panel, Rect2(13, 13, 82, 27), "إغلاق · Esc", close)
	_button(panel, Rect2(114, 13, 34, 27), "−", func() -> void: _map.zoom_by(0.8))
	_button(panel, Rect2(152, 13, 72, 27), "عرض كامل", func() -> void: _map.fit_world())
	_button(panel, Rect2(228, 13, 34, 27), "+", func() -> void: _map.zoom_by(1.25))

	_map = Map.new()
	panel.add_child(_map)
	_map.position = Vector2(13, 55)
	_map.size = Vector2(584, 185)
	_map.place_chosen.connect(_choose_place)

	var picker_panel := _panel(panel, Rect2(13, 249, 184, 68), INSET, BORDER)
	_label(picker_panel, Rect2(8, 5, 168, 17), "المواقع المكتشفة", 11, MUTED)
	_picker = OptionButton.new()
	_picker.position = Vector2(8, 27)
	_picker.size = Vector2(168, 31)
	_picker.alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_picker.text_direction = Control.TEXT_DIRECTION_RTL
	_picker.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_picker.fit_to_longest_item = false
	_style_button(_picker)
	var menu := _picker.get_popup()
	menu.add_theme_stylebox_override("panel", _style(PANEL, BRASS))
	menu.add_theme_stylebox_override("hover", _style(Color("#465235"), BORDER))
	menu.add_theme_font_override("font", _font)
	menu.add_theme_font_size_override("font_size", 12)
	menu.add_theme_color_override("font_color", TEXT)
	picker_panel.add_child(_picker)
	_picker.item_selected.connect(_pick_from_list)

	var detail_panel := _panel(panel, Rect2(205, 249, 392, 68), INSET, BORDER)
	_detail_title = _label(detail_panel, Rect2(10, 4, 372, 23), "", 13, GOLD)
	_detail = _label(detail_panel, Rect2(10, 28, 372, 34), "", 12, TEXT)
	_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail.max_lines_visible = 2
	_detail.vertical_alignment = VERTICAL_ALIGNMENT_TOP

	_map.configure(_regions, _places, _font)
	_apply_discovery()
	close()


func configure(regions: Array, places: Array) -> void:
	_regions = regions
	_places = places
	if is_node_ready():
		_map.configure(_regions, _places, _font)
		_apply_discovery()


func update_player(world_position: Vector2, discovered: Array[StringName]) -> void:
	_player_position = world_position
	if not is_node_ready():
		_discovered = discovered.duplicate()
		return
	_map.show_player(_player_position)
	if _discovered != discovered:
		_discovered = discovered.duplicate()
		_apply_discovery()


func toggle() -> void:
	if is_open():
		close()
	else:
		_overlay.show()
		_map.queue_redraw()


func close() -> void:
	if _overlay != null:
		_picker.get_popup().hide()
		_map.stop_drag()
		_overlay.hide()


func is_open() -> bool:
	return _overlay != null and _overlay.visible


func _apply_discovery() -> void:
	_listed.clear()
	_picker.clear()
	_picker.add_item("اختر موقعًا")
	_picker.set_item_disabled(0, true)
	_picker.get_popup().set_item_text_direction(0, Control.TEXT_DIRECTION_RTL)
	var known: Dictionary[StringName, bool] = {}
	for id: StringName in _discovered:
		known[id] = true
	for place: Dictionary in _places:
		if known.has(place["id"]):
			_listed.append(place)
			_picker.add_item(place["name"])
			_picker.get_popup().set_item_text_direction(-1, Control.TEXT_DIRECTION_RTL)
	_picker.disabled = _listed.is_empty()
	_map.show_known(known)
	_map.show_player(_player_position)
	_choose_place(_selected)


func _pick_from_list(index: int) -> void:
	if index > 0 and index <= _listed.size():
		_choose_place(_listed[index - 1]["id"])


func _choose_place(id: StringName) -> void:
	for index: int in range(_listed.size()):
		var place := _listed[index]
		if place["id"] == id:
			_selected = id
			_picker.select(index + 1)
			_detail_title.text = place["name"]
			_detail.text = place["description"]
			_map.highlight(id)
			return
	_selected = &""
	_picker.select(0)
	_detail_title.text = "معاينة موقع"
	_detail.text = "اختر علامة ذهبية على الخريطة أو اسمًا من القائمة."
	if _listed.is_empty():
		_detail.text = "ستظهر أسماء المواقع هنا عند اكتشافها."
	_map.highlight(&"")


func _panel(parent: Control, bounds: Rect2, fill: Color, border: Color) -> Panel:
	var panel := Panel.new()
	parent.add_child(panel)
	panel.position = bounds.position
	panel.size = bounds.size
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel", _style(fill, border))
	return panel


func _label(parent: Control, bounds: Rect2, title: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	parent.add_child(label)
	label.position = bounds.position
	label.size = bounds.size
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.text_direction = Control.TEXT_DIRECTION_RTL
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_WORD_ELLIPSIS
	label.add_theme_font_override("font", _font)
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.text = title
	return label


func _button(parent: Control, bounds: Rect2, title: String, on_press: Callable) -> Button:
	var button := Button.new()
	parent.add_child(button)
	button.text = title
	button.position = bounds.position
	button.size = bounds.size
	button.text_direction = Control.TEXT_DIRECTION_RTL
	_style_button(button)
	button.pressed.connect(on_press)
	return button


func _style_button(button: BaseButton) -> void:
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.add_theme_font_override("font", _font)
	button.add_theme_font_size_override("font_size", 12)
	button.add_theme_color_override("font_color", GOLD)
	button.add_theme_color_override("font_hover_color", Color("#fff2c7"))
	button.add_theme_stylebox_override("normal", _style(Color("#2a4332"), BORDER))
	button.add_theme_stylebox_override("hover", _style(Color("#465235"), GOLD))
	button.add_theme_stylebox_override("pressed", _style(Color("#39412a"), BRASS))
	button.add_theme_stylebox_override("disabled", _style(INSET, BORDER))


func _style(fill: Color, border: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.anti_aliasing = false
	style.set_border_width_all(1)
	return style
