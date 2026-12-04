extends CanvasLayer

signal market_action(action: StringName)
signal resource_requested(resource: StringName)
signal atlas_requested
signal equipment_requested
signal news_requested
signal session_requested
signal guild_requested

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
const SHOP := preload("res://assets/hud/shop.png")
const MARKET_RESOURCES := {&"iron_ore": "خام", &"grain": "قمح", &"wood": "خشب", &"gel": "هلام", &"hide": "جلود", &"bread": "خبز", &"tools": "أدوات"}
const MARKET_ICONS := {
	&"iron_ore": ORE,
	&"grain": preload("res://assets/hud/wheat.png"),
	&"wood": preload("res://assets/hud/wood.png"),
	&"gel": preload("res://assets/hud/gel.png"),
	&"hide": preload("res://assets/hud/hide.png"),
	&"bread": preload("res://assets/hud/bread.svg"),
	&"tools": preload("res://assets/hud/tools.svg"),
}

var _font := SystemFont.new()
var _root: Control
var _place: Label
var _clock: Label
var _health: ProgressBar
var _health_number: Label
var _balance: Label
var _goods: Label
var _weapon: Label
var _copper := 0
var _ore := 0
var _hint_card: Panel
var _hint: Label
var _toast_card: Panel
var _toast: Label
var _toast_timer: Timer
var _market: ColorRect
var _market_title: Label
var _market_item: Label
var _merchant_title: Label
var _item_icon: TextureRect
var _merchant_stock: Label
var _resource_buttons: Dictionary[StringName, Button] = {}
var _item_name := "خام"
var _buyer_name := "عادل"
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
	_copper = copper
	_ore = ore
	_update_balance()


func show_goods(summary: String) -> void:
	_goods.text = summary
	_update_balance()


func _update_balance() -> void:
	_balance.text = "نحاس %d   ·   خام %d" % [_copper, _ore] if _goods.text.is_empty() else "نحاس %d" % _copper


func show_weapon(title: String) -> void:
	_weapon.text = title + "  ·  1 / 2 / 3"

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


func configure_market(title: String, item_name: String, merchant_name: String, buyer_name: String,
	item_icon: Texture2D, resource: StringName = &"iron_ore"
) -> void:
	_market_title.text = title
	_market_item.text = item_name
	_merchant_title.text = "مخزون %s" % merchant_name
	_item_icon.texture = item_icon if item_icon != null else MARKET_ICONS[resource]
	_item_name = item_name
	_buyer_name = buyer_name
	for id: StringName in _resource_buttons:
		_resource_buttons[id].set_pressed_no_signal(id == resource)


func show_market(
	merchant_ore: int, copper: int, ore: int, has_offer: bool,
	buyer_copper: int, buy_price: int, offer_price: int
) -> void:
	_merchant_stock.text = str(merchant_ore)
	_player_stock.text = "%d وحدة  ·  %d نحاس" % [ore, copper]
	_buyer_status.text = "رصيد %s  ·  %d نحاس" % [_buyer_name, buyer_copper]
	if has_offer:
		if buyer_copper >= offer_price:
			_buyer_status.text = "انتظر وصول %s إلى السوق." % _buyer_name
		else:
			_buyer_status.text = "%s لا يملك ثمن العرض. يمكنك إلغاؤه." % _buyer_name
	_offer_status.text = "العرض يحجز وحدة من «%s»." % _item_name if has_offer else "لا يوجد عرض لهذه السلعة."
	_buy_button.text = "اشترِ بـ %d نحاس" % buy_price
	_list_button.text = "اعرض بـ %d نحاس" % offer_price
	_buy_button.disabled = merchant_ore < 1 or copper < buy_price
	_list_button.disabled = ore < 1 or has_offer
	_cancel_button.disabled = not has_offer


func show_performance(report: String) -> void:
	_performance.text = report
	_performance_card.visible = not report.is_empty()


func _build_status() -> void:
	var location := _panel(_root, Rect2(12, 12, 194, 53))
	_rect(location, Rect2(185, 8, 2, 35), BRASS)
	_place = _label(location, Rect2(9, 5, 168, 24), "", 16, GOLD)
	_clock = _label(location, Rect2(9, 29, 168, 16), "", 11, MUTED)

	var player := _panel(_root, Rect2(393, 12, 235, 83))
	var portrait := _panel(player, Rect2(185, 8, 40, 51), INSET, BRASS, false)
	_icon(portrait, Rect2(2, 7, 36, 36), AVATAR)
	_label(player, Rect2(116, 4, 61, 22), "كارلوس", 15, GOLD)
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
	_health.size = Vector2(166, 7)
	_balance = _label(player, Rect2(12, 41, 165, 17), "", 11, TEXT)
	_rect(player, Rect2(11, 61, 214, 1), Color("#3c5240"))
	_icon(player, Rect2(12, 63, 16, 16), ORE)
	_goods = _label(player, Rect2(32, 62, 193, 18), "", 11, TEXT)

	_performance_card = _panel(_root, Rect2(12, 72, 232, 42))
	_performance = _label(
		_performance_card, Rect2(8, 6, 216, 30), "", 11, TEXT, HORIZONTAL_ALIGNMENT_LEFT
	)
	_performance.text_direction = Control.TEXT_DIRECTION_AUTO
	_performance.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_performance_card.hide()


