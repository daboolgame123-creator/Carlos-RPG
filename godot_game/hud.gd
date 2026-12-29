extends CanvasLayer
const Feedback = preload("res://operation_feedback.gd")
const Appearance = preload("res://interface_appearance.gd")

signal market_action(action: StringName)
signal resource_requested(resource: StringName)
signal atlas_requested
signal equipment_requested
signal news_requested
signal session_requested
signal guild_requested
signal progression_requested
signal speed_requested
signal mount_requested

const INK := Color("#132720f5")
const PANEL := Color("#172d24")
const INSET := Color("#0c1f18")
const EDGE := Color("#748366")
const BRASS := Color("#b9a46a")
const GOLD := Color("#f0d998")
const TEXT := Color("#e6e9d1")
const MUTED := Color("#bdc9af")
const WORLD_TOAST_Y := 104
const MODAL_TOAST_Y := 327
const MARKET_RESOURCES := {&"iron_ore": "خام", &"grain": "قمح", &"wood": "خشب", &"gel": "هلام", &"hide": "جلود", &"bread": "خبز", &"tools": "أدوات"}
const MARKET_ICONS := {
	&"iron_ore": "res://assets/hud/iron.png",
	&"grain": "res://assets/hud/wheat.png",
	&"wood": "res://assets/hud/wood.png",
	&"gel": "res://assets/hud/gel.png",
	&"hide": "res://assets/hud/hide.png",
	&"bread": "res://assets/hud/bread.svg",
	&"tools": "res://assets/hud/tools.svg",
}

var appearance := Appearance.new()
var legacy_world_panels := true
var compact_gameplay := true

var _font := SystemFont.new()
var _root: Control
var _chrome: Control
var _help_card: Panel
var _arcana_quick: Panel
var _arcana_buttons: Array[Button]=[]
var controller_mode:=false
var _movement_facing:=false
const PadBindings=preload("res://controller_bindings.gd")
var _controller_bindings: Dictionary=PadBindings.DEFAULT.duplicate()
var _help_rows: Array[Label]=[]
const KEY_HELP: Array[String]=["WASD / الأسهم · حركة","Shift · جري     E · تفاعل","زر أيسر أو Space · هجوم","1–5 · تجهيز عائلة مملوكة","T · الحديث مع بعض السكان","زر أيمن أو V · مراوغة","F · صد أمامي بالسيف","Q · قدرة السلاح المجهز","Z · شرارة    X · ترميم","7–9 · التعزيزات المجهزة","I · حقيبة   M · أطلس ودفتر","F3 · الأداء    F5 · حفظ","F7 · الجودة    F11 · ملء الشاشة    F1 · دليل"]
var _dock_buttons: Dictionary[StringName, Button] = {}
var _place: Label
var _clock: Label
var _health: ProgressBar
var _health_number: Label
var _stamina_bar: ProgressBar
var _mana_bar: ProgressBar
var _stamina_number: Label
var _mana_number: Label
var _dodge_card: Panel
var _slice_combat_focus := true
var _dodge_label: Label
var _guard_label: Label
var _guard_card: Panel
var _momentum_caption: Label
var _arcana_caption: Label
var _arcana_card: Panel
var _special_card: Panel
var _special_label: Label
var _special_bar: ProgressBar
var _balance: Label
var _goods: Label
var _weapon: Label
var _player_name: Label
var _experience: ProgressBar
var _soul_card: Panel
var _soul_label: Label
var _soul_gain_card: Panel
var _soul_gain_label: Label
var _soul_gain_timer: Timer
var _carried_souls := -1
var _recent_soul_gain := 0
const SOUL_TINT := Color("#a3e6d7")
var _level := 1
var _speed_button: Button

func show_speed(rate: int) -> void:
	_speed_button.text = "×%d" % rate
var _copper := 0
var _ore := 0
var _hint_card: Panel
var _hint: Label
var _discovery_card: Panel
var _discovery: Label
var _discovery_time := 0.0
var _pending_discovery := ""
var _toast_card: Panel
var _toast: Label
var _toast_timer: Timer
var _modal_toast:=false
var _inspection_toast := false
var _pickup_receipt := false
var _market: ColorRect
var _market_title: Label
var _market_item: Label
var _merchant_title: Label
var _item_icon: TextureRect
var _merchant_stock: Label
var _resource_buttons: Dictionary[StringName, Button] = {}
var _item_name := "خام"
var _buyer_name := "عادل"
var _player_stock: Label
var _buyer_status: Label
var _offer_status: Label
var _buy_button: Button
var _list_button: Button
var _cancel_button: Button
var _performance_card: Panel
var _performance: Label


func _ready() -> void:
	layer = 10
	add_to_group(&"operation_feedback")
	_font.font_names = PackedStringArray(["Tahoma", "Noto Sans Arabic", "Segoe UI", "DejaVu Sans"])
	_root = Control.new()
	add_child(_root)
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.layout_direction = Control.LAYOUT_DIRECTION_LTR
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST if appearance.theme == null else CanvasItem.TEXTURE_FILTER_LINEAR

	_chrome = Control.new()
	_chrome.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_chrome)
	_chrome.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_status()
	_build_controls()
	if legacy_world_panels: _build_market()
	_build_toast()


func show_resources(stamina: float,mana: float,caps:=Vector2(100,100)) -> void:
	_stamina_bar.max_value=caps.x
	_mana_bar.max_value=caps.y
	_stamina_bar.value=stamina
	_mana_bar.value=mana
	var stamina_text:="%d / %d" % [floori(stamina+0.000001),int(caps.x)]
	var mana_text:="%d / %d" % [floori(mana+0.000001),int(caps.y)]
	if _stamina_number.text!=stamina_text: _stamina_number.text=stamina_text
	if _mana_number.text!=mana_text: _mana_number.text=mana_text

