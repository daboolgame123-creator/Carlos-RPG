extends CanvasLayer

signal join_requested
signal accept_requested(id: int)
signal reject_requested(id: int)
signal abandon_requested

const Hud = preload("res://hud.gd")
const Feedback = preload("res://operation_feedback.gd")
const STATES := {&"offered": "متاح", &"accepted": "تجهيز المرافقة", &"traveling": "على الطريق",
	&"active": "على الطريق", &"departed": "غادرت المرافقة", &"succeeded": "نجاح موثّق", &"completed": "اكتملت", &"failed": "تعذّرت", &"expired": "انتهى العرض"}
var _skin: Hud
var _overlay: ColorRect
var _membership: Label
var _join: Button
var _list: VBoxContainer
var _details: Label
var _feedback: Label
var _accept: Button
var _reject: Button
var _abandon: Button
var _roster: Label
var _history: Label
var _history_view := false
var selected_id := 0
var _rows: Array = []
var _last_revision := -1

func _ready() -> void:
	layer = 22
	_skin = get_parent().hud
	_overlay = ColorRect.new()
	_overlay.color = Color("#07100c66")
	_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_overlay.layout_direction = Control.LAYOUT_DIRECTION_LTR
	add_child(_overlay)
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.hide()
	var panel := _skin._panel(_overlay, Rect2(95, 56, 450, 248), Hud.PANEL, Hud.BRASS)
	_skin._label(panel, Rect2(184, 5, 254, 23), "نقابة درب القريتين", 15, Hud.GOLD)
	_skin._button(panel, Rect2(10, 8, 74, 22), "إغلاق · Esc", close).add_theme_font_size_override("font_size", 10)
	_join = _skin._button(panel, Rect2(90, 8, 89, 22), "انضمام اختياري", func() -> void: join_requested.emit())
	_join.add_theme_font_size_override("font_size", 10)
	_membership = _skin._label(panel, Rect2(12, 32, 426, 17), "", 11, Hud.MUTED)
	_skin._rect(panel, Rect2(12, 50, 426, 1), Hud.EDGE)
	_skin._button(panel, Rect2(340, 54, 98, 21), "العقود", func() -> void: _show_history(false))
	_skin._button(panel, Rect2(234, 54, 98, 21), "السجل", func() -> void: _show_history(true))
	var scroll := ScrollContainer.new()
	panel.add_child(scroll)
	scroll.position = Vector2(234, 79)
	scroll.size = Vector2(204, 100)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 3)
	scroll.add_child(_list)
	_details = _skin._label(panel, Rect2(12, 79, 214, 102), "", 10, Hud.TEXT)
	_details.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_details.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_details.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var history_scroll := ScrollContainer.new()
	panel.add_child(history_scroll)
	history_scroll.position = Vector2(12, 79)
	history_scroll.size = Vector2(426, 100)
	history_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_history = _skin._label(history_scroll, Rect2(0, 0, 403, 0), "", 11, Hud.TEXT)
	_history.custom_minimum_size = Vector2(403, 0)
	_history.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_history.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	_history.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_history.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	history_scroll.hide()
	_accept = _skin._button(panel, Rect2(306, 184, 132, 24), "أقبل المرافقة", func() -> void: accept_requested.emit(selected_id))
	_reject = _skin._button(panel, Rect2(164, 184, 132, 24), "أرفض العرض", func() -> void: reject_requested.emit(selected_id))
	_abandon = _skin._button(panel, Rect2(12, 184, 142, 24), "إنهاء مرافقتي", func() -> void: abandon_requested.emit())
	_feedback = _skin._label(panel, Rect2(12, 209, 426, 23), "الرفض لا يخفض الثقة. المكافأة محجوزة من صاحب العقد.", 10, Hud.MUTED)
	_feedback.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_roster = _skin._label(panel, Rect2(12, 232, 426, 13), "مازن · سيف   |   ريما · قوس   |   طارق · فأس", 10, Hud.GOLD)

func open_board() -> void:
	_last_revision = -1
	selected_id = 0
	_show_history(false)
	_overlay.show()

