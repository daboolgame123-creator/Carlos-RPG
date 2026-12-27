extends CanvasLayer

signal action_requested(action: StringName)

const Hud = preload("res://hud.gd")
const Progression = preload("res://progression.gd")
const Feedback = preload("res://operation_feedback.gd")
var _skin: Hud
var _overlay: ColorRect
var _title: Label
var world_title := ""
var _message: Label
var _continue: Button
var _new: Button
var _save: Button
var _quit: Button
var _resume: Button
var _confirm_new := false
var _in_session := false
var _cave_playtest := false
var _exit_without_save := false
var _name: LineEdit
var _tools: Button
var _settings: Button
var _has_save:=false
var _base_message:=""
var _pad_exit_armed:=false
var _quit_caption:=""
var _profiles: Array[Dictionary] = []
var _index := 0
var _starter := 0
var _profile_mode := false
var _previous: Button
var _next: Button
var _selection: Label
const STARTERS := ["رحّال · سيف", "رامٍ · قوس وسيف", "متعلم · سيف وسحر"]
const STARTER_HINTS := ["سيف ومغامرة حرة؛ البداية لا تقيد تطورك.", "قوس وسيف؛ اختر طريقة القتال لاحقًا كما تريد.", "جرّب الشرارة والترميم وتعزيز اللهب من البداية."]

func _ready() -> void:
	layer = 40
	_skin = get_parent().hud
	_overlay = ColorRect.new()
	_overlay.color = _skin.appearance.overlay(Color("#07100ce8"))
	_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_overlay.layout_direction = Control.LAYOUT_DIRECTION_LTR
	add_child(_overlay)
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := _skin._panel(_overlay, Rect2(169, 48, 302, 264), Hud.PANEL, Hud.BRASS)
	_title = _skin._label(panel, Rect2(12, 7, 278, 29), "كارلوس · إقليم الطريق", 18, Hud.GOLD, HORIZONTAL_ALIGNMENT_CENTER)
	_message = _skin._label(panel, Rect2(12, 39, 278, 46), "", 11, Hud.MUTED, HORIZONTAL_ALIGNMENT_CENTER)
	_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_resume = _skin._button(panel, Rect2(155, 93, 135, 28), "متابعة اللعب", func() -> void: action_requested.emit(&"resume"))
	_continue = _skin._button(panel, Rect2(12, 93, 135, 28), "متابعة المحفوظة", func() -> void: action_requested.emit(&"continue"))
	_new = _skin._button(panel, Rect2(155, 129, 135, 28), "لعبة جديدة", _request_new)
	_save = _skin._button(panel, Rect2(12, 129, 135, 28), "احفظ الآن", func() -> void: action_requested.emit(&"save"))
	_quit = _skin._button(panel, Rect2(12, 165, 278, 29), "خروج", _request_exit)
	_skin._label(panel, Rect2(12, 202, 278, 19), "يتوقف الزمن في هذه القائمة.", 11, Hud.MUTED, HORIZONTAL_ALIGNMENT_CENTER)
	_name = LineEdit.new()
	panel.add_child(_name)
	_name.position = Vector2(12, 228)
	_name.size = Vector2(278, 25)
	_name.add_theme_font_override("font", _skin._font)
	_name.add_theme_font_size_override("font_size", 12)
	_name.text_direction = Control.TEXT_DIRECTION_AUTO
	_name.alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_name.max_length = 24
	_name.placeholder_text = "اسم شخصيتك البشرية"
	_name.text = "كارلوس"
	_name.hide()
	_tools=_skin._button(panel,Rect2(155,228,135,25),"أدوات الاختبار · F8",func(): action_requested.emit(&"tools"))
	_settings=_skin._button(panel,Rect2(12,228,135,25),"إعدادات التحكم",func(): action_requested.emit(&"settings"))
	_tools.hide()
	_previous = _skin._button(panel, Rect2(12, 65, 30, 23), "‹", func(): _shift(-1))
	_next = _skin._button(panel, Rect2(248, 65, 42, 23), "›", func(): _shift(1))
	_selection = _skin._label(panel, Rect2(45, 65, 198, 22), "", 11, Hud.GOLD, HORIZONTAL_ALIGNMENT_CENTER)
	_selection.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_overlay.hide()

func configure_profiles(enabled: bool, profiles: Array[Dictionary], current: String) -> void:
	_profile_mode = enabled
	_profiles = profiles
	_index = 0
	for i in _profiles.size():
		if _profiles[i].id == current: _index = i

func selected_profile() -> String:
	return _profiles[_index].id if not _profiles.is_empty() else ""

func starter() -> int: return _starter