func _pad_key(action: StringName) -> String:
	return PadBindings.label_for(_controller_bindings,action)

func set_controller_bindings(data: Dictionary) -> void:
	if not PadBindings.valid(data): return
	_controller_bindings=data.duplicate()
	_refresh_controller_help()

func set_controller_aim_mode(movement_facing: bool) -> void:
	_movement_facing=movement_facing
	_refresh_controller_help()

func set_controller_mode(enabled: bool) -> void:
	if controller_mode==enabled: return
	controller_mode=enabled
	_refresh_controller_help()

func _refresh_controller_help() -> void:
	var lines: Array[String]=KEY_HELP.duplicate()
	if controller_mode:
		lines=[
			"العصا اليسرى · حركة وتوجيه" if _movement_facing else "العصا اليسرى · حركة",
			"العصا اليمنى · أولوية التصويب" if _movement_facing else "العصا اليمنى · تصويب",
			"%s · هجوم     %s · قدرة"%[_pad_key(&"attack"),_pad_key(&"special")],
			"%s · مراوغة    %s · صد"%[_pad_key(&"dodge"),_pad_key(&"guard")],
			"%s · جري (اضغط باستمرار)"%_pad_key(&"run"),
			"%s · تفاعل     %s · حديث"%[_pad_key(&"interact"),_pad_key(&"talk")],
			"%s · حقيبة    %s · أطلس"%[_pad_key(&"equipment"),_pad_key(&"atlas")],
			"%s / %s · تبديل سلاح"%[_pad_key(&"previous_weapon"),_pad_key(&"next_weapon")],
			"%s / %s · تطور / حصان"%[_pad_key(&"progression"),_pad_key(&"mount")],
			"%s · قائمة السحر والتعزيزات"%_pad_key(&"quick_menu"),
			"A · استخدام    B · رجوع",
			"الأطلس · خريطة ودفتر الاكتشافات",
			"Menu · قائمة التوقف",
		]
	if not legacy_world_panels:
		if controller_mode:
			lines[5] = "%s · تفاعل" % _pad_key(&"interact")
			lines[8] = "%s · تطوّر" % _pad_key(&"progression")
			lines[9] = "%s · أدوات اللعب" % _pad_key(&"quick_menu")
		else:
			lines[4] = "C · تطوّر الشخصية"
			lines[11] = "F5 · حفظ    F10 · استعادة"
	for i in _help_rows.size(): _help_rows[i].text=lines[i]
	if _dock_buttons.is_empty(): return
	_dock_buttons[&"equipment"].tooltip_text="الحقيبة والعتاد · "+(_pad_key(&"equipment") if controller_mode else "I")+"\n"+_goods.text
	_dock_buttons[&"atlas"].tooltip_text=("أطلس الطريق · " if legacy_world_panels else "الخريطة · ")+(_pad_key(&"atlas") if controller_mode else "M")
	if legacy_world_panels:
		_dock_buttons[&"guild"].tooltip_text="النقابة · "+(_pad_key(&"quick_menu") if controller_mode else "G")
		_dock_buttons[&"news"].tooltip_text="أخبار السوق · "+(_pad_key(&"quick_menu") if controller_mode else "N")
	_dock_buttons[&"session"].tooltip_text="الحفظ والقائمة · "+("Menu" if controller_mode else "Esc")
	_dock_buttons[&"progression"].tooltip_text="تطور الشخصية · "+(_pad_key(&"progression") if controller_mode else "C")
	if legacy_world_panels:
		_dock_buttons[&"mount"].tooltip_text="الحصان والتنقل · "+(_pad_key(&"mount") if controller_mode else "H")
		if not compact_gameplay:
			_dock_buttons[&"mount"].text=_pad_key(&"mount").replace("D-pad ","D") if controller_mode else "H"


func set_slice_combat_focus(value: bool) -> void:
	_slice_combat_focus = value

func show_dodge(active: bool, affordable:=true) -> void:
	if compact_gameplay: return
	_dodge_card.visible=true
	_dodge_card.modulate.a=1.0 if _slice_combat_focus or active or not affordable else 0.68
	# No timer or countdown: only the action and whether stamina can fund it.
	var key:=_pad_key(&"dodge") if controller_mode else "V"
	var caption := ("مراوغة · " if affordable else "تحمّل قليل · ")+key
	if active: caption="مراوغة · حركة"
	if _dodge_label.text!=caption: _dodge_label.text=caption

func show_sword_guard(sword: bool, active: bool, broken: bool, affordable:=true) -> void:
	if compact_gameplay: return
	_guard_card.visible=sword
	_guard_card.modulate.a=1.0 if _slice_combat_focus or active or broken or not affordable else 0.68
	if not sword: return
	var key:=_pad_key(&"guard") if controller_mode else "F"
	var caption := "صد "+key+" · جاهز" if affordable else "تحمّل قليل · "+key
	if active: caption="صد · مستمر"
	elif broken: caption="انكسر الدفاع"
	if _guard_label.text!=caption: _guard_label.text=caption

func show_hammer_brace(active: bool,ready: bool,affordable: bool) -> void:
	if compact_gameplay: return
	_guard_card.visible=true
	_guard_card.modulate.a=1.0 if _slice_combat_focus or active or not ready or not affordable else 0.68
	var key:=_pad_key(&"guard") if controller_mode else "F"
	var caption: String="ثبات "+key+" · جاهز"
	if active: caption="ثبات · اعتراض"
	elif not ready: caption="ثبات · تعافٍ"
	elif not affordable: caption="تحمّل قليل · "+key
	if _guard_label.text!=caption: _guard_label.text=caption

