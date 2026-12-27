extends CanvasLayer

const Map = preload("res://atlas_canvas.gd")
const Cave = preload("res://cave_interior.gd")
const Appearance = preload("res://interface_appearance.gd")
var appearance := Appearance.new()
var world_title := ""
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
var _picker: ItemList
var _detail_title: Label
var _detail: Label
var _heading: Label
var _journal: Array=[]
var _journal_index:=-1
var _journal_button: Button
const JOURNAL_TITLES:=["المهام","الشائعات","المعلومات","الاكتشافات"]


func _ready() -> void:
	layer = 20
	_font.font_names = PackedStringArray(["Tahoma", "Noto Sans Arabic", "Segoe UI", "DejaVu Sans"])
	_overlay = ColorRect.new()
	_overlay.color = appearance.overlay(Color("#07100c66"))
	_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_overlay.layout_direction = Control.LAYOUT_DIRECTION_LTR
	add_child(_overlay)
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var panel := _panel(_overlay, Rect2(48, 41, 544, 278), PANEL, BRASS)
	_heading = _label(panel, Rect2(330, 4, 202, 23), "أطلس الطريق", 15, GOLD)
	_label(panel, Rect2(330, 27, 202, 14), "المواقع المكتشفة", 10, MUTED)
	_button(panel, Rect2(10, 9, 82, 24), "إغلاق · Esc", close)
	_button(panel, Rect2(102, 9, 32, 24), "−", func() -> void: _map.zoom_by(0.8))
	_button(panel, Rect2(138, 9, 72, 24), "عرض كامل", func() -> void: _map.fit_world())
	_button(panel, Rect2(214, 9, 32, 24), "+", func() -> void: _map.zoom_by(1.25))

	_journal_button = _button(panel, Rect2(252, 9, 72, 24), "دفتر", _cycle_journal)
	_journal_button.hide()
	_map = Map.new()
	_map.appearance = appearance
	_map.legacy_cave_enabled = legacy_cave_enabled
	panel.add_child(_map)
	_map.position = Vector2(164, 45)
	_map.size = Vector2(368, 163)
	_map.place_chosen.connect(_choose_place)

	var picker_panel := _panel(panel, Rect2(12, 45, 140, 220), INSET, BORDER)
	_label(picker_panel, Rect2(6, 4, 128, 17), "المواقع المكتشفة", 11, MUTED)
	_picker = ItemList.new()
	_picker.layout_direction = Control.LAYOUT_DIRECTION_LTR
	_picker.position = Vector2(6, 24)
	_picker.size = Vector2(128, 189)
	_picker.max_columns = 1
	_picker.same_column_width = true
	_picker.allow_reselect = true
	_picker.clip_contents = true
	_picker.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_picker.focus_mode = Control.FOCUS_NONE
	_picker.add_theme_font_override("font", _font)
	_picker.add_theme_font_size_override("font_size", 11)
	_picker.add_theme_color_override("font_color", appearance.color(TEXT))
	_picker.add_theme_stylebox_override("panel", _style(INSET, BORDER))
	_picker.add_theme_stylebox_override("selected", _style(Color("#465235"), BRASS))
	picker_panel.add_child(_picker)
	_picker.position = Vector2(6, 24)
	_picker.size = Vector2(128, 189)
	_picker.item_selected.connect(_pick_from_list)

	var detail_panel := _panel(panel, Rect2(164, 215, 368, 50), INSET, BORDER)
	_detail_title = _label(detail_panel, Rect2(8, 2, 352, 17), "", 12, GOLD)
	_detail = _label(detail_panel, Rect2(8, 20, 352, 28), "", 10, TEXT)
	_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail.max_lines_visible = 2
	_detail.vertical_alignment = VERTICAL_ALIGNMENT_TOP

	_map.configure(_regions, _places, _font)
	_apply_discovery()
	close()


var legacy_cave_enabled := true

func configure(regions: Array, places: Array, allow_legacy_cave := true) -> void:
	legacy_cave_enabled = allow_legacy_cave
	if _map != null: _map.legacy_cave_enabled = allow_legacy_cave
	_regions = regions
	_places = places
	if is_node_ready():
		_map.configure(_regions, _places, _font)
		_apply_discovery()


func set_journal(sections: Array) -> void:
	_journal=sections
	_journal_index=-1
	_journal_button.visible = not sections.is_empty() and (legacy_cave_enabled or _has_journal_entries())
	_apply_discovery()

