extends CanvasLayer

signal market_action(action: StringName)

const INK := Color("#132720f5")
const PANEL := Color("#172d24")
const INSET := Color("#0c1f18")
const EDGE := Color("#748366")
const BRASS := Color("#b9a46a")
const GOLD := Color("#f0d998")
const TEXT := Color("#e6e9d1")
const MUTED := Color("#bdc9af")
const ORE := preload("res://assets/hud/iron.png")
const AVATAR := preload("res://assets/hud/avatar.png")
const SALMA := preload("res://assets/hud/salma.png")

var _font := SystemFont.new()
var _root: Control
var _place: Label
var _clock: Label
var _health: ProgressBar
var _health_number: Label
var _balance: Label
var _hint_card: Panel
var _hint: Label
var _toast_card: Panel
var _toast: Label
var _toast_timer: Timer
var _market: ColorRect
var _merchant_stock: Label
var _player_stock: Label
var _buyer_status: Label
var _offer_status: Label
var _buy_button: Button
var _list_button: Button
var _cancel_button: Button
var _performance_card: Panel
var _performance: Label


func _ready() -> void:
	layer = 10
	_font.font_names = PackedStringArray(["Tahoma", "Noto Sans Arabic", "Segoe UI", "DejaVu Sans"])
	_root = Control.new()
	add_child(_root)
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.layout_direction = Control.LAYOUT_DIRECTION_LTR
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

	_build_status()
	_build_controls()
	_build_market()
	_build_toast()


func show_status(hp: int, max_hp: int, copper: int, ore: int) -> void:
	_health.max_value = max_hp
	_health.value = hp
	_health_number.text = "%d / %d" % [hp, max_hp]
	_balance.text = "نحاس %d   ·   خام %d" % [copper, ore]


func show_place(place: String, day: int, time: String) -> void:
	_place.text = place
	_clock.text = "اليوم %d   ·   %s" % [day, time]


func set_hint(message: String) -> void:
	_hint.text = message
	_hint_card.visible = not _market.visible and not message.is_empty()


func notify(message: String) -> void:
	_toast.text = message
	_toast_card.show()
	_toast_timer.start()


func is_market_open() -> bool:
	return _market.visible


func open_market() -> void:
	_hint_card.hide()
	_market.show()
	_toast_card.position.y = 284


func close_market() -> void:
	_market.hide()
	_toast_card.position.y = 88
	_hint_card.visible = not _hint.text.is_empty()


func show_market(
	merchant_ore: int, copper: int, ore: int, has_offer: bool,
	buyer_copper: int, buy_price: int, offer_price: int
) -> void:
	_merchant_stock.text = "%d خام" % merchant_ore
	_player_stock.text = "%d خام  ·  %d نحاس" % [ore, copper]
	_buyer_status.text = "رصيد عادل  ·  %d نحاس" % buyer_copper
	if has_offer:
		_buyer_status.text = "انتظر وصول عادل إلى السوق." if buyer_copper >= offer_price else "رصيد عادل دون ثمن العرض. يمكنك إلغاؤه."
	_offer_status.text = "قطعة خام محجوزة للعرض." if has_offer else "لا يوجد عرض بيع نشط."
	_buy_button.text = "اشترِ بـ %d نحاس" % buy_price
	_list_button.text = "اعرض بـ %d نحاس" % offer_price
	_buy_button.disabled = merchant_ore < 1 or copper < buy_price
	_list_button.disabled = ore < 1 or has_offer
	_cancel_button.disabled = not has_offer


func show_performance(report: String) -> void:
	_performance.text = report
	_performance_card.visible = not report.is_empty()