func show_spear_intercept(active: bool,ready: bool,affordable: bool) -> void:
	if compact_gameplay: return
	_guard_card.visible=true
	_guard_card.modulate.a=1.0 if _slice_combat_focus or active or not ready or not affordable else 0.68
	var key:=_pad_key(&"guard") if controller_mode else "F"
	var caption: String="اعتراض "+key+" · جاهز"
	if active: caption="رمح · ثبات"
	elif not ready: caption="اعتراض · تعافٍ"
	elif not affordable: caption="تحمّل قليل · "+key
	if _guard_label.text!=caption: _guard_label.text=caption

func show_dagger_step(active: bool,ready: bool,affordable: bool) -> void:
	if compact_gameplay: return
	_guard_card.visible=true
	_guard_card.modulate.a=1.0 if _slice_combat_focus or active or not ready or not affordable else 0.68
	var key:=_pad_key(&"guard") if controller_mode else "F"
	var caption: String="مناورة "+key+" · جاهزة"
	if active: caption="مناورة · خطوة جانبية"
	elif not ready: caption="مناورة · تعافٍ"
	elif not affordable: caption="تحمّل قليل · "+key
	if _guard_label.text!=caption: _guard_label.text=caption

func show_special(title: String,active: bool,cooldown: float,maximum: float,affordable:=true,momentum:=-1) -> void:
	if compact_gameplay: return
	# The compact world-space view owns momentum presentation. Do not
	# duplicate it in the HUD; conventional timer presentation is unchanged.
	var key:=_pad_key(&"special") if controller_mode else "Q"
	var caption_momentum:=""
	if momentum>=0 and not title.is_empty():
		if active: caption_momentum="قدرة السلاح قيد التنفيذ · "+key
		elif momentum<100: caption_momentum="الزخم %d%% · إصابات عادية" % momentum
		elif not affordable: caption_momentum="الزخم ممتلئ · التحمّل غير كافٍ"
		else: caption_momentum="قدرة السلاح جاهزة · "+key
	_momentum_caption.get_parent().visible=not caption_momentum.is_empty() and (_slice_combat_focus or active or momentum>=100)
	if _momentum_caption.text!=caption_momentum: _momentum_caption.text=caption_momentum
	_special_card.visible=not title.is_empty() and momentum<0 and (_slice_combat_focus or active or cooldown>0.0 or not affordable)
	if not _special_card.visible: return
	_special_bar.value=1.0-clampf(cooldown/maximum,0.0,1.0)
	var caption := ((_pad_key(&"special")+" · ") if controller_mode else "Q · ")+title+" · "+(("جاهزة" if affordable else "تحمّل قليل") if cooldown<=0.0 else ("تهيئة" if active else "استعادة"))
	if _special_label.text!=caption: _special_label.text=caption


func show_status(hp: int, max_hp: int, copper: int, ore: int) -> void:
	_health.max_value = max_hp
	_health.value = hp
	_health_number.text = "%d / %d" % [hp, max_hp]
	_copper = copper
	_ore = ore
	_update_balance()


func show_goods(summary: String) -> void:
	_goods.text = summary
	_dock_buttons[&"equipment"].tooltip_text = "الحقيبة والعتاد · "+(_pad_key(&"equipment") if controller_mode else "I")+"\n"+summary
	_update_balance()


func _update_balance() -> void:
	_balance.text = "نحاس %d" % _copper


func show_weapon(title: String) -> void:
	_weapon.text = "%s · م%d" % [title, _level]

func show_progression(character_name: String, track: Dictionary, souls := -1) -> void:
	_level = track.level
	_player_name.text = "%s · %d" % [character_name, track.level]
	_experience.visible = souls < 0
	show_soul_balance(souls)
	if souls >= 0:
		_player_name.tooltip_text = "%s · المستوى %d · الأرواح المحمولة %d" % [character_name, track.level, souls]
		return
	_player_name.tooltip_text = "%s · المستوى %d · الخبرة %d / %d · التطور %s" % [character_name, track.level, track.xp, track.needed,_pad_key(&"progression") if controller_mode else "C"]
	_experience.max_value = track.needed
	_experience.value = track.xp
	_experience.tooltip_text = "الخبرة %d / %d" % [track.xp, track.needed]

func show_soul_balance(souls: int) -> void:
	if _carried_souls == souls: return
	if souls < _carried_souls: _clear_soul_gain()
	_carried_souls = souls
	_soul_card.visible = souls >= 0
	_soul_label.text = "الأرواح %d" % souls if souls >= 0 else ""

func show_soul_gain(amount: int) -> void:
	if amount <= 0 or _carried_souls < 0: return
	_recent_soul_gain += amount
	_soul_gain_label.text = "\u2066+%d\u2069 روح" % _recent_soul_gain
	_soul_gain_card.show()
	_soul_gain_timer.start()

func _clear_soul_gain() -> void:
	_recent_soul_gain = 0
	_soul_gain_card.hide()
	_soul_gain_timer.stop()

func show_place(place: String, day: int, time: String) -> void:
	_place.text = place
	_clock.text = "اليوم %d   ·   %s" % [day, time]


func set_hint(message: String) -> void:
	_hint.text = message
	_hint_card.visible = not is_market_open() and not _help_card.visible and not message.is_empty()


func notify_discovery(title: String) -> void:
	_pending_discovery = title

func update_discovery(delta: float, quiet: bool) -> void:
	if not quiet or is_market_open() or _help_card.visible or _toast_card.visible:
		_discovery_card.hide()
		_discovery_time = 0.0
		return
	_discovery_time = maxf(0.0, _discovery_time - delta)
	if _discovery_time <= 0.0 and not _pending_discovery.is_empty():
		_discovery.text = _pending_discovery
		_pending_discovery = ""
		_discovery_time = 2.1
	_discovery_card.visible = _discovery_time > 0.0

