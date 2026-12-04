extends CanvasLayer

signal changed
const Hud = preload("res://hud.gd")
const Weapons = preload("res://weapons.gd")
const Armory = preload("res://armory.gd")
const Progression = preload("res://progression.gd")
var _combat
var _trade
var _economy
var _skin: Hud
var _overlay: ColorRect
var _bag: Label
var _summary: Label
var _feedback: Label
var _details: Label
var _heal: Button
var _bread: Button
var _equip_button: Button
var _buy_button: Button
var _sell_button: Button
var _items: ItemList
var _listed: Array = []
var _selected: StringName = &""
var _owner: StringName = &"player"
var _village: StringName = &"oak"
var _tabs := {}

func _ready() -> void:
	layer = 20
	_skin = get_parent().hud
	_overlay = ColorRect.new()
	_overlay.color = Color("#07100c99")
	_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_overlay.layout_direction = Control.LAYOUT_DIRECTION_LTR
	add_child(_overlay)
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := _skin._panel(_overlay, Rect2(36, 18, 568, 324), Hud.PANEL, Hud.BRASS)
	_skin._label(panel, Rect2(180, 5, 374, 24), "العتاد والحقيبة · ملكية وتجارة", 16, Hud.GOLD)
	_skin._button(panel, Rect2(10, 7, 84, 22), "إغلاق · Esc", close)
	_summary = _skin._label(panel, Rect2(12, 31, 544, 18), "", 11, Hud.MUTED)
	var ids := [&"player", &"oak", &"willow"]
	var titles := ["أسلحتي", "مخزون السنديان", "مخزون الصفصاف"]
	for index in ids.size():
		var id: StringName = ids[index]
		_tabs[id] = _skin._button(panel, Rect2(384 - index * 186, 55, 172, 24), titles[index], func() -> void:
			_owner = id
			if id != &"player": _village = id
			_selected = &""
			refresh())
	_items = ItemList.new()
	_items.layout_direction = Control.LAYOUT_DIRECTION_LTR
	_items.clip_contents = true
	_items.focus_mode = Control.FOCUS_NONE
	_items.add_theme_color_override("font_color", Hud.TEXT)
	_items.add_theme_stylebox_override("panel", _skin._style(Hud.INSET, Hud.EDGE, false))
	_items.add_theme_stylebox_override("selected", _skin._style(Color("#465235"), Hud.BRASS, false))
	panel.add_child(_items)
	_items.position = Vector2(290, 85)
	_items.size = Vector2(266, 139)
	_items.add_theme_font_override("font", _skin._font)
	_items.add_theme_font_size_override("font_size", 12)
	_items.item_selected.connect(func(index: int) -> void: select_item(_listed[index]))
	_details = _skin._label(panel, Rect2(12, 83, 264, 70), "", 11, Hud.TEXT)
	_details.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_equip_button = _skin._button(panel, Rect2(12, 156, 264, 27), "جهّز القطعة المحددة", _equip_selected)
	_buy_button = _skin._button(panel, Rect2(12, 190, 128, 27), "اشترِ", _buy)
	_sell_button = _skin._button(panel, Rect2(148, 190, 128, 27), "بِع", _sell)
	var bag := _skin._panel(panel, Rect2(10, 231, 548, 83), Hud.INSET, Hud.EDGE)
	_skin._label(bag, Rect2(395, 4, 143, 20), "الموارد", 13, Hud.GOLD)
	_bag = _skin._label(bag, Rect2(8, 27, 530, 29), "", 11, Hud.TEXT)
	_heal = _skin._button(bag, Rect2(8, 5, 100, 21), "استخدم الهلام", _consume)
	_bread = _skin._button(bag, Rect2(116, 5, 105, 21), "تناول خبزًا", _consume_bread)
	_feedback = _skin._label(bag, Rect2(8, 60, 530, 17), "", 10, Hud.MUTED)
	_overlay.hide()

func configure(combat, trade: RefCounted, economy = null) -> void:
	_combat = combat
	_trade = trade
	_economy = economy
	refresh()

func toggle() -> void:
	if is_open():
		close()
	else:
		_feedback.text = "الشراء والبيع قرب بسطة التاجر أثناء حضوره؛ لا تتجدد القطع تلقائيًا."
		for village in [&"oak", &"willow"]:
			if _combat.armory.market_available(village): _village = village
		refresh()
		_overlay.show()

