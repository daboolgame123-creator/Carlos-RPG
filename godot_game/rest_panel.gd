extends CanvasLayer
const Hud = preload("res://hud.gd")
const Journey = preload("res://journey_state.gd")
var overlay: ColorRect
var title: Label
var _line: Label
var _offer: Label
var _reason: Label
var _travel: Button
var _pouch: Button
var _level_button: Button
var _quoted_level := 0
var _quoted_cost := 0
var _confirm_level := false
var _ready_buttons: Array[Button] = []

func _ready() -> void:
	layer=35
	var skin: Hud=get_parent().hud
	overlay=ColorRect.new()
	overlay.color=skin.appearance.overlay(Color("#07100ccf"))
	overlay.mouse_filter=Control.MOUSE_FILTER_STOP
	add_child(overlay)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel:=skin._panel(overlay,Rect2(150,38,340,283),Hud.PANEL,Hud.BRASS)
	title=skin._label(panel,Rect2(10,8,320,27),"موقد",17,Hud.GOLD,HORIZONTAL_ALIGNMENT_CENTER)
	_line = skin._label(panel, Rect2(12, 36, 316, 29), "", 11, Hud.TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	_offer = skin._label(panel, Rect2(12, 68, 316, 22), "", 12, Hud.GOLD, HORIZONTAL_ALIGNMENT_CENTER)
	_reason = skin._label(panel, Rect2(12, 92, 316, 20), "", 11, Hud.TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	var g=get_parent()
	_ready_buttons.append(skin._button(panel,Rect2(12,116,316,25),"استرح واحفظ",func(): g._rest_here(); refresh()))
	_ready_buttons.append(skin._button(panel,Rect2(12,147,153,25),"انتظر الصباح",func(): g._begin_rest_wait(7.0); refresh()))
	_ready_buttons.append(skin._button(panel,Rect2(175,147,153,25),"انتظر المساء",func(): g._begin_rest_wait(19.0); refresh()))
	_pouch=skin._button(panel,Rect2(12,178,153,25),"التجهيز والقدرات",func(): close(); g._toggle_equipment())
	_level_button = skin._button(panel, Rect2(175,178,153,25), "", _request_level)
	_travel=skin._button(panel,Rect2(12,209,316,25),"سفر فوري",func(): g._travel_to_rest(g._other_rest()); refresh())
	_ready_buttons.append(skin._button(panel, Rect2(12, 239, 153, 27), "الخصائص", func() -> void:
		close()
		if not is_open(): g.progression_panel.toggle()
	))
	skin._button(panel, Rect2(175, 239, 153, 27), "رجوع", close)
	overlay.hide()

func is_open() -> bool: return is_instance_valid(overlay) and overlay.visible
func close() -> void:
	if get_parent()._rest_wait_until>0.0: return
	overlay.hide()

func open() -> void:
	_confirm_level = false
	overlay.show()
	refresh()

func refresh() -> void:
	if not is_open(): return
	var g=get_parent()
	var id: StringName=g._near_rest()
	var wait: bool=g._rest_wait_until>0.0
	title.text="يمر الوقت في العالم…" if wait else g.rest_points().get(id,{}).get("label","نقطة راحة")
	var level: int = g.journey.level()
	var cost: int = g.journey.level_cost()
	var blocker: StringName = g.soul_level_blocker()
	if blocker != &"" or level != _quoted_level or cost != _quoted_cost: _confirm_level = false
	_quoted_level = level
	_quoted_cost = cost
	var discount: int = Journey.price(_quoted_level) - _quoted_cost
	_line.text = "%s\nالأرواح المحمولة %d · نقاط التطوير %d" % [Journey.silver_gold(g.trade.player[&"copper"]),
		g.journey.state.essence, g.progression.attribute_points()]
	_offer.text = "المستوى %d · التالي %d · التكلفة %d روح" % [level, level + 1, cost]
	if blocker == &"level_limit": _offer.text = "المستوى %d · الحد التقني" % level
	if discount > 0 and blocker != &"level_limit": _offer.text += " · خصم %d" % discount
	match blocker:
		&"souls_short": _reason.text = "تحتاج إلى %d روح إضافية." % (cost - g.journey.state.essence)
		&"ranks_covered": _reason.text = "نقاطك الحالية تكفي لكل الرتب المتبقية."
		&"level_limit": _reason.text = "بلغت حد المستويات الحالي."
		&"busy": _reason.text = "الترقية متاحة عند الشعلة أثناء الأمان."
		_: _reason.text = "ستحصل على نقطتي تطوير."
	var other: StringName=g._other_rest()
	_travel.visible = other != &""
	_travel.text="سافر مجانًا إلى "+g.rest_points().get(other,{}).get("label","")
	_travel.disabled=wait or not g.journey.state.visited.has(other)
	_level_button.text = "أكّد الإنفاق" if _confirm_level else "رفع المستوى"
	_level_button.disabled = blocker != &""
	_level_button.tooltip_text = _reason.text
	_pouch.disabled=wait
	for button in _ready_buttons: button.disabled=wait

func _request_level() -> void:
	refresh()
	if _level_button.disabled: return
	if _confirm_level:
		get_parent().buy_soul_level(_quoted_level, _quoted_cost)
		_confirm_level = false
	else:
		_confirm_level = true
	refresh()