func notify(message: String, interrupt := false) -> void:
	if _pickup_receipt and _toast_card.visible and not interrupt: return
	_show_notice(message, false)

func notify_pickup(message: String) -> void:
	_show_notice(message, true)

func _show_notice(message: String, pickup: bool) -> void:
	_pickup_receipt = pickup
	_toast.text = message
	_toast.tooltip_text = message
	_position_toast()
	_toast_card.show()
	var brief := compact_gameplay and not _modal_toast and not is_market_open()
	_toast_timer.start((1.5 if pickup else 2.0) if brief else (1.8 if pickup else 3.2))

func reject(code: StringName) -> void:
	notify(Feedback.message(code), true)


func is_market_open() -> bool:
	return is_instance_valid(_market) and _market.visible


func open_market() -> void:
	if _market == null: return
	_hint_card.hide()
	_market.show()
	_position_toast()


func close_market() -> void:
	if _market == null: return
	_market.hide()
	_position_toast()
	set_hint(_hint.text)


func configure_market(title: String, item_name: String, merchant_name: String, buyer_name: String,
	item_icon: Texture2D, resource: StringName = &"iron_ore"
) -> void:
	_market_title.text = title
	_market_item.text = item_name
	_merchant_title.text = "مخزون %s" % merchant_name
	_item_icon.texture = item_icon if item_icon != null else load(MARKET_ICONS[resource])
	_item_name = item_name
	_buyer_name = buyer_name
	for id: StringName in _resource_buttons:
		_resource_buttons[id].set_pressed_no_signal(id == resource)


func show_market(
	merchant_ore: int, copper: int, ore: int, has_offer: bool,
	buyer_copper: int, buy_price: int, offer_price: int
) -> void:
	_merchant_stock.text = str(merchant_ore)
	_player_stock.text = "%d وحدة  ·  %d نحاس" % [ore, copper]
	_buyer_status.text = "رصيد %s  ·  %d نحاس" % [_buyer_name, buyer_copper]
	if has_offer:
		if buyer_copper >= offer_price:
			_buyer_status.text = "انتظر وصول %s إلى السوق." % _buyer_name
		else:
			_buyer_status.text = "%s لا يملك ثمن العرض. يمكنك إلغاؤه." % _buyer_name
	_offer_status.text = "العرض يحجز وحدة من «%s»." % _item_name if has_offer else "لا يوجد عرض لهذه السلعة."
	_buy_button.text = "اشترِ بـ %d نحاس" % buy_price
	_list_button.text = "اعرض بـ %d نحاس" % offer_price
	Feedback.button(_buy_button, &"stock" if merchant_ore < 1 else (&"funds" if copper < buy_price else &""))
	Feedback.button(_list_button, &"offer_exists" if has_offer else (&"stock" if ore < 1 else &""))
	Feedback.button(_cancel_button, &"" if has_offer else &"no_offer")


func show_performance(report: String) -> void:
	_performance.text = report
	_performance_card.visible = not report.is_empty()


func _position_toast() -> void:
	var market_open := is_market_open()
	var compact := _inspection_toast and not market_open
	if compact_gameplay and not market_open and not _modal_toast:
		_toast_card.position = Vector2(214, 8)
		_toast_card.size = Vector2(212, 17)
		_toast.position = Vector2(5, 0)
		_toast.size = Vector2(202, 17)
		_toast.add_theme_font_size_override("font_size", 9)
		return
	_toast_card.position.x = 136
	_toast_card.size.x = 368
	_toast.position.x = 7
	_toast.size.x = 354
	_toast.add_theme_font_size_override("font_size", 11)
	_toast_card.position.y = 1 if compact else (305 if market_open else (MODAL_TOAST_Y if _modal_toast else WORLD_TOAST_Y))
	_toast_card.size.y = 16 if compact else 24
	_toast.position.y = 0 if compact else 1
	_toast.size.y = 16 if compact else 22

func set_modal_active(active: bool, inspection := false) -> void:
	_modal_toast=active
	_inspection_toast = inspection
	_position_toast()
	if _chrome.visible == active:
		_chrome.visible = not active
	if active:
		close_help()

func toggle_help() -> void:
	_help_card.visible = not _help_card.visible
	set_hint(_hint.text)

func close_help() -> bool:
	if not _help_card.visible:
		return false
	_help_card.hide()
	set_hint(_hint.text)
	return true

