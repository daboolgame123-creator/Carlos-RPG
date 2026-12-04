extends CanvasLayer

signal work_requested(profession: StringName, own_inputs: bool)
signal work_cancelled
signal bread_requested

const Hud = preload("res://hud.gd")
const TITLES := {&"mine": "التعدين", &"farm": "الزراعة", &"chop": "قطع الأخشاب", &"bake": "الخباز", &"smith": "الحداد"}
var _skin: Hud
var _overlay: ColorRect
var _title: Label
var _description: Label
var _feedback: Label
var _summary: Label
var _paid: Button
var _own: Button
var _cancel: Button
var _eat: Button
var _profession: StringName

func _ready() -> void:
	layer = 18
	_skin = Hud.new()
	# Reuse the established palette and control factories without adding a second HUD.
	_skin._font.font_names = PackedStringArray(["Tahoma", "Noto Sans Arabic", "Segoe UI", "DejaVu Sans"])
	_overlay = ColorRect.new()
	_overlay.color = Color("#07100cb9")
	_overlay.layout_direction = Control.LAYOUT_DIRECTION_LTR
	_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_overlay)
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.hide()
	var panel := _skin._panel(_overlay, Rect2(91, 52, 458, 248), Hud.PANEL, Hud.BRASS)
	_title = _skin._label(panel, Rect2(114, 11, 328, 28), "", 18, Hud.GOLD)
	_skin._button(panel, Rect2(12, 12, 87, 27), "إغلاق · Esc", close)
	_description = _skin._label(panel, Rect2(16, 49, 426, 72), "", 13, Hud.TEXT)
	_description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_description.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_summary = _skin._label(panel, Rect2(16, 122, 426, 34), "", 12, Hud.MUTED)
	_summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_feedback = _skin._label(panel, Rect2(136, 158, 306, 33), "", 12, Hud.GOLD)
	_feedback.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_paid = _skin._button(panel, Rect2(306, 201, 136, 31), "عمل بأجر", func() -> void: work_requested.emit(_profession, false))
	_own = _skin._button(panel, Rect2(161, 201, 137, 31), "إنتاج لحسابي", func() -> void: work_requested.emit(_profession, true))
	_cancel = _skin._button(panel, Rect2(16, 201, 137, 31), "ألغِ العمل", func() -> void: work_cancelled.emit())
	_eat = _skin._button(panel, Rect2(16, 163, 112, 26), "تناول خبزًا", func() -> void: bread_requested.emit())

func open_site(profession: StringName, description: String) -> void:
	_profession = profession
	_title.text = TITLES.get(profession, "العمل")
	_description.text = description
	_feedback.text = "ابقَ قريبًا حتى اكتمال العمل. الحركة والقتال متاحان بعد الإغلاق."
	_overlay.show()

func refresh(summary: String, pending: bool, has_bread: bool, feedback := "") -> void:
	_summary.text = summary
	_paid.disabled = pending
	_own.disabled = pending
	_cancel.disabled = not pending
	_eat.disabled = not has_bread
	if not feedback.is_empty():
		_feedback.text = feedback

func is_open() -> bool:
	return _overlay != null and _overlay.visible

func close() -> void:
	_overlay.hide()

func _exit_tree() -> void:
	if is_instance_valid(_skin):
		_skin.free()
