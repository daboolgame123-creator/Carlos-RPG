extends CanvasLayer
## Fixed menu navigation. Choose a destination from visible buttons
## rather than capturing a raw press (A/B remain usable in every state).
signal apply_requested(bindings: Dictionary,movement_facing: bool,aim_assist: bool)
signal closed
const Bindings=preload("res://controller_bindings.gd")
const Hud=preload("res://hud.gd")
var _overlay: ColorRect
var _skin: Hud
var _message: Label
var _actions_box: Control
var _choices_box: Control
var _rows: Dictionary={}
var unavailable_actions: Array[StringName] = []
var _choices: Dictionary={}
var _draft: Dictionary={}
var _original: Dictionary={}
var _selected: StringName=&""
var _apply: Button
var _reset: Button
var _back: Button
var _mode: Button
var _assist: Button
var _draft_movement:=false
var _draft_assist:=false
var _original_movement:=false
var _original_assist:=false

func _ready() -> void:
	layer=41
	_skin=get_parent().hud
	_overlay=ColorRect.new()
	_overlay.color=_skin.appearance.overlay(Color("#07100cf4"))
	_overlay.mouse_filter=Control.MOUSE_FILTER_STOP
	_overlay.layout_direction=Control.LAYOUT_DIRECTION_LTR
	add_child(_overlay)
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel:=_skin._panel(_overlay,Rect2(24,18,592,324),Hud.PANEL,Hud.BRASS)
	_skin._label(panel,Rect2(10,5,572,27),"إعدادات يد التحكم",18,Hud.GOLD,HORIZONTAL_ALIGNMENT_CENTER)
	_message=_skin._label(panel,Rect2(10,34,572,39),"",11,Hud.MUTED,HORIZONTAL_ALIGNMENT_CENTER)
	_message.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	_mode=_skin._button(panel,Rect2(10,75,284,26),"",_toggle_mode)
	_assist=_skin._button(panel,Rect2(298,75,284,26),"",_toggle_assist)
	_actions_box=Control.new()
	panel.add_child(_actions_box)
	_actions_box.position=Vector2(10,105)
	_actions_box.size=Vector2(572,181)
	_choices_box=Control.new()
	panel.add_child(_choices_box)
	_choices_box.position=_actions_box.position
	_choices_box.size=_actions_box.size
	for i in Bindings.ACTIONS.size():
		var action: StringName=Bindings.ACTIONS[i]
		var x:=float(i%2)*288.0
		var y:=float(i >> 1)*25.0
		if action not in unavailable_actions:
			var row := _rows.size()
			_rows[action]=_skin._button(_actions_box,Rect2(float(row % 2) * 288.0,float(row >> 1) * 25.0,284,23),"",_select_action.bind(action))
		var code: int=Bindings.DEFAULT[action]
		_choices[code]=_skin._button(_choices_box,Rect2(x,y,284,23),"",_choose.bind(code))
	_reset=_skin._button(panel,Rect2(10,289,182,27),"استعادة الافتراضي",_reset_draft)
	_apply=_skin._button(panel,Rect2(205,289,182,27),"حفظ التغييرات",_apply_draft)
	_back=_skin._button(panel,Rect2(400,289,182,27),"رجوع · B",back)
	_overlay.hide()
	_choices_box.hide()

func is_open() -> bool:
	return is_instance_valid(_overlay) and _overlay.visible

func open(bindings: Dictionary,movement_facing:=false,aim_assist:=false) -> void:
	_original=bindings.duplicate()
	_draft=bindings.duplicate()
	_original_movement=movement_facing
	_draft_movement=movement_facing
	_original_assist=aim_assist
	_draft_assist=aim_assist
	_selected=&""
	_overlay.show()
	_refresh()

func _refresh(message: String="") -> void:
	var choosing:=_selected!=&""
	_actions_box.visible=not choosing
	_choices_box.visible=choosing
	_reset.visible=not choosing
	_apply.visible=not choosing
	_mode.visible=not choosing
	_assist.visible=not choosing
	_mode.text="التوجيه: حركة + تصويب" if _draft_movement else "التوجيه: مستقل"
	_assist.text="مساعدة القوس والرمح: تشغيل" if _draft_assist else "مساعدة القوس والرمح: إيقاف"
	_apply.disabled=_draft==_original and _draft_movement==_original_movement and _draft_assist==_original_assist
	for action in _rows:
		var row: Button=_rows[action]
		row.text="%s · %s"%[Bindings.TITLES[action],Bindings.label_for(_draft,action)]
	for code in _choices:
		var button: Button=_choices[code]
		var owner:=Bindings.action_for(_draft,code)
		button.text="%s · %s"%[Bindings.LABELS[code],"متاح" if owner in unavailable_actions else Bindings.TITLES[owner]]
	_message.text=message if not message.is_empty() else ("اختر زرًا لـ %s؛ ستتبادل الوظيفتان الزرين."%Bindings.TITLES[_selected] if choosing else "اختر وظيفة ثم زرًا. A للتأكيد وB للرجوع في القوائم؛ Menu للاستراحة.")

func _select_action(action: StringName) -> void:
	_selected=action
	_refresh()

func _choose(code: int) -> void:
	var next:=Bindings.swapped(_draft,_selected,code)
	if next.is_empty(): return
	_draft=next
	_selected=&""
	_refresh("تغييرات غير محفوظة. اختر حفظ التغييرات لتطبيقها.")

func _toggle_mode() -> void:
	_draft_movement=not _draft_movement
	_refresh("توجّه بالحركة عند ترك العصا اليمنى؛ التصويب باليمنى له الأولوية." if _draft_movement else "التصويب المستقل يحتفظ باتجاه العصا اليمنى بعد تركها.")

func _toggle_assist() -> void:
	_draft_assist=not _draft_assist
	_refresh("تتغير إشارة القوس عند وجود هدف مناسب؛ لا تتبع للسهام أو تصويب خلف الجدران." if _draft_assist else "التصويب اليدوي دون مساعدة.")

func _reset_draft() -> void:
	_draft=Bindings.DEFAULT.duplicate()
	_draft_movement=false
	_draft_assist=false
	_refresh("استُعيدت الإعدادات الافتراضية في المسودة. احفظ لتطبيقها.")

func _apply_draft() -> void:
	if Bindings.valid(_draft): apply_requested.emit(_draft.duplicate(),_draft_movement,_draft_assist)

func applied(ok: bool) -> void:
	if ok:
		_original=_draft.duplicate()
		_original_movement=_draft_movement
		_original_assist=_draft_assist
	_refresh("حُفظت إعدادات يد التحكم." if ok else "تعذّر حفظ الإعدادات؛ بقيت الإعدادات السابقة فعالة.")

func back() -> void:
	if _selected!=&"":
		_selected=&""
		_refresh()
		return
	_overlay.hide()
	_draft={}
	_original={}
	closed.emit()