func _build_status() -> void:
	var location := _panel(_chrome, Rect2(8, 8, 145, 37))
	_rect(location, Rect2(139, 6, 2, 25), BRASS)
	_place = _label(location, Rect2(7, 3, 126, 17), "", 12, GOLD)
	_clock = _label(location, Rect2(7, 20, 97, 14), "", 9, MUTED)
	_discovery_card = _panel(_chrome, Rect2(8, 47 if compact_gameplay else 79, 176, 17 if compact_gameplay else 19), INK, EDGE, false)
	_discovery_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_discovery = _label(_discovery_card, Rect2(5, 0, 166, _discovery_card.size.y), "", 9 if compact_gameplay else 10, MUTED)
	_discovery.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_discovery_card.hide()
	_speed_button = _button(location, Rect2(108, 20, 30, 14), "×1", func() -> void: speed_requested.emit())
	_speed_button.add_theme_font_size_override("font_size", 9)
	_speed_button.text_direction = Control.TEXT_DIRECTION_LTR
	_speed_button.tooltip_text = "زمن العالم ×1 / ×2 / ×4؛ حركة اللاعب والقتال والسهام تبقى طبيعية."

	_guard_card=_panel(_chrome,Rect2(222,8,110,28))
	_guard_card.mouse_filter=Control.MOUSE_FILTER_IGNORE
	_guard_label=_label(_guard_card,Rect2(5,6,100,16),"صد F · جاهز",10,GOLD,HORIZONTAL_ALIGNMENT_CENTER)
	_dodge_card = _panel(_chrome, Rect2(338, 8, 110, 28))
	_dodge_card.mouse_filter=Control.MOUSE_FILTER_IGNORE
	_dodge_label=_label(_dodge_card,Rect2(5,6,100,16),"مراوغة · V",10,GOLD,HORIZONTAL_ALIGNMENT_CENTER)
	_special_card=_panel(_chrome,Rect2(244,41,204,28))
	_special_card.mouse_filter=Control.MOUSE_FILTER_IGNORE
	_special_label=_label(_special_card,Rect2(5,2,194,15),"",10,GOLD,HORIZONTAL_ALIGNMENT_CENTER)
	_special_bar=ProgressBar.new()
	_special_card.add_child(_special_bar)
	_special_bar.max_value=1.0
	_special_bar.step=0.0
	_special_bar.value=1.0
	_special_bar.show_percentage=false
	_special_bar.mouse_filter=Control.MOUSE_FILTER_IGNORE
	_special_bar.add_theme_stylebox_override("background",_style(INSET,INSET,false))
	_special_bar.add_theme_stylebox_override("fill",_style(GOLD,GOLD,false))
	# Set geometry after removing the default percent label/minimum size.
	_special_bar.position=Vector2(6,19)
	_special_bar.size=Vector2(192,4)
	var momentum_card:=_panel(_chrome,Rect2(244,41,204,21))
	momentum_card.mouse_filter=Control.MOUSE_FILTER_IGNORE
	_momentum_caption=_label(momentum_card,Rect2(4,2,196,17),"",10,GOLD,HORIZONTAL_ALIGNMENT_CENTER)
	momentum_card.hide()
	_arcana_card=_panel(_chrome,Rect2(8,327,336,23),INK,EDGE)
	_arcana_card.mouse_filter=Control.MOUSE_FILTER_IGNORE
	_arcana_caption=_label(_arcana_card,Rect2(4,2,328,19),"",10,TEXT,HORIZONTAL_ALIGNMENT_CENTER)
	_arcana_card.hide()
	var player := _panel(_chrome, Rect2(454, 8, 178, 91))
	if appearance.theme == null:
		_icon(player, Rect2(144, 5, 28, 28), load("res://assets/hud/avatar.png"))
	_player_name = _label(player, Rect2(73, 4, 65 if appearance.theme == null else 96, 16), "كارلوس · 1", 10, GOLD)
	_player_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_player_name.mouse_filter = Control.MOUSE_FILTER_STOP
	_health_number = _label(player, Rect2(8, 4, 62, 16), "", 10, TEXT, HORIZONTAL_ALIGNMENT_LEFT)
	_health_number.text_direction = Control.TEXT_DIRECTION_LTR
	_health = ProgressBar.new()
	player.add_child(_health)
	_health.show_percentage = false
	_health.fill_mode = ProgressBar.FILL_END_TO_BEGIN
	_health.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_health.add_theme_stylebox_override("background", _style(INSET, Color("#3f513d"), false))
	_health.add_theme_stylebox_override("fill", _style(Color("#be765b"), Color("#dfa780"), false))
	_health.position = Vector2(8, 23)
	_health.size = Vector2(130, 6)
	_experience = ProgressBar.new()
	player.add_child(_experience)
	_experience.show_percentage = false
	_experience.fill_mode = ProgressBar.FILL_END_TO_BEGIN
	_experience.add_theme_stylebox_override("background", _style(INSET, INSET, false))
	_experience.add_theme_stylebox_override("fill", _style(GOLD, GOLD, false))
	_experience.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_experience.position = Vector2(8, 30)
	_experience.size = Vector2(130, 2)
	_label(player,Rect2(8,33,90,14),"التحمّل",10,Color("#a7cd83"),HORIZONTAL_ALIGNMENT_LEFT)
	_stamina_number=_label(player,Rect2(106,33,64,14),"100 / 100",9,TEXT,HORIZONTAL_ALIGNMENT_RIGHT)
	_stamina_number.text_direction=Control.TEXT_DIRECTION_LTR
	_stamina_bar=_resource_bar(player,Vector2(8,47),Color("#79ac61"))
	_label(player,Rect2(8,51,98,14),"الطاقة السحرية",10,Color("#9abbef"),HORIZONTAL_ALIGNMENT_LEFT)
	_mana_number=_label(player,Rect2(106,51,64,14),"100 / 100",9,TEXT,HORIZONTAL_ALIGNMENT_RIGHT)
	_mana_number.text_direction=Control.TEXT_DIRECTION_LTR
	_mana_bar=_resource_bar(player,Vector2(8,65),Color("#638cc7"))
	_balance = _label(player, Rect2(73, 72, 98, 16), "", 11, GOLD)
	_weapon = _label(player, Rect2(8, 72, 61, 16), "", 10, TEXT, HORIZONTAL_ALIGNMENT_LEFT)
	_goods = Label.new()
	player.add_child(_goods)
	_goods.hide()

	_soul_card = _panel(_chrome, Rect2(516, 101, 116, 21), INK, SOUL_TINT)
	_soul_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_soul_label = _label(_soul_card, Rect2(5, 2, 106, 17), "", 11, SOUL_TINT)
	_soul_card.hide()
	_soul_gain_card = _panel(_chrome, Rect2(541, 125, 91, 18), INK, EDGE)
	_soul_gain_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_soul_gain_label = _label(_soul_gain_card, Rect2(4, 1, 83, 16), "", 10, SOUL_TINT)
	_soul_gain_card.hide()
	_soul_gain_timer = Timer.new()
	_soul_gain_timer.one_shot = true
	_soul_gain_timer.wait_time = 1.35
	_soul_gain_timer.timeout.connect(_clear_soul_gain)
	add_child(_soul_gain_timer)

	_performance_card = _panel(_chrome, Rect2(8, 50, 232, 28))
	_performance = _label(_performance_card, Rect2(6, 3, 220, 22), "", 10, TEXT, HORIZONTAL_ALIGNMENT_LEFT)
	_performance.text_direction = Control.TEXT_DIRECTION_AUTO
	_performance_card.hide()
	if compact_gameplay:
		location.hide()
		player.hide()
		_guard_card.hide()
		_dodge_card.hide()
		_special_card.hide()
		_compact_resource(_health, _health_number, 8, Color("#df846d"))
		_compact_resource(_stamina_bar, _stamina_number, 21, Color("#a6c778"))
		_compact_resource(_mana_bar, _mana_number, 34, Color("#80b0e7"))
		_soul_card.position = Vector2(516, 7)
		_soul_gain_card.position = Vector2(541, 29)
		for card: Panel in [_soul_card, _soul_gain_card]:
			card.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
		for label: Label in [_soul_label, _soul_gain_label]:
			label.add_theme_color_override("font_outline_color", Color("#111c21"))
			label.add_theme_constant_override("outline_size", 4)