func _cycle_journal() -> void:
	_journal_index = (_journal_index + 2) % 5 - 1
	if not legacy_cave_enabled and _journal.size() == 4:
		while _journal_index >= 0 and _journal[_journal_index].is_empty():
			_journal_index = (_journal_index + 2) % 5 - 1
	_apply_discovery()


func _has_journal_entries() -> bool:
	for entries in _journal:
		if not entries.is_empty():
			return true
	return false


func update_player(world_position: Vector2, discovered: Array[StringName]) -> void:
	var context_changed := legacy_cave_enabled and Cave.contains(_player_position) != Cave.contains(world_position)
	_player_position = world_position
	if not is_node_ready():
		_discovered = discovered.duplicate()
		return
	_map.show_player(_player_position)
	if _discovered != discovered or context_changed:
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
		_map.stop_drag()
		_overlay.hide()


func is_open() -> bool:
	return _overlay != null and _overlay.visible


func _apply_discovery() -> void:
	_listed.clear()
	_picker.clear()
	if _journal_index>=0 and _journal.size()==4:
		_heading.text="الدفتر · "+JOURNAL_TITLES[_journal_index]
		_map.hide()
		for entry in _journal[_journal_index]:
			_listed.append(entry)
			_picker.add_item(entry.name)
			_picker.set_item_text_direction(_picker.item_count-1,Control.TEXT_DIRECTION_RTL)
		_detail_title.text="اختر سجلًا"
		_detail.text="تنقّل بين أقسام الدفتر بالزر العلوي."
		return
	_map.show()
	var known: Dictionary[StringName, bool] = {}
	for id: StringName in _discovered:
		known[id] = true
	var inside := legacy_cave_enabled and Cave.contains(_player_position)
	if legacy_cave_enabled:
		_heading.text = "أطلس كهف الصخر" if inside else "أطلس الطريق"
	else:
		_heading.text = "خريطة " + world_title if not world_title.is_empty() else "الخريطة"
	var places: Array = [{"id":Cave.REGION_ID,"name":"مخرج كهف الصخر",
		"description":"الأخضر موقعك الحالي، والذهبي بوابة الخروج عبر E.","position":Cave.EXIT_POINT},
		{"id":Cave.INSCRIPTION_ID,"name":Cave.INSCRIPTION_TITLE,"description":Cave.INSCRIPTION_TEXT,"position":Cave.INSCRIPTION_POINT},
		{"id":Cave.SECRET_ID,"name":"مخبأ الصخر","description":"غرفة مخفية اكتشفتها خلف حجر متشقق.","position":Cave.SECRET_CHEST}] if inside else _places
	for place: Dictionary in places:
		if known.has(place["id"]):
			_listed.append(place)
			_picker.add_item(place["name"])
			_picker.set_item_text_direction(_picker.item_count - 1, Control.TEXT_DIRECTION_RTL)
	if _listed.is_empty():
		_picker.add_item("لم تُكتشف مواقع بعد")
		_picker.set_item_disabled(0, true)
	_map.show_known(known)
	_map.show_player(_player_position)
	var selected := _selected
	if inside and selected not in [Cave.REGION_ID,Cave.INSCRIPTION_ID,Cave.SECRET_ID]: selected = Cave.REGION_ID
	_choose_place(selected)


func _pick_from_list(index: int) -> void:
	if index >= 0 and index < _listed.size():
		if _journal_index>=0:
			var entry: Dictionary=_listed[index]
			_detail_title.text=entry.name
			_detail.text=entry.description
			return
		_choose_place(_listed[index]["id"])


func _choose_place(id: StringName) -> void:
	for index: int in range(_listed.size()):
		var place := _listed[index]
		if place["id"] == id:
			_selected = id
			_picker.select(index)
			_detail_title.text = place["name"]
			_detail.text = place["description"]
			_map.highlight(id)
			return
	_selected = &""
	_picker.deselect_all()
	_detail_title.text = "معاينة موقع"
	_detail.text = "اختر موقعًا من الخريطة أو القائمة."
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
	label.add_theme_color_override("font_color", appearance.color(color))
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
	appearance.apply_button(button)


func _style(fill: Color, border: Color) -> StyleBoxFlat:
	return appearance.box(fill, border)
