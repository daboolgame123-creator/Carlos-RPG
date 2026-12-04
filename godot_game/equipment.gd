extends CanvasLayer

signal changed

const Combat = preload("res://combat.gd")
const Weapons = preload("res://weapons.gd")
const ICONS := {
	&"sword": preload("res://assets/equipment/sword.png"),
	&"axe": preload("res://assets/equipment/axe.png"),
	&"bow": preload("res://assets/equipment/bow.png"),
}
const PANEL := Color("#172d24")
const INSET := Color("#0c1f18")
const EDGE := Color("#748366")
const BRASS := Color("#b9a46a")
const GOLD := Color("#f0d998")
const TEXT := Color("#e6e9d1")
const MUTED := Color("#bdc9af")

var _combat: Combat
var _trade
var _economy
var _font := SystemFont.new()
var _overlay: ColorRect
var _bag: Label
var _summary: Label
var _feedback: Label
var _heal: Button
var _bread: Button
var _equip_buttons: Dictionary[StringName, Button] = {}
var _damage_labels: Dictionary[StringName, Label] = {}


func _ready() -> void:
	layer = 20
	_font.font_names = PackedStringArray(["Tahoma", "Noto Sans Arabic", "Segoe UI", "DejaVu Sans"])
	_overlay = ColorRect.new()
	_overlay.color = Color("#07100c66")
	_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_overlay.layout_direction = Control.LAYOUT_DIRECTION_LTR
	add_child(_overlay)
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.hide()

	var panel := _panel(_overlay, Rect2(108, 62, 424, 236), PANEL, BRASS)
	_label(panel, Rect2(180, 5, 232, 24), "العتاد والحقيبة", 15, GOLD)
	_summary = _label(panel, Rect2(12, 31, 400, 18), "", 11, MUTED)
	_button(panel, Rect2(10, 8, 84, 22), "إغلاق · Esc", close)

	for index in Weapons.IDS.size():
		var id := Weapons.IDS[index]
		var profile: Dictionary = Weapons.DATA[id]
		var card := _panel(panel, Rect2(286 - index * 138, 53, 128, 92), INSET, EDGE)
		_icon(card, Rect2(6, 6, 26, 26), ICONS[id])
		_label(card, Rect2(36, 4, 85, 22), profile.title, 14, GOLD)
		_label(card, Rect2(6, 31, 116, 17), profile.style, 10, TEXT)
		_damage_labels[id] = _label(card, Rect2(6, 49, 116, 15), "ضرر %d" % profile.damage, 10, MUTED)
		_equip_buttons[id] = _button(card, Rect2(6, 67, 116, 21), "",
			func() -> void: _equip(id))

	var bag := _panel(panel, Rect2(10, 152, 404, 75), INSET, EDGE)
	_label(bag, Rect2(250, 4, 146, 20), "الموارد", 13, GOLD)
	_bag = _label(bag, Rect2(8, 27, 388, 28), "", 12, TEXT)
	_bag.add_theme_font_size_override("font_size", 11)
	_heal = _button(bag, Rect2(8, 6, 100, 21), "استخدم الهلام", _consume)
	_bread = _button(bag, Rect2(116, 6, 105, 21), "تناول خبزًا", _consume_bread)
	_feedback = _label(bag, Rect2(8, 56, 388, 15), "", 11, MUTED)
	refresh()


func configure(combat: Combat, trade: RefCounted, economy = null) -> void:
	_combat = combat
	_trade = trade
	_economy = economy
	if is_node_ready():
		refresh()


func toggle() -> void:
	if is_open():
		close()
	else:
		_feedback.text = "الهلام يعيد نقطتي صحة."
		refresh()
		_overlay.show()


func close() -> void:
	_overlay.hide()


func is_open() -> bool:
	return _overlay != null and _overlay.visible


func refresh() -> void:
	if _combat == null or _trade == null or _bag == null:
		return
	var inventory: Dictionary = _trade.player
	_bag.text = "نحاس %d · خام %d · قمح %d · خشب %d\nهلام %d · جلد %d · خبز %d · أدوات %d" % [
		inventory[&"copper"], inventory[&"iron_ore"], inventory[&"grain"], inventory[&"wood"],
		inventory[&"gel"], inventory[&"hide"], inventory.get(&"bread", 0), inventory.get(&"tools", 0)]
	_summary.text = "السلاح المجهّز: %s   ·   الصحة %d/%d" % [
		Weapons.DATA[_combat.weapon_id].title, _combat.player.hp, _combat.player.max_hp]
	for index in Weapons.IDS.size():
		var id := Weapons.IDS[index]
		var button: Button = _equip_buttons[id]
		_damage_labels[id].text = "ضرر %d" % _combat.weapon_profile(id).damage
		button.disabled = id == _combat.weapon_id
		button.text = "مجهّز" if button.disabled else "جهّز · %d" % (index + 1)
	_heal.disabled = inventory[&"gel"] == 0 or _combat.player.hp in [0, _combat.player.max_hp]
	_bread.disabled = inventory.get(&"bread", 0) < 1 or _economy == null or _economy.player_hunger <= 0.0
	if _economy != null:
		_summary.text += "   ·   الجوع %.0f/100" % _economy.player_hunger


func _equip(id: StringName) -> void:
	if _combat.equip(id):
		_feedback.text = "جهّزت %s." % Weapons.DATA[id].title
		refresh()
		changed.emit()
	else:
		_feedback.text = "انتظر انتهاء حركة السلاح."


func _consume() -> void:
	if _trade.use_gel(_combat.player):
		_feedback.text = "استخدمت هلامًا واستعدت من صحتك."
		refresh()
		changed.emit()

func _consume_bread() -> void:
	if _economy != null and _economy.eat_player_bread():
		_feedback.text = "تناولت رغيفًا من حقيبتك وخفّ جوعك."
		refresh()
		changed.emit()


func _panel(parent: Control, bounds: Rect2, fill: Color, border: Color) -> Panel:
	var panel := Panel.new()
	parent.add_child(panel)
	panel.position = bounds.position
	panel.size = bounds.size
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel", _style(fill, border))
	return panel


func _label(parent: Control, bounds: Rect2, value: String, size_px: int, color: Color) -> Label:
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
	label.add_theme_font_size_override("font_size", size_px)
	label.add_theme_color_override("font_color", color)
	label.text = value
	return label


func _icon(parent: Control, bounds: Rect2, texture: Texture2D) -> void:
	var sprite := TextureRect.new()
	parent.add_child(sprite)
	sprite.position = bounds.position
	sprite.size = bounds.size
	sprite.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	sprite.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	sprite.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sprite.texture = texture


func _button(parent: Control, bounds: Rect2, value: String, action: Callable) -> Button:
	var button := Button.new()
	parent.add_child(button)
	button.position = bounds.position
	button.size = bounds.size
	button.text = value
	button.text_direction = Control.TEXT_DIRECTION_RTL
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.add_theme_font_override("font", _font)
	button.add_theme_font_size_override("font_size", 12)
	button.add_theme_color_override("font_color", GOLD)
	button.add_theme_color_override("font_disabled_color", MUTED)
	button.add_theme_stylebox_override("normal", _style(Color("#2a4332"), EDGE))
	button.add_theme_stylebox_override("hover", _style(Color("#465235"), GOLD))
	button.add_theme_stylebox_override("pressed", _style(Color("#39412a"), BRASS))
	button.add_theme_stylebox_override("disabled", _style(INSET, EDGE))
	button.pressed.connect(action)
	return button


func _style(fill: Color, border: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(1)
	style.anti_aliasing = false
	return style