func _compact_resource(bar: ProgressBar, value: Label, y: float, tone: Color) -> void:
	bar.reparent(_chrome, false)
	bar.position = Vector2(10, y + 3)
	bar.size = Vector2(106, 6)
	bar.fill_mode = ProgressBar.FILL_BEGIN_TO_END
	var track := StyleBoxFlat.new()
	track.bg_color = Color("#192527cc")
	track.set_corner_radius_all(2)
	var fill := track.duplicate() as StyleBoxFlat
	fill.bg_color = tone
	bar.add_theme_stylebox_override("background", track)
	bar.add_theme_stylebox_override("fill", fill)
	value.reparent(_chrome, false)
	value.position = Vector2(120, y)
	value.size = Vector2(61, 13)
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	value.mouse_filter = Control.MOUSE_FILTER_IGNORE
	value.add_theme_font_size_override("font_size", 9)
	value.add_theme_color_override("font_outline_color", INK)
	value.add_theme_constant_override("outline_size", 2)


func _resource_bar(parent: Control,position: Vector2,tone: Color) -> ProgressBar:
	var bar:=ProgressBar.new()
	parent.add_child(bar)
	bar.max_value=100.0
	bar.step=0.0
	bar.value=100.0
	bar.fill_mode=ProgressBar.FILL_END_TO_BEGIN
	bar.show_percentage=false
	bar.mouse_filter=Control.MOUSE_FILTER_IGNORE
	bar.add_theme_stylebox_override("background",_style(INSET,INSET,false))
	bar.add_theme_stylebox_override("fill",_style(tone,tone,false))
	bar.position=position
	bar.size=Vector2(162,4)
	return bar

func _build_controls() -> void:
	var dock := _panel(_chrome, Rect2(356, 323, 276, 29), INK, EDGE)
	if legacy_world_panels and not compact_gameplay:
		_build_legacy_dock(dock)
	else:
		_text_dock_item(dock, &"equipment", 4, "العتاد", func() -> void: equipment_requested.emit())
		_text_dock_item(dock, &"atlas", 58, "الخريطة", func() -> void: atlas_requested.emit())
		_text_dock_item(dock, &"progression", 112, "التقدّم", func() -> void: progression_requested.emit())
		_text_dock_item(dock, &"session", 166, "الحفظ", func() -> void: session_requested.emit())
		_text_dock_item(dock, &"help", 220, "التحكم", toggle_help)
		_dock_buttons[&"help"].tooltip_text = "اختصارات التحكم · F1"
	_build_help_and_hints()


func _build_legacy_dock(dock: Control) -> void:
	_dock_item(dock, &"equipment", 4, "الحقيبة والعتاد · I", "M4 5H12V14H4Z M6 5V2H10V5 M4 8H12 M7 8V10H9V8", func() -> void: equipment_requested.emit())
	_dock_item(dock, &"atlas", 38, "أطلس الطريق · M", "M2 4L6 2L10 4L14 2V12L10 14L6 12L2 14Z M6 2V12 M10 4V14", func() -> void: atlas_requested.emit())
	_dock_item(dock, &"guild", 72, "النقابة · G", "M3 2H13V8L8 14L3 8Z M5 5L11 10 M11 5L5 10", func() -> void: guild_requested.emit())
	_dock_item(dock, &"news", 106, "أخبار السوق · N", "M4 2H12V13H4Z M6 5H10 M6 8H10 M6 11H9", func() -> void: news_requested.emit())
	_dock_item(dock, &"session", 140, "الحفظ والقائمة · Esc", "M3 4H13 M3 8H13 M3 12H13", func() -> void: session_requested.emit())
	_dock_item(dock, &"progression", 174, "تطور الشخصية وإتقان الأسلحة · C", "M2 12L6 8L9 10L14 3 M10 3H14V7", func() -> void: progression_requested.emit())
	var horse := _button(dock, Rect2(208, 3, 30, 23), "H", func() -> void: mount_requested.emit())
	horse.tooltip_text = "الحصان والتنقل · H"
	_dock_buttons[&"mount"] = horse
	var help := _button(dock, Rect2(242, 3, 30, 23), "?", toggle_help)
	help.tooltip_text = "اختصارات التحكم · F1"
	_dock_buttons[&"help"] = help