func _build_status() -> void:
	var location := _panel(_root, Rect2(12, 12, 158, 53))
	_rect(location, Rect2(149, 8, 2, 35), BRASS)
	_place = _label(location, Rect2(9, 5, 132, 24), "", 16, GOLD)
	_clock = _label(location, Rect2(9, 29, 132, 16), "", 11, MUTED)

	var player := _panel(_root, Rect2(423, 12, 205, 68))
	var portrait := _panel(player, Rect2(155, 8, 40, 51), INSET, BRASS, false)
	_icon(portrait, Rect2(2, 7, 36, 36), AVATAR)
	_label(player, Rect2(86, 4, 61, 22), "كارلوس", 15, GOLD)
	_health_number = _label(player, Rect2(10, 8, 74, 16), "", 11, MUTED, HORIZONTAL_ALIGNMENT_LEFT)
	_health_number.text_direction = Control.TEXT_DIRECTION_LTR

	_health = ProgressBar.new()
	player.add_child(_health)
	_health.show_percentage = false
	_health.fill_mode = ProgressBar.FILL_END_TO_BEGIN
	_health.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_health.add_theme_stylebox_override("background", _style(INSET, Color("#3f513d"), false))
	_health.add_theme_stylebox_override("fill", _style(Color("#be765b"), Color("#dfa780"), false))
	_health.position = Vector2(11, 29)
	_health.size = Vector2(136, 7)
	_balance = _label(player, Rect2(34, 42, 113, 17), "", 11, TEXT)
	_icon(player, Rect2(12, 42, 16, 16), ORE)

	_performance_card = _panel(_root, Rect2(12, 72, 232, 42))
	_performance = _label(
		_performance_card, Rect2(8, 6, 216, 30), "", 11, TEXT, HORIZONTAL_ALIGNMENT_LEFT
	)
	_performance.text_direction = Control.TEXT_DIRECTION_AUTO
	_performance.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_performance_card.hide()


func _build_controls() -> void:
	var dock := _panel(_root, Rect2(96, 314, 448, 34))
	_key(dock, 11, 76, "WASD / ↑↓←→", "مشي")
	_key(dock, 131, 41, "Shift", "جري")
	_key(dock, 212, 19, "E", "تفاعل")
	_key(dock, 278, 42, "Space", "ضربة")
	_key(dock, 365, 25, "F3", "أداء")

	_hint_card = _panel(_root, Rect2(125, 274, 390, 29), INK, BRASS)
	_hint = _label(
		_hint_card, Rect2(8, 2, 374, 24), "", 13, GOLD, HORIZONTAL_ALIGNMENT_CENTER
	)
	_hint_card.hide()


func _build_market() -> void:
	_market = ColorRect.new()
	_market.color = Color("#07100c99")
	_market.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.add_child(_market)
	_market.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_market.hide()

	var panel := _panel(_market, Rect2(146, 68, 348, 210), PANEL, BRASS)
	var portrait := _panel(panel, Rect2(288, 10, 46, 46), INSET, BRASS, false)
	_icon(portrait, Rect2(7, 7, 32, 32), SALMA)
	_label(panel, Rect2(108, 8, 169, 27), "سوق سلمى", 18, GOLD)
	_label(panel, Rect2(108, 33, 169, 19), "خام الحديد", 12, MUTED)
	_button(panel, Rect2(12, 11, 77, 28), "إغلاق · Esc", &"close")
	_rect(panel, Rect2(12, 61, 324, 1), EDGE)

	var dealer := _panel(panel, Rect2(179, 69, 157, 49), INSET, EDGE, false)
	_icon(dealer, Rect2(9, 8, 32, 32), ORE)
	_label(dealer, Rect2(46, 5, 100, 17), "مخزون سلمى", 11, MUTED)
	_merchant_stock = _label(dealer, Rect2(46, 24, 100, 18), "", 13, TEXT)
	var bag := _panel(panel, Rect2(12, 69, 159, 49), INSET, EDGE, false)
	_label(bag, Rect2(8, 5, 142, 17), "حقيبتك", 11, MUTED)
	_player_stock = _label(bag, Rect2(8, 24, 142, 18), "", 13, TEXT)

	_offer_status = _label(panel, Rect2(12, 122, 323, 23), "", 12, GOLD)
	_buyer_status = _label(panel, Rect2(12, 144, 323, 17), "", 11, MUTED)
	_cancel_button = _button(panel, Rect2(12, 171, 100, 27), "ألغِ العرض", &"cancel")
	_list_button = _button(panel, Rect2(120, 171, 105, 27), "", &"list")
	_buy_button = _button(panel, Rect2(233, 171, 103, 27), "", &"buy")


