extends CanvasLayer
## Non-modal owner controls. Gameplay keeps reading its normal input outside the card.

signal settings_changed

const Hud = preload("res://hud.gd")
const SPEEDS := [1, 2, 4, 8]
const LIGHT_HOURS := [-1.0, 12.0, 22.0]
const MIN_ZOOM := 0.7
const MAX_ZOOM := 1.6
const ZOOM_STEP := 0.15
const WIDTH := 270

var speed := 1
var free_stamina := false
var light_mode := 0
var zoom := 1.0

var _card: Panel
var _speed_buttons: Array[Button] = []
var _light_buttons: Array[Button] = []
var _stamina_button: Button
var _zoom_label: Label
var _zoom_out: Button
var _zoom_in: Button
var _reset_button: Button
var _tower: Node
var _tower_access: Button
var _tower_controls: Control
var _tower_choice: OptionButton


func _ready() -> void:
	layer = 39
	var skin: Hud = get_parent().hud
	var root := Control.new()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_card = skin._panel(root, Rect2(0, 0, WIDTH, 176), Hud.PANEL, Hud.EDGE)
	_card.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_card.offset_left = -WIDTH - 12
	_card.offset_right = -12
	_card.offset_top = 36
	_card.offset_bottom = 212
	_card.mouse_filter = Control.MOUSE_FILTER_STOP
	_card.layout_direction = Control.LAYOUT_DIRECTION_LTR

	skin._label(_card, Rect2(102, 6, 158, 22), "وضع اختبار المطوّر", 14, Hud.GOLD)
	skin._button(_card, Rect2(8, 6, 92, 22), "إغلاق · F10", toggle)
	skin._label(_card, Rect2(209, 34, 51, 23), "الحركة", 12, Hud.MUTED)
	for index in SPEEDS.size():
		var value: int = SPEEDS[index]
		_speed_buttons.append(skin._button(_card, Rect2(8 + 50 * index, 34, 47, 23),
			"×%d" % value, _set_speed.bind(value)))
	_stamina_button = skin._button(_card, Rect2(8, 61, 252, 23), "", _toggle_stamina)
	var light_labels := ["الدورة الطبيعية", "النهار", "الليل"]
	for index in light_labels.size():
		_light_buttons.append(skin._button(_card, Rect2(8 + 85 * index, 88, 82, 23),
			light_labels[index], _set_light.bind(index)))
	_zoom_out = skin._button(_card, Rect2(8, 115, 49, 23), "تصغير", _adjust_zoom.bind(-ZOOM_STEP))
	_zoom_in = skin._button(_card, Rect2(61, 115, 49, 23), "تكبير", _adjust_zoom.bind(ZOOM_STEP))
	skin._button(_card, Rect2(114, 115, 63, 23), "افتراضي", _reset_zoom)
	_zoom_label = skin._label(_card, Rect2(182, 115, 78, 23), "", 12, Hud.MUTED)
	_reset_button = skin._button(_card, Rect2(8, 144, 252, 24), "استعادة إعدادات اللعب الطبيعية", reset)
	_refresh()
	close()


func is_open() -> bool:
	return _card.visible


func toggle() -> void:
	_card.visible = not _card.visible
	if _card.visible and _tower != null:
		_refresh_tower()


func configure_tower(tower: Node) -> void:
	if not tower.available():
		return
	_tower = tower
	var skin: Hud = get_parent().hud
	_tower_access = skin._button(_card, Rect2(8, 174, 252, 24),
		"الذهاب إلى بوابة البرج", tower.quick_access)
	_tower_controls = Control.new()
	_tower_controls.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.add_child(_tower_controls)
	skin._label(_tower_controls, Rect2(112, 174, 148, 24), "سلاح التجربة", 12, Hud.MUTED)
	var weapon_names := ["السيف", "الرمح", "المطرقة"]
	var weapons: Array[StringName] = [&"sword", &"spear", &"axe"]
	for index in weapons.size():
		skin._button(_tower_controls, Rect2(8 + index * 84, 198, 82, 23),
			weapon_names[index], tower.equip_weapon.bind(weapons[index]))
	_tower_choice = OptionButton.new()
	_tower_choice.position = Vector2(108, 226)
	_tower_choice.size = Vector2(152, 24)
	_tower_choice.focus_mode = Control.FOCUS_NONE
	_tower_choice.add_theme_font_size_override("font_size", 12)
	for title in ["وحش سريع", "محارب", "وحش ثقيل", "الحارس"]:
		_tower_choice.add_item(title)
	_tower_controls.add_child(_tower_choice)
	skin._button(_tower_controls, Rect2(8, 226, 96, 24), "استدعاء", _spawn_selected)
	skin._button(_tower_controls, Rect2(8, 256, 252, 24),
		"إعادة المواجهة الحالية", tower.reset_encounter)
	_refresh_tower()


func _refresh_tower() -> void:
	var inside: bool = _tower.active()
	layer = 51 if inside else 39
	_tower_access.visible = not inside
	_tower_controls.visible = inside
	_card.offset_bottom = 324 if inside else 241


func _spawn_selected() -> void:
	var roles: Array[StringName] = [&"fast", &"warrior", &"heavy", &"boss"]
	_tower.spawn_enemy(roles[_tower_choice.selected])


func close() -> void:
	_card.hide()


func lighting_hours(natural_hours: float) -> float:
	return natural_hours if light_mode == 0 else LIGHT_HOURS[light_mode]


func reset() -> void:
	speed = 1
	free_stamina = false
	light_mode = 0
	zoom = 1.0
	_publish()


func _set_speed(value: int) -> void:
	speed = value
	_publish()


func _toggle_stamina() -> void:
	free_stamina = not free_stamina
	_publish()


func _set_light(value: int) -> void:
	light_mode = value
	_publish()


func _adjust_zoom(amount: float) -> void:
	zoom = clampf(zoom + amount, MIN_ZOOM, MAX_ZOOM)
	_publish()


func _reset_zoom() -> void:
	zoom = 1.0
	_publish()


func _publish() -> void:
	_refresh()
	settings_changed.emit()


func _refresh() -> void:
	for index in _speed_buttons.size():
		_speed_buttons[index].disabled = speed == SPEEDS[index]
	for index in _light_buttons.size():
		_light_buttons[index].disabled = light_mode == index
	_stamina_button.text = "التحمّل: بلا استهلاك" if free_stamina else "التحمّل: استهلاك طبيعي"
	_zoom_label.text = "الكاميرا %d%%" % roundi(zoom * 100.0)
	_zoom_out.disabled = is_equal_approx(zoom, MIN_ZOOM)
	_zoom_in.disabled = is_equal_approx(zoom, MAX_ZOOM)
