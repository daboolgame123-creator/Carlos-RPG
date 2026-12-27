extends CanvasLayer
## Temporary owner test controls, using the ordinary Arabic HUD skin.
signal option_requested(id: StringName)
signal action_requested(id: StringName)
const Hud=preload("res://hud.gd")
const OPTIONS:={
	&"player_survive":"عدم موت اللاعب",
	&"stamina":"تحمّل غير محدود",
	&"mana":"مانا غير محدودة",
	&"cooldown":"إلغاء انتظار القدرة",
	&"enemy_survive":"عدم موت الأعداء",
	&"enemy_attacks":"تعطيل هجمات الأعداء",
	&"enemy_motion":"إيقاف حركة الأعداء",
	&"poise_debug":"عرض التوازن والذكاء",
}
var _overlay: ColorRect
var _status: Label
var _poise_card: Panel
var _poise_label: Label
var _buttons: Dictionary={}
var _action_buttons: Array[Button]=[]
var _grant_button: Button
var _horse_button: Button
var _momentum_button: Button

var legacy_destinations := true

func _ready() -> void:
	layer=41
	var skin: Hud=get_parent().hud
	_overlay=ColorRect.new()
	_overlay.color=skin.appearance.overlay(Color("#07100cbb"))
	_overlay.mouse_filter=Control.MOUSE_FILTER_STOP
	_overlay.layout_direction=Control.LAYOUT_DIRECTION_LTR
	add_child(_overlay)
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel:=skin._panel(_overlay,Rect2(49,10,542,340),Hud.PANEL,Hud.BRASS)
	skin._label(panel,Rect2(114,6,414,25),"كارلوس · لوحة أدوات الاختبار",18,Hud.GOLD,HORIZONTAL_ALIGNMENT_CENTER)
	_action_buttons.append(skin._button(panel,Rect2(10,7,100,25),"إغلاق · F8",func(): action_requested.emit(&"close")))
	skin._rect(panel,Rect2(10,36,522,1),Hud.EDGE)
	skin._label(panel,Rect2(278,40,252,21),"الشخصية",13,Hud.GOLD,HORIZONTAL_ALIGNMENT_CENTER)
	skin._label(panel,Rect2(12,40,252,21),"وحوش المنطقة",13,Hud.GOLD,HORIZONTAL_ALIGNMENT_CENTER)
	var i:=0
	for id in OPTIONS:
		var column:=278 if i<4 else 12
		var line:=i if i<4 else i-4
		var button:=skin._button(panel,Rect2(column,64+line*28,252,25),OPTIONS[id],func(): option_requested.emit(id))
		_buttons[id]=button
		i+=1
	skin._rect(panel,Rect2(10,180,522,1),Hud.EDGE)
	if legacy_destinations:
		skin._label(panel,Rect2(12,183,518,20),"تنقّل سريع",13,Hud.GOLD,HORIZONTAL_ALIGNMENT_CENTER)
	var destinations:=[ [&"village","القرية"],[&"entrance","داخل الكهف"],[&"goblin","الكوبلن"],[&"archer","الرامي"],[&"guardian","حارس الصخر"] ]
	for index in (destinations.size() if legacy_destinations else 0):
		var id: StringName=destinations[index][0]
		var x:=12+(index%3)*174
		var y:=207+floori(float(index)/3.0)*28.0
		_action_buttons.append(skin._button(panel,Rect2(x,y,170,25),destinations[index][1],func(): action_requested.emit(id)))
	_action_buttons.append(skin._button(panel,Rect2(360,235,170,25),"إحياء أعداء المنطقة",func(): action_requested.emit(&"revive")))
	_action_buttons.append(skin._button(panel,Rect2(12,273,125,28),"إلغاء كل الخيارات",func(): action_requested.emit(&"reset")))
	_grant_button=skin._button(panel,Rect2(143,273,125,28),"إضافة أسلحة الاختبار",func(): action_requested.emit(&"grant_weapons"))
	_action_buttons.append(_grant_button)
	_horse_button=skin._button(panel,Rect2(274,273,125,28),"الحصول على الحصان",func(): action_requested.emit(&"grant_horse"))
	_action_buttons.append(_horse_button)
	_horse_button.visible = legacy_destinations
	_momentum_button=skin._button(panel,Rect2(405,273,125,28),"القدرة: مؤقت",func(): action_requested.emit(&"momentum"))
	_action_buttons.append(_momentum_button)
	var arcana_actions: Array=[ [&"arcana_kit","السحر + خانة تعزيز"], [&"arcana_slots","فتح ثلاث خانات"], [&"arcana_cycle","تغيير الخانة الأولى"] ]
	for index in arcana_actions.size():
		var id: StringName=arcana_actions[index][0]
		_action_buttons.append(skin._button(panel,Rect2(12+174*index,303,170,19),arcana_actions[index][1],func(): action_requested.emit(id)))
	_status=skin._label(panel,Rect2(12,323,518,17),"",11,Hud.MUTED,HORIZONTAL_ALIGNMENT_CENTER)
	_status.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	var readout:=Control.new()
	readout.mouse_filter=Control.MOUSE_FILTER_IGNORE
	add_child(readout)
	_poise_card=skin._panel(readout,Rect2(8,224,306,86),Hud.PANEL,Hud.BRASS)
	_poise_label=skin._label(_poise_card,Rect2(8,4,290,78),"",11,Hud.GOLD,HORIZONTAL_ALIGNMENT_CENTER)
	_poise_label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	_poise_card.hide()
	_overlay.hide()

func show_poise_readout(enabled: bool,message: String) -> void:
	_poise_card.visible=enabled
	if enabled and _poise_label.text!=message: _poise_label.text=message

func is_open() -> bool:
	return is_instance_valid(_overlay) and _overlay.visible

func open() -> void:
	_overlay.show()

func close() -> void:
	_overlay.hide()

func refresh(options: Dictionary,message: String,busy:=false) -> void:
	for id in _buttons:
		var button: Button=_buttons[id]
		var enabled: bool=options.get(id,false)
		button.text=OPTIONS[id]+(" · مفعّل" if enabled else " · متوقف")
		button.add_theme_color_override("font_color",Color("#b6e69a") if enabled else Hud.GOLD)
		button.disabled=busy
	for button in _action_buttons: button.disabled=busy
	var momentum: bool=get_parent().combat.momentum.enabled
	_momentum_button.text="القدرة: زخم" if momentum else "القدرة: مؤقت"
	_momentum_button.add_theme_color_override("font_color",Color("#b6e69a") if momentum else Hud.GOLD)
	_status.text=message