func _shift(direction: int) -> void:
	if _confirm_new: _starter = posmod(_starter + direction, STARTERS.size())
	elif not _profiles.is_empty(): _index = posmod(_index + direction, _profiles.size())
	_refresh_picker()

func _refresh_picker() -> void:
	_previous.visible = _profile_mode and (_confirm_new or _profiles.size() > 1)
	_next.visible = _previous.visible
	_selection.visible = _profile_mode and (_confirm_new or not _profiles.is_empty())
	_selection.text = STARTERS[_starter] if _confirm_new else (_profiles[_index].label if not _profiles.is_empty() else "")
	if _profile_mode and _confirm_new: _message.text=STARTER_HINTS[_starter]

func open_menu(in_session: bool, has_save: bool, message := "", cave_playtest:=false) -> void:
	_in_session = in_session
	_has_save=has_save
	_base_message=message
	_pad_exit_armed=false
	_cave_playtest=cave_playtest
	_overlay.color = _skin.appearance.overlay(Color("#07100c80") if in_session else Color("#07100ce8"))
	_confirm_new = false
	_name.hide()
	_resume.show()
	_save.show()
	_continue.show()
	_tools.visible=in_session
	_settings.show()
	_exit_without_save = false
	Feedback.button(_resume, &"" if in_session else &"no_session")
	Feedback.button(_save, &"" if in_session and not _cave_playtest else &"no_session")
	Feedback.button(_continue, &"" if has_save else &"no_save")
	_new.text = "لعبة جديدة"
	_quit.text = "احفظ واخرج" if in_session else "خروج"
	if world_title.is_empty():
		_title.text = "كارلوس · استراحة" if in_session else "كارلوس · إقليم الطريق"
	else:
		_title.text = world_title
	_continue.text = "استئناف الشخصية" if _profile_mode else "متابعة المحفوظة"
	_message.size.y = 26 if _profile_mode else 46
	_refresh_picker()
	_message.text = message
	if message.is_empty():
		if in_session: _message.text = "الحفظ تلقائي دوريًا وعند الخروج الطبيعي."
		elif world_title.is_empty(): _message.text = "عالم مستقل، وحياة تبدأ بقرارك."
	if _cave_playtest:
		_title.text="كارلوس · اختبار الكهف"
		_quit.text="خروج دون حفظ"
		_message.text=message if not message.is_empty() else "وضع اختبار: تعود الوحوش عند الدخول. لا يُحفظ التقدم."
	_quit_caption=_quit.text
	_overlay.show()

func feedback(message: String) -> void:
	_message.text = message

func offer_unsaved_exit(message: String) -> void:
	_message.text = message
	_exit_without_save = true
	_quit.text = "خروج دون حفظ التغييرات"
	_quit_caption=_quit.text
	_pad_exit_armed=false

func arm_pad_exit() -> bool:
	if _pad_exit_armed: return false
	_pad_exit_armed=true
	_quit.text="تأكيد الخروج · A مرة أخرى"
	_message.text="سيُغلق التطبيق عند التأكيد. اضغط B للإلغاء."
	return true

func cancel_pad_exit() -> bool:
	if not _pad_exit_armed: return false
	_pad_exit_armed=false
	_quit.text=_quit_caption
	_message.text="أُلغي تأكيد الخروج."
	return true

func _request_exit() -> void:
	if _confirm_new:
		cancel_new()
		return
	action_requested.emit(&"quit_without_save" if _exit_without_save else &"quit")

func cancel_new() -> void:
	if not _confirm_new: return
	open_menu(_in_session,_has_save,_base_message,_cave_playtest)

func _request_new() -> void:
	if not _confirm_new:
		cancel_pad_exit()
		_confirm_new = true
		_resume.hide()
		_continue.hide()
		_save.hide()
		_tools.hide()
		_settings.hide()
		_quit.text="رجوع"
		_new.text = "أنشئ الشخصية"
		_message.text = "اختر اسم شخصيتك للاختبار؛ لن تتغير خانة الحفظ الأصلية." if _cave_playtest else "اختر اسمك أدناه؛ إنسان بلا فئة ثابتة. سيصبح العالم الجديد خانة المتابعة عند حفظه."
		_starter = 0
		if _profile_mode: _message.text = "اختر بداية واسمًا. لا تقيد البداية تطور شخصيتك."
		_refresh_picker()
		_name.show()
		_name.grab_focus()
		return
	if not Progression.valid_name(character_name()):
		_message.text = "أدخل اسمًا من 1 إلى 24 حرفًا دون محارف تحكم."
		return
	action_requested.emit(&"new")

func character_name() -> String:
	return _name.text.strip_edges()

func is_open() -> bool:
	return _overlay != null and _overlay.visible

func close() -> void:
	cancel_pad_exit()
	_overlay.hide()
