extends CanvasLayer

const Hud = preload("res://hud.gd")
const Progression = preload("res://progression.gd")
const Weapons = preload("res://weapons.gd")
const Feedback = preload("res://operation_feedback.gd")
var _skin: Hud
var _model: RefCounted
var _overlay: ColorRect
var _panel: Panel
var _summary: Label
var _body: Control
var _preview: Label
var _confirm: Button
var _respec: Button
var _respec_armed:=false
var _tab: StringName = &"character"
var _selection: StringName = &""
var _buttons: Dictionary = {}

func _ready() -> void:
	layer = 25
	_skin = get_parent().hud
	_model = get_parent().progression
	_model.changed.connect(refresh)
	_overlay = ColorRect.new()
	_overlay.layout_direction = Control.LAYOUT_DIRECTION_LTR
	_overlay.color = Color("#07100cb8")
	_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_overlay)
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_panel = _skin._panel(_overlay, Rect2(40, 17, 560, 326), Hud.PANEL, Hud.BRASS)
	_skin._label(_panel, Rect2(16, 7, 486, 24), "تطور الشخصية وإتقان الأسلحة", 17, Hud.GOLD)
	_skin._button(_panel, Rect2(10, 6, 35, 25), "×", close)
	var ids := [&"character"] + Weapons.IDS
	for index in ids.size():
		var id: StringName = ids[index]
		var title: String = "الشخصية" if id == &"character" else Weapons.DATA[id].title
		_buttons[id] = _skin._button(_panel, Rect2(460 - index * 90, 38, 86, 25), title,
			func() -> void: _tab = id; _selection = &""; refresh())
	_summary = _skin._label(_panel, Rect2(14, 69, 532, 38), "", 12, Hud.GOLD)
	_summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body = Control.new()
	_panel.add_child(_body)
	_body.position = Vector2(14, 111)
	_preview = _skin._label(_panel, Rect2(154, 270, 390, 44), "اختر ترقية لمعاينة أثرها قبل الإنفاق.", 11, Hud.TEXT)
	_preview.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_confirm = _skin._button(_panel, Rect2(14, 277, 130, 28), "أنفق نقطة واحدة", _purchase)
	_respec = _skin._button(_panel,Rect2(14,306,160,18),"إعادة التوزيع · 2 نحاس",func():
		if not _respec_armed:
			_respec_armed=true
			_respec.text="أكّد الدفع · 2 نحاس"
			return
		_respec_armed=false
		var accepted: bool=get_parent().respec_attributes()
		refresh()
		_preview.text="أُعيدت النقاط دون مساس بالخبرة أو الإتقان." if accepted else "تحتاج الحداد قربك ورصيدًا كافيًا."
	)
	_overlay.hide()

func toggle() -> void:
	if is_open():
		close()
	else:
		_selection = &""
		_overlay.show()
		refresh()

func close() -> void:
	_respec_armed=false
	_overlay.hide()

func is_open() -> bool:
	return _overlay != null and _overlay.visible

func refresh() -> void:
	if not is_open():
		return
	for child in _body.get_children():
		_body.remove_child(child)
		child.queue_free()
	for id in _buttons:
		Feedback.button(_buttons[id], &"selected" if id == _tab else &"")
	_respec.visible=_model.adventure_enabled() and _tab==&"character"
	if not _respec_armed: _respec.text="إعادة التوزيع · 2 نحاس"
	if _tab == &"character":
		var track: Dictionary = _model.character_track()
		if _model.uses_souls():
			_summary.text = "%s · مستوى %d · نقاط الخصائص %d · الترقية عند الشعلة" % [_model.state.name, track.level, _model.attribute_points()]
		else:
			_summary.text = "%s · إنسان · مستوى %d · خبرة %d من %d · نقاط الخصائص %d" % [_model.state.name, track.level, track.xp, track.needed, _model.attribute_points()]
		var attributes: Array=_model.attribute_ids()
		for index in attributes.size():
			var id: StringName = attributes[index]
			var rank: int = _model.attribute_rank(id)
			_row(id, index * (31 if attributes.size()==5 else 38), "%s  %d من %d" % [Progression.ATTRIBUTE_NAMES[id], rank, Progression.ATTRIBUTE_LIMIT], _model.attribute_preview(id), rank < Progression.ATTRIBUTE_LIMIT)
	else:
		var track: Dictionary = _model.mastery_track(_tab)
		_summary.text = "%s · إتقان %d · خبرة %d من %d · نقاط هذه العائلة %d" % [Weapons.DATA[_tab].title, track.level, track.xp, track.needed, _model.mastery_points(_tab)]
		for index in Progression.UPGRADES.size():
			var id: StringName = Progression.UPGRADES[index]
			var rank: int = _model.state.masteries[_tab].upgrades[id]
			_row(id, index * 45, "%s  %d من %d" % ["قوة الإصابة" if id == &"damage" else "التمرس", rank, Progression.UPGRADE_LIMIT], _model.mastery_preview(_tab, id), rank < Progression.UPGRADE_LIMIT)
		_skin._label(_body, Rect2(0, 98, 532, 43), "المعاينة على: %s. البيع والتبديل لا يمسحان الخبرة.\nالخبرة من الضرر الحقيقي؛ نقاط هذه العائلة لها وحدها." % _model.weapon_profile(_tab).title, 11, Hud.MUTED)
	Feedback.button(_confirm, &"select")
	_preview.text = "اختر ترقية لمعاينة أثرها قبل الإنفاق."
	if _selection != &"":
		_preview.text = _model.attribute_preview(_selection) if _tab == &"character" else _model.mastery_preview(_tab, _selection)
		var points: int = _model.attribute_points() if _tab == &"character" else _model.mastery_points(_tab)
		var rank: int = _model.attribute_rank(_selection) if _tab == &"character" else _model.state.masteries[_tab].upgrades[_selection]
		var limit: int = Progression.ATTRIBUTE_LIMIT if _tab == &"character" else Progression.UPGRADE_LIMIT
		Feedback.button(_confirm, _model.attribute_reason(_selection) if _tab == &"character" else _model.mastery_reason(_tab, _selection))
		if rank >= limit:
			_preview.text = "بلغت هذه الترقية الحد الحالي."
		elif points <= 0:
			_preview.text += "\n" + Feedback.message(&"points")

func _row(id: StringName, y: int, title: String, effect: String, available: bool) -> void:
	_skin._label(_body, Rect2(363, y, 168, 19), title, 12, Hud.TEXT)
	var text := _skin._label(_body, Rect2(102, y + 18, 429, 18), effect if available else "الحد الأقصى", 10, Hud.MUTED)
	text.text_direction = Control.TEXT_DIRECTION_RTL
	_skin._button(_body, Rect2(0, y + 3, 87, 27), "معاينة", func() -> void: _selection = id; refresh())

func _purchase() -> void:
	if _selection == &"":
		return
	var selected := _selection
	_selection = &""
	if _tab == &"character":
		_model.spend_attribute(selected)
	else:
		_model.spend_mastery(_tab, selected)
	refresh()
