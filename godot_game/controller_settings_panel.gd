extends CanvasLayer
## Fixed menu navigation. Choose a destination from visible buttons
## rather than capturing a raw press (A/B remain usable in every state).
signal apply_requested(bindings: Dictionary)
signal closed
const Bindings=preload("res://controller_bindings.gd")
const Hud=preload("res://hud.gd")
var _overlay: ColorRect
var _skin: Hud
var _message: Label
var _actions_box: Control
var _choices_box: Control
var _rows: Dictionary={}
var _choices: Dictionary={}
var _draft: Dictionary={}
var _original: Dictionary={}
var _selected: StringName=&""
var _apply: Button
var _reset: Button
var _back: Button

func _ready() -> void:
	layer=41
	_skin=get_parent().hud
	_overlay=ColorRect.new()
	_overlay.color=Color("#07100cf4")
	_overlay.mouse_filter=Control.MOUSE_FILTER_STOP
	_overlay.layout_direction=Control.LAYOUT_DIRECTION_LTR
	add_child(_overlay)
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel:=_skin._panel(_overlay,Rect2(24,18,592,324),Hud.PANEL,Hud.BRASS)
	_skin._label(panel,Rect2(10,5,572,27),"إعدادات يد التحكم",18,Hud.GOLD,HORIZONTAL_ALIGNMENT_CENTER)
	_message=_skin._label(panel,Rect2(10,34,572,39),"",11,Hud.MUTED,HORIZONTAL_ALIGNMENT_CENTER)
	_message.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	_actions_box=Control.new()
	panel.add_child(_actions_box)
	_actions_box.position=Vector2(10,78)
	_actions_box.size=Vector2(572,209)
	_choices_box=Control.new()
	panel.add_child(_choices_box)
	_choices_box.position=_actions_box.position
	_choices_box.size=_actions_box.size
	for i in Bindings.ACTIONS.size():
		var action: StringName=Bindings.ACTIONS[i]
		var x:=float(i%2)*288.0
		var y:=float(i >> 1)*29.0
		_rows[action]=_skin._button(_actions_box,Rect2(x,y,284,26),"",_select_action.bind(action))
		var code: int=Bindings.DEFAULT[action]
		_choices[code]=_skin._button(_choices_box,Rect2(x,y,284,26),"",_choose.bind(code))
	_reset=_skin._button(panel,Rect2(10,289,182,27),"استعادة الافتراضي",_reset_draft)
	_apply=_skin._button(panel,Rect2(205,289,182,27),"حفظ التغييرات",_apply_draft)
	_back=_skin._button(panel,Rect2(400,289,182,27),"رجوع · B",back)
	_overlay.hide()
	_choices_box.hide()

func is_open() -> bool:
	return is_instance_valid(_overlay) and _overlay.visible

func open(bindings: Dictionary) -> void:
	_original=bindings.duplicate()
	_draft=bindings.duplicate()
	_selected=&""
	_overlay.show()
	_refresh()

func _refresh(message: String="") -> void:
	var choosing:=_selected!=&""
	_actions_box.visible=not choosing
	_choices_box.visible=choosing
	_reset.visible=not choosing
	_apply.visible=not choosing
	_apply.disabled=_draft==_original
	for action in Bindings.ACTIONS:
		var row: Button=_rows[action]
		row.text="%s · %s"%[Bindings.TITLES[action],Bindings.label_for(_draft,action)]
	for code in _choices:
		var button: Button=_choices[code]
		var owner:=Bindings.action_for(_draft,code)
		button.text="%s · %s"%[Bindings.LABELS[code],Bindings.TITLES[owner]]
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

func _reset_draft() -> void:
	_draft=Bindings.DEFAULT.duplicate()
	_refresh("استُعيد التوزيع الافتراضي في المسودة. احفظ لتطبيقه.")

func _apply_draft() -> void:
	if Bindings.valid(_draft): apply_requested.emit(_draft.duplicate())

func applied(ok: bool) -> void:
	if ok: _original=_draft.duplicate()
	_refresh("حُفظ توزيع الأزرار." if ok else "تعذّر حفظ الإعدادات؛ بقي التوزيع السابق فعالًا.")

func back() -> void:
	if _selected!=&"":
		_selected=&""
		_refresh()
		return
	_overlay.hide()
	_draft={}
	_original={}
	closed.emit()
