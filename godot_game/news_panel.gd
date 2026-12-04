extends CanvasLayer

const Hud = preload("res://hud.gd")
var _overlay: ColorRect
var _title: Label
var _prices: Label
var _records: VBoxContainer
var _skin: Hud

func _ready() -> void:
	layer = 19
	_skin = get_parent().hud
	_overlay = ColorRect.new()
	_overlay.color = Color("#07100cb9")
	_overlay.layout_direction = Control.LAYOUT_DIRECTION_LTR
	_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_overlay)
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.hide()
	var panel := _skin._panel(_overlay, Rect2(72, 28, 496, 283), Hud.PANEL, Hud.BRASS)
	_title = _skin._label(panel, Rect2(122, 10, 358, 28), "", 18, Hud.GOLD)
	_skin._button(panel, Rect2(13, 12, 95, 26), "إغلاق · Esc", close)
	_prices = _skin._label(panel, Rect2(16, 44, 464, 42), "", 11, Hud.MUTED)
	_prices.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_skin._rect(panel, Rect2(16, 91, 464, 1), Hud.EDGE)
	var scroll := ScrollContainer.new()
	panel.add_child(scroll)
	scroll.position = Vector2(16, 98)
	scroll.size = Vector2(464, 166)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_records = VBoxContainer.new()
	_records.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_records.add_theme_constant_override("separation", 8)
	scroll.add_child(_records)

func open_board(title: String, rows: Array, prices: String) -> void:
	_title.text = "أخبار %s" % title
	_prices.text = prices
	for row in _records.get_children():
		_records.remove_child(row)
		row.queue_free()
	if rows.is_empty():
		_add_row("لا معاملات منشورة في هذا السوق بعد.")
	for row in rows:
		var hour: float = row.hour
		var minute := floori(fposmod(hour, 24.0) * 60.0)
		@warning_ignore("integer_division")
		var stamp := "يوم %d · %02d:%02d" % [floori(hour / 24.0) + 1, minute / 60, minute % 60]
		_add_row("%s  —  %s" % [stamp, row.message])
	_overlay.show()

func _add_row(message: String) -> void:
	var label := Label.new()
	_records.add_child(label)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.custom_minimum_size = Vector2(438, 26)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.text_direction = Control.TEXT_DIRECTION_RTL
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	label.add_theme_font_override("font", _skin._font)
	label.add_theme_font_size_override("font_size", 12)
	label.add_theme_color_override("font_color", Hud.TEXT)
	label.text = message

func is_open() -> bool:
	return _overlay != null and _overlay.visible

func close() -> void:
	_overlay.hide()