func _build_toast() -> void:
	_toast_card = _panel(_root, Rect2(134, 88, 372, 26), INK, BRASS)
	_toast = _label(
		_toast_card, Rect2(8, 1, 356, 24), "", 13, GOLD, HORIZONTAL_ALIGNMENT_CENTER
	)
	_toast_card.hide()
	_toast_timer = Timer.new()
	_toast_timer.one_shot = true
	_toast_timer.wait_time = 3.2
	_toast_timer.timeout.connect(_toast_card.hide)
	add_child(_toast_timer)


func _key(parent: Control, x: int, key_width: int, key: String, verb: String) -> void:
	var cap := _panel(parent, Rect2(x, 7, key_width, 20), Color("#314638"), EDGE, false)
	var symbol := _label(
		cap, Rect2(0, 0, key_width, 19), key, 11, GOLD, HORIZONTAL_ALIGNMENT_CENTER
	)
	symbol.text_direction = Control.TEXT_DIRECTION_LTR
	_label(
		parent, Rect2(x + key_width + 4, 5, 38, 23), verb, 11, MUTED, HORIZONTAL_ALIGNMENT_LEFT
	)


func _button(parent: Control, bounds: Rect2, title: String, action: StringName) -> Button:
	var button := Button.new()
	parent.add_child(button)
	button.position = bounds.position
	button.size = bounds.size
	button.text = title
	button.text_direction = Control.TEXT_DIRECTION_RTL
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.add_theme_font_override("font", _font)
	button.add_theme_font_size_override("font_size", 12)
	button.add_theme_color_override("font_color", GOLD)
	button.add_theme_color_override("font_hover_color", Color("#fff2c7"))
	button.add_theme_color_override("font_pressed_color", Color("#fff2c7"))
	button.add_theme_color_override("font_disabled_color", Color("#879182"))
	button.add_theme_stylebox_override("normal", _style(Color("#2a4332"), EDGE, false))
	button.add_theme_stylebox_override("hover", _style(Color("#465235"), GOLD, false))
	button.add_theme_stylebox_override("pressed", _style(Color("#39412a"), BRASS, false))
	button.add_theme_stylebox_override("disabled", _style(INSET, Color("#405143"), false))
	button.pressed.connect(func() -> void: market_action.emit(action))
	return button


func _panel(
	parent: Control, bounds: Rect2, fill: Color = INK, border: Color = EDGE, raised: bool = true
) -> Panel:
	var panel := Panel.new()
	parent.add_child(panel)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.position = bounds.position
	panel.size = bounds.size
	panel.add_theme_stylebox_override("panel", _style(fill, border, raised))
	if raised:
		_rect(panel, Rect2(2, 2, bounds.size.x - 4, 1), Color("#3c5240"))
	return panel


func _style(fill: Color, border: Color, raised: bool) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(1)
	style.anti_aliasing = false
	if raised:
		style.shadow_size = 2
		style.shadow_offset = Vector2(0, 2)
		style.shadow_color = Color("#081410ce")
	return style


func _rect(parent: Control, bounds: Rect2, fill: Color) -> void:
	var rectangle := ColorRect.new()
	parent.add_child(rectangle)
	rectangle.position = bounds.position
	rectangle.size = bounds.size
	rectangle.color = fill
	rectangle.mouse_filter = Control.MOUSE_FILTER_IGNORE


func _label(
	parent: Control, bounds: Rect2, value: String, font_size: int, tint: Color,
	alignment: HorizontalAlignment = HORIZONTAL_ALIGNMENT_RIGHT
) -> Label:
	var label := Label.new()
	parent.add_child(label)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.text_direction = Control.TEXT_DIRECTION_RTL
	label.horizontal_alignment = alignment
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.add_theme_font_override("font", _font)
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", tint)
	label.text = value
	label.position = bounds.position
	label.size = bounds.size
	return label


func _icon(parent: Control, bounds: Rect2, texture: Texture2D) -> void:
	var icon := TextureRect.new()
	parent.add_child(icon)
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.texture = texture
	icon.position = bounds.position
	icon.size = bounds.size