func _text_dock_item(parent: Control, id: StringName, x: int, title: String, action: Callable, y := 3) -> void:
	_dock_buttons[id] = _button(parent, Rect2(x, y, 51, 23), title, action)


func _open_guild_from_help() -> void:
	close_help()
	guild_requested.emit()


func _open_news_from_help() -> void:
	close_help()
	news_requested.emit()


func _open_mount_from_help() -> void:
	close_help()
	mount_requested.emit()


func _build_help_and_hints() -> void:
	_arcana_quick=_panel(_chrome,Rect2(354,247,278,70),PANEL,BRASS)
	_label(_arcana_quick,Rect2(6,3,266,17),"السحر والتعزيزات · A للاستخدام",11,GOLD,HORIZONTAL_ALIGNMENT_CENTER)
	var titles:=["شرارة","ترميم","تعزيز 1","تعزيز 2","تعزيز 3"]
	for i in titles.size():
		var index:=i
		var button:=_button(_arcana_quick,Rect2(4+i*54,27,52,30),titles[i],func(): get_parent()._queue_pad_arcana(index))
		_arcana_buttons.append(button)
	_arcana_quick.hide()
	_help_card = _panel(_chrome, Rect2(399, 56, 233, 262) if compact_gameplay else Rect2(399, 83, 233, 235), PANEL, BRASS)
	_label(_help_card, Rect2(8, 4, 196, 16), "التحكم", 12, GOLD)
	for i in KEY_HELP.size():
		_help_rows.append(_label(_help_card,Rect2(8,23+i*16,217,15),KEY_HELP[i],10,TEXT))
	if compact_gameplay:
		if legacy_world_panels:
			_text_dock_item(_help_card, &"guild", 6, "النقابة", _open_guild_from_help, 233)
			_text_dock_item(_help_card, &"news", 62, "الأخبار", _open_news_from_help, 233)
			_text_dock_item(_help_card, &"mount", 118, "الحصان", _open_mount_from_help, 233)
		_speed_button.reparent(_help_card, false)
		_speed_button.position = Vector2(177, 235)
		_speed_button.size = Vector2(48, 19)
	_help_card.hide()
	_refresh_controller_help()

	_hint_card = _panel(_chrome, Rect2(167, 295, 306, 23), INK, BRASS)
	_hint = _label(_hint_card, Rect2(5, 1, 296, 21), "", 11, GOLD, HORIZONTAL_ALIGNMENT_CENTER)
	_hint_card.hide()

func _dock_item(parent: Control, id: StringName, x: int, tooltip: String, path: String, action: Callable) -> void:
	var button := _button(parent, Rect2(x, 3, 30, 23), "", action)
	var image := Image.new()
	var svg := '<svg xmlns="http://www.w3.org/2000/svg" width="16" height="16" viewBox="0 0 16 16"><path d="%s" fill="none" stroke="#f0d998" stroke-width="1.5" stroke-linejoin="miter"/></svg>' % path
	if image.load_svg_from_string(svg) == OK:
		button.icon = ImageTexture.create_from_image(image)
		button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		button.expand_icon = true
		button.add_theme_constant_override("icon_max_width", 16)
	else:
		button.text = {"equipment": "I", "atlas": "M", "guild": "G", "news": "N", "session": "Esc"}.get(str(id), "?")
	button.tooltip_text = tooltip
	_dock_buttons[id] = button

func _build_market() -> void:
	_market = ColorRect.new()
	_market.color = Color("#07100c66")
	_market.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.add_child(_market)
	_market.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_market.hide()

	var panel := _panel(_market, Rect2(140, 76, 360, 208), PANEL, BRASS)
	_icon(panel, Rect2(320, 7, 30, 30), load("res://assets/hud/shop.png"))
	_market_title = _label(panel, Rect2(110, 4, 202, 21), "", 14, GOLD)
	_market_item = _label(panel, Rect2(110, 25, 202, 16), "", 10, MUTED)
	_button(panel, Rect2(10, 9, 83, 24), "إغلاق · Esc", func() -> void: market_action.emit(&"close"))
	_rect(panel, Rect2(10, 43, 340, 1), EDGE)
	var column := 302
	var group := ButtonGroup.new()
	for resource: StringName in MARKET_RESOURCES:
		var tab := _button(panel, Rect2(column, 48, 46, 21), MARKET_RESOURCES[resource],
			func() -> void: resource_requested.emit(resource))
		tab.add_theme_font_size_override("font_size", 10)
		tab.toggle_mode = true
		tab.button_group = group
		tab.set_pressed_no_signal(resource == &"iron_ore")
		_resource_buttons[resource] = tab
		column -= 49

	var dealer := _panel(panel, Rect2(184, 76, 166, 43), INSET, EDGE, false)
	_item_icon = _icon(dealer, Rect2(6, 7, 26, 26), load(MARKET_ICONS[&"iron_ore"]))
	_merchant_title = _label(dealer, Rect2(38, 4, 120, 16), "", 10, MUTED)
	_merchant_stock = _label(dealer, Rect2(38, 21, 120, 17), "", 12, TEXT)
	var bag := _panel(panel, Rect2(10, 76, 166, 43), INSET, EDGE, false)
	_label(bag, Rect2(7, 4, 152, 16), "حقيبتك", 10, MUTED)
	_player_stock = _label(bag, Rect2(7, 21, 152, 17), "", 12, TEXT)

	_offer_status = _label(panel, Rect2(10, 122, 340, 18), "", 11, GOLD)
	_buyer_status = _label(panel, Rect2(10, 141, 340, 24), "", 10, MUTED)
	_buyer_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_cancel_button = _button(panel, Rect2(10, 174, 108, 25), "ألغِ العرض", func() -> void: market_action.emit(&"cancel"))
	_list_button = _button(panel, Rect2(126, 174, 108, 25), "", func() -> void: market_action.emit(&"list"))
	_buy_button = _button(panel, Rect2(242, 174, 108, 25), "", func() -> void: market_action.emit(&"buy"))