func refresh(rows: Array, member: bool, trust: int, active_contract: int, journal: Array, revision: int, hour: float) -> void:
	_membership.text = "جابر، مسؤول النقابة  ·  %s  ·  ثقتك %d" % ["عضو" if member else "يمكنك الاطلاع دون عضوية", trust]
	Feedback.button(_join, &"member" if member else &"")
	_join.text = "عضو في النقابة" if member else "انضمام اختياري"
	Feedback.button(_abandon, &"" if active_contract > 0 else &"no_contract")
	rows = rows.duplicate()
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var first := _priority(a.get("status", &""))
		var second := _priority(b.get("status", &""))
		return a.id > b.id if first == second else first < second)
	_rows = rows
	if selected_id == 0 and active_contract > 0:
		selected_id = active_contract
	if revision != _last_revision:
		_last_revision = revision
		for child in _list.get_children():
			_list.remove_child(child)
			child.queue_free()
		if rows.is_empty():
			var empty := Label.new()
			empty.text = "لا مرافقة معروضة حاليًا."
			empty.add_theme_font_override("font", _skin._font)
			empty.add_theme_font_size_override("font_size", 12)
			empty.add_theme_color_override("font_color", Hud.MUTED)
			_list.add_child(empty)
		for row in rows:
			var identifier: int = row.id
			var state: StringName = row.get("status", &"offered")
			var title := "#%d · %s · %d نحاس · %s" % [identifier, row.get("merchant", row.get("title", "مرافقة")),
				row.get("reward", 0), STATES.get(state, "مسجلة")]
			var button := _skin._button(_list, Rect2(0, 0, 180, 27), title,
				func() -> void: selected_id = identifier; _last_revision = -1)
			button.custom_minimum_size = Vector2(180, 27)
			button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			button.clip_text = true
			button.tooltip_text = title
			button.toggle_mode = true
			button.set_meta("contract_id", identifier)
			button.add_theme_font_size_override("font_size", 10)
	var messages: Array[String] = []
	for index in range(maxi(0, journal.size() - 5), journal.size()):
		messages.append(str(journal[index]))
	_history.text = "\n\n".join(messages) if not messages.is_empty() else "لم تُسجل نتيجة محلية بعد."
	var selected := {}
	for row in rows:
		if row.id == selected_id:
			selected = row
	if selected.is_empty() and not rows.is_empty():
		selected = rows[0]
		selected_id = selected.id
	for child in _list.get_children():
		if child is Button:
			child.set_pressed_no_signal(child.get_meta("contract_id", 0) == selected_id)
	if selected.is_empty():
		_details.text = "المرافقة عمل اختياري. تظهر العروض عندما تحمل قافلة بضاعة وتوجد حاجة إلى الحماية."
		Feedback.button(_accept, &"offer_expired")
		Feedback.button(_reject, &"offer_expired")
		return
	var destination: StringName = selected.get("destination", &"willow")
	var due: float = selected.get("departure", hour)
	var minute := floori(fposmod(due, 24.0) * 60.0)
	@warning_ignore("integer_division")
	_details.text = "صاحب العقد: %s\nالوجهة: %s\nالأجر: %d نحاس\nالخطورة: %s\nالانطلاق: يوم %d · %02d:%02d\nالحالة: %s" % [
		selected.get("merchant", selected.get("title", "تاجر")), "مرج الصفصاف" if destination == &"willow" else "عين السنديان",
		selected.get("reward", 0), selected.get("risk", "طريق بري"), floori(due / 24.0) + 1,
		minute / 60, minute % 60, STATES.get(selected.get("status", &"offered"), "مسجلة")]
	Feedback.button(_accept, &"not_member" if not member else (&"contract_active" if active_contract > 0 else (&"" if selected.get("status", &"") == &"offered" else &"offer_expired")))
	Feedback.button(_reject, &"" if selected.get("status", &"") == &"offered" else &"offer_expired")

func _priority(state: StringName) -> int:
	if state == &"offered":
		return 0
	if state in [&"accepted", &"active", &"traveling"]:
		return 1
	return 2

func feedback(message: String) -> void:
	_feedback.text = message

func _show_history(value: bool) -> void:
	_history_view = value
	_history.get_parent().visible = value
	_details.visible = not value
	_list.get_parent().visible = not value
	_accept.visible = not value
	_reject.visible = not value

func is_open() -> bool:
	return _overlay != null and _overlay.visible

func close() -> void:
	_overlay.hide()