func _build_controls() -> void:
	var dock := _panel(_root, Rect2(60, 314, 520, 34))
	_key(dock, 11, 76, "WASD / ↑↓←→", "مشي")
	_key(dock, 131, 41, "Shift", "جري")
	_key(dock, 212, 19, "E", "تفاعل")
	_key(dock, 278, 42, "Space", "ضربة")
	_key(dock, 365, 25, "F3", "أداء")
	_button(dock, Rect2(429, 5, 82, 24), "أطلس  ·  M",
		func() -> void: atlas_requested.emit())

	_button(_root, Rect2(524, 274, 104, 29), "حقيبة  ·  I", func() -> void: equipment_requested.emit())
	var weapon_panel := _panel(_root, Rect2(12, 120, 185, 45), INK, EDGE)
	_weapon = _label(weapon_panel, Rect2(8, 2, 169, 20), "", 12, GOLD)
	_label(weapon_panel, Rect2(8, 22, 169, 18), "زر أيسر أو Space للهجوم", 10, MUTED)
	_button(_root, Rect2(12, 174, 119, 26), "أخبار السوق · N", func() -> void: news_requested.emit())
	_button(_root, Rect2(12, 207, 119, 26), "حفظ وقائمة · Esc", func() -> void: session_requested.emit())
	_button(_root, Rect2(12, 240, 119, 26), "النقابة · G", func() -> void: guild_requested.emit())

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

	var panel := _panel(_market, Rect2(146, 43, 348, 235), PANEL, BRASS)
	var portrait := _panel(panel, Rect2(288, 10, 46, 46), INSET, BRASS, false)
	_icon(portrait, Rect2(7, 7, 32, 32), SHOP)
	_market_title = _label(panel, Rect2(100, 8, 177, 27), "سوق سلمى", 16, GOLD)
	_market_item = _label(panel, Rect2(100, 33, 177, 19), "خام الحديد", 12, MUTED)
	_button(panel, Rect2(12, 11, 77, 28), "إغلاق · Esc",
		func() -> void: market_action.emit(&"close"))
	_rect(panel, Rect2(12, 61, 324, 1), EDGE)
	var column := 290
	var group := ButtonGroup.new()
	for resource: StringName in MARKET_RESOURCES:
		var tab := _button(panel, Rect2(column, 66, 45, 22), MARKET_RESOURCES[resource],
			func() -> void: resource_requested.emit(resource))
		tab.toggle_mode = true
		tab.button_group = group
		tab.set_pressed_no_signal(resource == &"iron_ore")
		_resource_buttons[resource] = tab
		column -= 46

	var dealer := _panel(panel, Rect2(179, 94, 157, 49), INSET, EDGE, false)
	_item_icon = _icon(dealer, Rect2(9, 8, 32, 32), ORE)
	_merchant_title = _label(dealer, Rect2(46, 5, 100, 17), "مخزون سلمى", 11, MUTED)
	_merchant_stock = _label(dealer, Rect2(46, 24, 100, 18), "", 13, TEXT)
	var bag := _panel(panel, Rect2(12, 94, 159, 49), INSET, EDGE, false)
	_label(bag, Rect2(8, 5, 142, 17), "حقيبتك", 11, MUTED)
	_player_stock = _label(bag, Rect2(8, 24, 142, 18), "", 13, TEXT)

	_offer_status = _label(panel, Rect2(12, 147, 323, 23), "", 12, GOLD)
	_buyer_status = _label(panel, Rect2(12, 169, 323, 17), "", 11, MUTED)
	_cancel_button = _button(panel, Rect2(12, 196, 100, 27), "ألغِ العرض",
		func() -> void: market_action.emit(&"cancel"))
	_list_button = _button(panel, Rect2(120, 196, 105, 27), "",
		func() -> void: market_action.emit(&"list"))
	_buy_button = _button(panel, Rect2(233, 196, 103, 27), "",
		func() -> void: market_action.emit(&"buy"))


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


func _button(parent: Control, bounds: Rect2, title: String, on_press: Callable) -> Button:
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
	button.pressed.connect(on_press)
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


func _icon(parent: Control, bounds: Rect2, texture: Texture2D) -> TextureRect:
	var icon := TextureRect.new()
	parent.add_child(icon)
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.texture = texture
	icon.position = bounds.position
	icon.size = bounds.size
	return icon