func _build_toast() -> void:
	var foreground := CanvasLayer.new()
	foreground.layer = 50
	add_child(foreground)
	var host := Control.new()
	foreground.add_child(host)
	host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	host.layout_direction = Control.LAYOUT_DIRECTION_LTR
	_toast_card = _panel(host, Rect2(136, WORLD_TOAST_Y, 368, 24), INK, BRASS)
	_toast_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast = _label(
		_toast_card, Rect2(7, 1, 354, 22), "", 11, GOLD, HORIZONTAL_ALIGNMENT_CENTER
	)
	_toast.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_toast_card.hide()
	_toast_timer = Timer.new()
	_toast_timer.one_shot = true
	_toast_timer.wait_time = 3.2
	_toast_timer.timeout.connect(_toast_card.hide)
	add_child(_toast_timer)


func _key(parent: Control, x: int, key_width: int, key: String, verb: String) -> void:
	var cap := _panel(parent, Rect2(x, 7, key_width, 20), Color("#314638"), EDGE, false)
	var symbol := _label(
		cap, Rect2(0, 0, key_width, 19), key, 11, GOLD, HORIZONTAL_ALIGNMENT_CENTER
	)
	symbol.text_direction = Control.TEXT_DIRECTION_LTR
	_label(
		parent, Rect2(x + key_width + 4, 5, 38, 23), verb, 11, MUTED, HORIZONTAL_ALIGNMENT_LEFT
	)


func _button(parent: Control, bounds: Rect2, title: String, on_press: Callable) -> Button:
	var button := Button.new()
	parent.add_child(button)
	button.position = bounds.position
	button.size = bounds.size
	button.text = title
	button.text_direction = Control.TEXT_DIRECTION_RTL
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.add_theme_font_override("font", _font)
	button.add_theme_font_size_override("font_size", 12)
	button.add_theme_color_override("font_color", GOLD)
	button.add_theme_color_override("font_hover_color", Color("#fff2c7"))
	button.add_theme_color_override("font_pressed_color", Color("#fff2c7"))
	button.add_theme_color_override("font_disabled_color", Color("#879182"))
	button.add_theme_stylebox_override("normal", _style(Color("#2a4332"), EDGE, false))
	button.add_theme_stylebox_override("hover", _style(Color("#465235"), GOLD, false))
	button.add_theme_stylebox_override("pressed", _style(Color("#39412a"), BRASS, false))
	button.add_theme_stylebox_override("disabled", _style(INSET, Color("#405143"), false))
	appearance.apply_button(button)
	button.pressed.connect(on_press)
	return button


func _panel(
	parent: Control, bounds: Rect2, fill: Color = INK, border: Color = EDGE, raised: bool = true
) -> Panel:
	var panel := Panel.new()
	parent.add_child(panel)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.position = bounds.position
	panel.size = bounds.size
	panel.add_theme_stylebox_override("panel", _style(fill, border, raised))
	if raised and appearance.theme == null:
		_rect(panel, Rect2(2, 2, bounds.size.x - 4, 1), Color("#3c5240"))
	return panel


func _style(fill: Color, border: Color, raised: bool) -> StyleBoxFlat:
	var style := appearance.box(fill, border)
	if raised and appearance.theme == null:
		style.shadow_size = 2
		style.shadow_offset = Vector2(0, 2)
		style.shadow_color = Color("#081410ce")
	return style


func _rect(parent: Control, bounds: Rect2, fill: Color) -> void:
	var rectangle := ColorRect.new()
	parent.add_child(rectangle)
	rectangle.position = bounds.position
	rectangle.size = bounds.size
	rectangle.color = appearance.color(fill)
	rectangle.mouse_filter = Control.MOUSE_FILTER_IGNORE


func _label(
	parent: Control, bounds: Rect2, value: String, font_size: int, tint: Color,
	alignment: HorizontalAlignment = HORIZONTAL_ALIGNMENT_RIGHT
) -> Label:
	var label := Label.new()
	parent.add_child(label)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.text_direction = Control.TEXT_DIRECTION_RTL
	label.horizontal_alignment = alignment
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.add_theme_font_override("font", _font)
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", appearance.color(tint))
	label.text = value
	label.position = bounds.position
	label.size = bounds.size
	return label


func _icon(parent: Control, bounds: Rect2, texture: Texture2D) -> TextureRect:
	var icon := TextureRect.new()
	parent.add_child(icon)
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.texture = texture
	icon.position = bounds.position
	icon.size = bounds.size
	return icon

func show_arcana_quick(visible_now: bool, slots: int) -> void:
	if not is_instance_valid(_arcana_quick): return
	_arcana_quick.visible=visible_now
	for i in _arcana_buttons.size():
		Feedback.button(_arcana_buttons[i], &"enhancement_slot_empty" if i>=2+slots else &"")

func show_arcana_discovery(active: bool, slots: int) -> void:
	_arcana_card.visible=active
	if not active: return
	var text: String
	if controller_mode: text="%s · السحر والتعزيزات" % _pad_key(&"quick_menu")
	else:
		text="Z · شرارة    X · ترميم"
		if slots>0: text+="    %s · تعزيز" % ("7" if slots==1 else ("7–8" if slots==2 else "7–9"))
	if _arcana_caption.text!=text: _arcana_caption.text=text
