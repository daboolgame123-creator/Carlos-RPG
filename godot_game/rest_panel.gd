extends CanvasLayer
const Hud = preload("res://hud.gd")
const Journey = preload("res://journey_state.gd")
var overlay: ColorRect
var title: Label
var _line: Label
var _travel: Button
var _pouch: Button
var _craft: Button
var _ready_buttons: Array[Button] = []

func _ready() -> void:
	layer=35
	var skin: Hud=get_parent().hud
	overlay=ColorRect.new()
	overlay.color=Color("#07100ccf")
	overlay.mouse_filter=Control.MOUSE_FILTER_STOP
	add_child(overlay)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel:=skin._panel(overlay,Rect2(150,38,340,283),Hud.PANEL,Hud.BRASS)
	title=skin._label(panel,Rect2(10,8,320,27),"موقد",17,Hud.GOLD,HORIZONTAL_ALIGNMENT_CENTER)
	_line=skin._label(panel,Rect2(12,37,316,41),"",12,Hud.TEXT,HORIZONTAL_ALIGNMENT_CENTER)
	var g=get_parent()
	_ready_buttons.append(skin._button(panel,Rect2(12,85,316,25),"استرح واحفظ",func(): g._rest_here(); refresh()))
	_ready_buttons.append(skin._button(panel,Rect2(12,115,153,25),"انتظر الصباح",func(): g._begin_rest_wait(7.0); refresh()))
	_ready_buttons.append(skin._button(panel,Rect2(175,115,153,25),"انتظر المساء",func(): g._begin_rest_wait(19.0); refresh()))
	_pouch=skin._button(panel,Rect2(12,146,153,25),"التجهيز والقدرات",func(): close(); g._toggle_equipment())
	_craft=skin._button(panel,Rect2(175,146,153,25),"قلادة · 4 جوهر",func(): g._buy_essence_pendant(); refresh())
	_travel=skin._button(panel,Rect2(12,177,316,25),"سفر فوري",func(): g._travel_to_rest(g._other_rest()); refresh())
	skin._button(panel,Rect2(12,218,316,28),"رجوع",close)
	overlay.hide()

func is_open() -> bool: return is_instance_valid(overlay) and overlay.visible
func close() -> void:
	if get_parent()._rest_wait_until>0.0: return
	overlay.hide()

func open() -> void:
	overlay.show()
	refresh()

func refresh() -> void:
	if not is_open(): return
	var g=get_parent()
	var id: StringName=g._near_rest()
	var wait: bool=g._rest_wait_until>0.0
	title.text="يمر الوقت في العالم…" if wait else Journey.POINTS.get(id,{}).get("label","نقطة راحة")
	_line.text="%s\nجوهر الأرواح %d" % [Journey.silver_gold(g.trade.player[&"copper"]),g.journey.state.essence]
	var other: StringName=g._other_rest()
	_travel.text="سافر مجانًا إلى "+Journey.POINTS[other].label
	_travel.disabled=wait or not g.journey.state.visited.has(other)
	_craft.disabled=wait or g.journey.state.essence<Journey.ESSENCE_PENDANT or g.hero_kit.state.owned.has(&"pendant")
	_pouch.disabled=wait
	for button in _ready_buttons: button.disabled=wait
