extends CanvasLayer

signal work_requested(profession: StringName, own_inputs: bool)
signal work_cancelled
signal bread_requested

const Hud = preload("res://hud.gd")
const Feedback = preload("res://operation_feedback.gd")
const SmithServices = preload("res://smith_services.gd")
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
var _work_panel: Panel
var _smith: SmithServices
var _services_button: Button

func _ready() -> void:
	layer = 18
	_skin = Hud.new()
	# Reuse the established palette and control factories without adding a second HUD.
	_skin._font.font_names = PackedStringArray(["Tahoma", "Noto Sans Arabic", "Segoe UI", "DejaVu Sans"])
	_overlay = ColorRect.new()
	_overlay.color = Color("#07100c66")
	_overlay.layout_direction = Control.LAYOUT_DIRECTION_LTR
	_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_overlay)
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.hide()
	var panel := _skin._panel(_overlay, Rect2(116, 64, 408, 232), Hud.PANEL, Hud.BRASS)
	_work_panel = panel
	_title = _skin._label(panel, Rect2(206, 5, 190, 25), "", 15, Hud.GOLD)
	_skin._button(panel, Rect2(10, 8, 78, 23), "إغلاق · Esc", close)
	_description = _skin._label(panel, Rect2(12, 39, 384, 55), "", 11, Hud.TEXT)
	_description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_description.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_summary = _skin._label(panel, Rect2(12, 96, 384, 32), "", 11, Hud.MUTED)
	_summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_feedback = _skin._label(panel, Rect2(12, 131, 384, 37), "", 11, Hud.GOLD)
	_feedback.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_paid = _skin._button(panel, Rect2(272, 180, 124, 27), "عمل بأجر", func() -> void: work_requested.emit(_profession, false))
	_own = _skin._button(panel, Rect2(142, 180, 124, 27), "إنتاج لحسابي", func() -> void: work_requested.emit(_profession, true))
	_cancel = _skin._button(panel, Rect2(12, 180, 124, 27), "ألغِ العمل", func() -> void: work_cancelled.emit())
	_eat = _skin._button(panel, Rect2(94, 8, 106, 23), "تناول خبزًا", func() -> void: bread_requested.emit())
	_services_button = _skin._button(panel, Rect2(142, 209, 254, 20), "شراء وترقية عند الحداد", _show_services)
	_services_button.hide()
	_smith = SmithServices.new()
	_overlay.add_child(_smith)
	_smith.build(_skin, get_parent(), _show_work, close)

func open_site(profession: StringName, description: String, prefer_services := false) -> void:
	_profession = profession
	_title.text = TITLES.get(profession, "العمل")
	_description.text = description
	_feedback.text = "ابقَ قريبًا حتى اكتمال العمل. الحركة والقتال متاحان بعد الإغلاق."
	_overlay.show()
	_show_work()
	if prefer_services: _show_services()

func _show_services() -> void:
	if _profession != &"smith" or not get_parent().hero_kit.enabled: return
	_work_panel.hide()
	_smith.open()

func _show_work() -> void:
	_smith.hide()
	_work_panel.show()
	_services_button.visible = _profession == &"smith" and get_parent().hero_kit.enabled

func refresh(summary: String, pending: bool, has_bread: bool, feedback := "") -> void:
	if not is_open(): return
	_smith.refresh()
	_summary.text = summary
	Feedback.button(_paid, &"work_pending" if pending else &"")
	Feedback.button(_own, &"work_pending" if pending else &"")
	Feedback.button(_cancel, &"" if pending else &"no_work")
	Feedback.button(_eat, &"" if has_bread else &"no_food")
	if not feedback.is_empty():
		_feedback.text = feedback

func is_open() -> bool:
	return _overlay != null and _overlay.visible

func close() -> void:
	_overlay.hide()

func _exit_tree() -> void:
	if is_instance_valid(_skin):
		_skin.free()
