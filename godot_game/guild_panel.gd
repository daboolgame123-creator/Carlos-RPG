extends CanvasLayer

signal join_requested
signal accept_requested(id: int)
signal reject_requested(id: int)
signal abandon_requested

const Hud = preload("res://hud.gd")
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
	_overlay.color = Color("#07100cbb")
	_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_overlay.layout_direction = Control.LAYOUT_DIRECTION_LTR
	add_child(_overlay)
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.hide()
	var panel := _skin._panel(_overlay, Rect2(39, 25, 562, 304), Hud.PANEL, Hud.BRASS)
	_skin._label(panel, Rect2(276, 8, 272, 30), "نقابة درب القريتين", 19, Hud.GOLD)
	_skin._button(panel, Rect2(13, 12, 79, 27), "إغلاق · Esc", close)
	_join = _skin._button(panel, Rect2(102, 12, 132, 27), "انضمام اختياري", func() -> void: join_requested.emit())
	_membership = _skin._label(panel, Rect2(13, 44, 535, 22), "", 12, Hud.MUTED)
	_skin._button(panel, Rect2(449, 74, 99, 24), "العقود", func() -> void: _show_history(false))
	_skin._button(panel, Rect2(342, 74, 99, 24), "السجل", func() -> void: _show_history(true))
	var scroll := ScrollContainer.new()
	panel.add_child(scroll)
	scroll.position = Vector2(274, 105)
	scroll.size = Vector2(274, 117)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 5)
	scroll.add_child(_list)
	_details = _skin._label(panel, Rect2(14, 76, 246, 147), "", 12, Hud.TEXT)
	_details.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_details.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_history = _skin._label(panel, Rect2(14, 105, 534, 117), "", 12, Hud.TEXT)
	_history.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_history.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_history.hide()
	_accept = _skin._button(panel, Rect2(399, 232, 149, 29), "أقبل المرافقة", func() -> void: accept_requested.emit(selected_id))
	_reject = _skin._button(panel, Rect2(293, 232, 98, 29), "أرفض العرض", func() -> void: reject_requested.emit(selected_id))
	_abandon = _skin._button(panel, Rect2(155, 232, 130, 29), "إنهاء مرافقتي", func() -> void: abandon_requested.emit())
	_feedback = _skin._label(panel, Rect2(14, 263, 534, 17), "الرفض لا يخفض الثقة. المكافأة محجوزة من صاحب العقد.", 11, Hud.MUTED)
	_roster = _skin._label(panel, Rect2(14, 282, 534, 16), "مازن · سيف   |   ريما · قوس   |   طارق · فأس", 11, Hud.GOLD)

func open_board() -> void:
	_last_revision = -1
	_overlay.show()

func refresh(rows: Array, member: bool, trust: int, active_contract: int, journal: Array, revision: int, hour: float) -> void:
	_membership.text = "جابر، مسؤول النقابة  ·  %s  ·  ثقتك %d" % ["عضو" if member else "يمكنك الاطلاع دون عضوية", trust]
	_join.disabled = member
	_join.text = "عضو في النقابة" if member else "انضمام اختياري"
	_abandon.disabled = active_contract <= 0
	_rows = rows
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
			var button := _skin._button(_list, Rect2(0, 0, 252, 39), title,
				func() -> void: selected_id = identifier; _last_revision = -1)
			button.custom_minimum_size = Vector2(252, 39)
			button.clip_text = true
			button.add_theme_font_size_override("font_size", 11)
	var messages: Array[String] = []
	for index in range(maxi(0, journal.size() - 5), journal.size()):
		messages.append(str(journal[index]))
	_history.text = "\n".join(messages) if not messages.is_empty() else "لم تُسجل نتيجة محلية بعد."
	var selected := {}
	for row in rows:
		if row.id == selected_id:
			selected = row
	if selected.is_empty() and not rows.is_empty():
		selected = rows[0]
		selected_id = selected.id
	if selected.is_empty():
		_details.text = "المرافقة عمل اختياري. تظهر العروض عندما تحمل قافلة بضاعة وتوجد حاجة إلى الحماية."
		_accept.disabled = true
		_reject.disabled = true
		return
	var destination: StringName = selected.get("destination", &"willow")
	var due: float = selected.get("departure", hour)
	var minute := floori(fposmod(due, 24.0) * 60.0)
	@warning_ignore("integer_division")
	_details.text = "صاحب العقد: %s\nالوجهة: %s\nالأجر: %d نحاس\nالخطورة: %s\nالانطلاق: يوم %d · %02d:%02d\nالحالة: %s" % [
		selected.get("merchant", selected.get("title", "تاجر")), "مرج الصفصاف" if destination == &"willow" else "عين السنديان",
		selected.get("reward", 0), selected.get("risk", "طريق بري"), floori(due / 24.0) + 1,
		minute / 60, minute % 60, STATES.get(selected.get("status", &"offered"), "مسجلة")]
	_accept.disabled = not member or active_contract > 0 or selected.get("status", &"") != &"offered"
	_reject.disabled = selected.get("status", &"") != &"offered"

func feedback(message: String) -> void:
	_feedback.text = message

func _show_history(value: bool) -> void:
	_history_view = value
	_history.visible = value
	_details.visible = not value
	_list.get_parent().visible = not value

func is_open() -> bool:
	return _overlay != null and _overlay.visible

func close() -> void:
	_overlay.hide()