func close() -> void:
	_overlay.hide()

func is_open() -> bool:
	return _overlay != null and _overlay.visible

func select_item(id: StringName) -> void:
	_selected = id
	refresh()

func refresh() -> void:
	if _combat == null or _bag == null:
		return
	var armory = _combat.armory
	var inventory: Dictionary = _trade.player
	_bag.text = "نحاس %d · خام %d · قمح %d · خشب %d\nهلام %d · جلد %d · خبز %d · أدوات %d" % [inventory[&"copper"], inventory[&"iron_ore"], inventory[&"grain"], inventory[&"wood"], inventory[&"gel"], inventory[&"hide"], inventory.get(&"bread", 0), inventory.get(&"tools", 0)]
	var equipped: StringName = armory.state.equipped
	_summary.text = "المجهز: %s · الصحة %d من %d · نحاسك %d" % [Armory.base_profile(equipped).get("title", "بلا سلاح"), _combat.player.hp, _combat.player.max_hp, inventory[&"copper"]]
	for id in _tabs:
		_tabs[id].disabled = id == _owner
	var listed: Array = armory.items_for(_owner)
	if listed != _listed:
		_listed = listed
		_items.clear()
		for id in _listed:
			_items.add_item(Armory.base_profile(id).title)
			_items.set_item_text_direction(_items.item_count - 1, Control.TEXT_DIRECTION_RTL)
	if _selected not in _listed:
		_selected = _listed[0] if not _listed.is_empty() else &""
	if _selected != &"": _items.select(_listed.find(_selected))
	var available: bool = armory.market_available(_village)
	_equip_button.disabled = true
	_buy_button.disabled = true
	_sell_button.disabled = true
	_details.text = "لا توجد قطع في هذا المخزون."
	if _selected != &"":
		var base: Dictionary = Armory.base_profile(_selected)
		var profile: Dictionary = Progression.profile_for(_combat.progression.state, base.family, base)
		var definition: Dictionary = Weapons.CATALOG[Armory.GENESIS[_selected].definition]
		_details.text = "%s · %s\nضرر %d · مدى %.1f · فترة %.3fث\nنحاس التاجر %d · %s" % [base.title, Weapons.DATA[base.family].title, profile.damage, profile.range, profile.cooldown, _trade.villages[_village].merchant_copper, "حاضر وقريب" if available else "تحتاج حضوره والقرب منه"]
		_equip_button.disabled = _owner != &"player" or _selected == equipped or not _combat.can_switch_weapon()
		_buy_button.text = "اشترِ بـ %d" % definition.buy
		_sell_button.text = "بِع بـ %d" % definition.sell
		_buy_button.disabled = _owner == &"player" or not available or inventory[&"copper"] < definition.buy
		_sell_button.disabled = _owner != &"player" or not available or _trade.villages[_village].merchant_copper < definition.sell or (_selected == equipped and not _combat.can_switch_weapon())
	_heal.disabled = inventory[&"gel"] == 0 or _combat.player.hp in [0, _combat.player.max_hp]
	_bread.disabled = inventory.get(&"bread", 0) < 1 or _economy == null or _economy.player_hunger <= 0.0

func _equip_selected() -> void:
	_equip(_selected)

func _equip(id: StringName) -> void:
	_feedback.text = "جُهزت القطعة المملوكة." if _combat.equip(id) else "تحتاج ملكية القطعة وانتهاء حركة الهجوم."
	refresh()
	changed.emit()

func _buy() -> void:
	_feedback.text = "انتقلت القطعة إليك ودُفع النحاس للتاجر." if _combat.armory.buy(_selected, _village) else "تعذّر الشراء؛ راجع الحضور والمخزون والرصيد."
	refresh()

func _sell() -> void:
	_feedback.text = "انتقلت القطعة للتاجر وبقي إتقانك محفوظًا." if _combat.armory.sell(_selected, _village) else "تعذّر البيع؛ راجع الحضور ورصيد التاجر وحركة السلاح."
	refresh()

func _consume() -> void:
	if _trade.use_gel(_combat.player):
		_feedback.text = "استخدمت هلامًا واستعدت من صحتك."
		refresh()
		changed.emit()

func _consume_bread() -> void:
	if _economy != null and _economy.eat_player_bread():
		_feedback.text = "تناولت رغيفًا من حقيبتك وخفّ جوعك."
		refresh()
		changed.emit()
