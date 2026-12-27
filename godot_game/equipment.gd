extends CanvasLayer

signal changed
const HeroKit = preload("res://hero_kit.gd")
const AdventureBag = preload("res://adventure_bag.gd")
const Hud = preload("res://hud.gd")
const Weapons = preload("res://weapons.gd")
const Armory = preload("res://armory.gd")
const Progression = preload("res://progression.gd")
const Feedback = preload("res://operation_feedback.gd")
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
var legacy_trade := true
var _tabs := {}
var _category := 0
var _favorite_first := true
var _category_button: Button
var _sort_button: Button
var _favorite_button: Button
var _bag_rows: Dictionary = {}
var _upgrade_button: Button

func _ready() -> void:
	layer = 20
	_skin = get_parent().hud
	_overlay = ColorRect.new()
	_overlay.color = _skin.appearance.overlay(Color("#07100c99"))
	_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_overlay.layout_direction = Control.LAYOUT_DIRECTION_LTR
	add_child(_overlay)
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := _skin._panel(_overlay, Rect2(36, 18, 568, 324), Hud.PANEL, Hud.BRASS)
	_skin._label(panel, Rect2(180, 5, 374, 24), "العتاد والحقيبة · ملكية وتجارة" if legacy_trade else "العتاد والحقيبة", 16, Hud.GOLD)
	_skin._button(panel, Rect2(10, 7, 84, 22), "إغلاق · Esc", close)
	_summary = _skin._label(panel, Rect2(12, 31, 544, 18), "", 11, Hud.MUTED)
	var ids := [&"player", &"oak", &"willow"]
	var titles := ["حقيبتي", "مخزون السنديان", "مخزون الصفصاف"]
	for index in (ids.size() if legacy_trade else 0):
		var id: StringName = ids[index]
		_tabs[id] = _skin._button(panel, Rect2(384 - index * 186, 55, 172, 24), titles[index], func() -> void:
			_owner = id
			if id != &"player": _village = id
			_selected = &""
			refresh())
	_category_button = _skin._button(panel, Rect2(291, 82, 131, 20), "الفئة", func():
		_category = (_category + 1) % AdventureBag.CATEGORIES.size()
		_selected = &""
		refresh())
	_sort_button = _skin._button(panel, Rect2(428, 82, 128, 20), "الفرز", func():
		_favorite_first = not _favorite_first
		refresh())
	if legacy_trade:
		_upgrade_button = _skin._button(panel, Rect2(148, 190, 128, 27), "ترقية · 3 نحاس", _upgrade)
		_upgrade_button.hide()
	_favorite_button = _skin._button(panel, Rect2(12, 221, 264, 23), "المفضلة", _mark_selected)
	_items = ItemList.new()
	_items.layout_direction = Control.LAYOUT_DIRECTION_LTR
	_items.clip_contents = true
	_items.focus_mode = Control.FOCUS_NONE
	_items.add_theme_color_override("font_color", _skin.appearance.color(Hud.TEXT))
	_items.add_theme_stylebox_override("panel", _skin._style(Hud.INSET, Hud.EDGE, false))
	_items.add_theme_stylebox_override("selected", _skin._style(Color("#465235"), Hud.BRASS, false))
	panel.add_child(_items)
	_items.position = Vector2(290, 105)
	_items.size = Vector2(266, 134)
	_items.add_theme_font_override("font", _skin._font)
	_items.add_theme_font_size_override("font_size", 12)
	_items.item_selected.connect(func(index: int) -> void: select_item(_listed[index]))
	_details = _skin._label(panel, Rect2(12, 83, 264, 70), "", 11, Hud.TEXT)
	_details.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_equip_button = _skin._button(panel, Rect2(12, 156, 264, 27), "جهّز القطعة المحددة", _equip_selected)
	if legacy_trade:
		_buy_button = _skin._button(panel, Rect2(12, 190, 128, 27), "اشترِ", _buy)
		_sell_button = _skin._button(panel, Rect2(148, 190, 128, 27), "بِع", _sell)
	var bag := _skin._panel(panel, Rect2(10, 248, 548, 70), Hud.INSET, Hud.EDGE)
	_skin._label(bag, Rect2(395, 4, 143, 20), "الموارد", 13, Hud.GOLD)
	_bag = _skin._label(bag, Rect2(8, 24, 530, 28), "", 11, Hud.TEXT)
	_heal = _skin._button(bag, Rect2(8, 5, 100, 21), "استخدم الهلام", _consume)
	if legacy_trade:
		_bread = _skin._button(bag, Rect2(116, 5, 105, 21), "تناول خبزًا", _consume_bread)
	_feedback = _skin._label(bag, Rect2(8, 55, 530, 14), "", 10, Hud.MUTED)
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
		_feedback.text = ""
		if legacy_trade:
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
		Feedback.button(_tabs[id], &"selected" if id == _owner else &"")
	var show_bag: bool = _owner == &"player" and (not legacy_trade or get_parent()._uses_profiles())
	_category_button.visible = show_bag
	_sort_button.visible = show_bag
	_favorite_button.visible = show_bag
	_category_button.text = AdventureBag.LABELS[_category] + " ›"
	_sort_button.text = "المفضلة أولًا" if _favorite_first else "أبجديًا"
	var listed: Array = armory.items_for(_owner)
	var rendered := {}
	if show_bag:
		listed = []
		for row in get_parent().adventure_bag.rows(AdventureBag.CATEGORIES[_category], armory, inventory, _favorite_first):
			listed.append(row.id)
			rendered[row.id] = row
		if _category == 1 and get_parent().hero_kit.enabled:
			for id in HeroKit.GEAR:
				var hero = get_parent().hero_kit
				var owned: bool=hero.state.owned.has(id)
				if not owned and (not legacy_trade or not get_parent()._smith_ready()): continue
				listed.append(id)
				rendered[id]={"id":id,"label":HeroKit.GEAR[id].name,"count":1,"favorite":get_parent().adventure_bag.state.favorites.has(id)}
			listed.sort_custom(func(a: StringName,b: StringName) -> bool:
				if _favorite_first and rendered[a].favorite != rendered[b].favorite: return rendered[a].favorite
				return rendered[a].label < rendered[b].label)
	if listed != _listed or rendered != _bag_rows:
		_bag_rows = rendered
		_listed = listed
		_items.clear()
		for id in _listed:
			var row: Dictionary = _bag_rows.get(id, {})
			_items.add_item(Armory.base_profile(id).title if row.is_empty() else "%s%s%s" % ["★ " if row.favorite else "", row.label, " ×%d" % row.count if row.count > 1 else ""])
			_items.set_item_text_direction(_items.item_count - 1, Control.TEXT_DIRECTION_RTL)
	if _selected not in _listed:
		_selected = _listed[0] if not _listed.is_empty() else &""
	if _selected != &"": _items.select(_listed.find(_selected))
	Feedback.button(_equip_button, &"select")
	if legacy_trade:
		Feedback.button(_buy_button, &"stock")
		Feedback.button(_sell_button, &"not_owned")
		_sell_button.show()
		_upgrade_button.hide()
	_details.text = "لا توجد عناصر في هذه الفئة."
	_details.tooltip_text = ""
	Feedback.button(_favorite_button, &"select" if _selected == &"" else &"")
	_favorite_button.visible = show_bag and (_selected not in HeroKit.GEAR or get_parent().hero_kit.state.owned.has(_selected))
	var favorite: bool = get_parent().adventure_bag.state.favorites.has(_selected)
	if legacy_trade:
		_favorite_button.text = "إزالة الحماية والمفضلة" if favorite else "أضف للمفضلة واحمِ من البيع"
	else:
		_favorite_button.text = "أزل من المفضلة" if favorite else "أضف للمفضلة"
	if HeroKit.GEAR.has(_selected):
		var gear: Dictionary=HeroKit.GEAR[_selected]
		var hero=get_parent().hero_kit
		var owned: bool=hero.state.owned.has(_selected)
		var on: bool=hero.state.slots.get(gear.slot)==_selected
		_details.text="%s · %s · وزن %d%s" % [gear.name,gear.tier,gear.mass," · مطوَّر" if hero.state.gear_ranks.has(_selected) else ""]
		_equip_button.text="انزع القطعة" if on else "جهّز القطعة المحددة"
		Feedback.button(_equip_button,&"" if owned and get_parent()._safe_to_gear() else &"not_owned")
		if legacy_trade:
			var smith: bool = get_parent()._smith_ready()
			_buy_button.text="اشترِ بـ %d نحاس" % gear.price
			Feedback.button(_buy_button,&"" if smith and not owned else &"stock")
			_sell_button.hide()
			_upgrade_button.visible=gear.has("resist") and owned
			Feedback.button(_upgrade_button,&"" if smith and not hero.state.gear_ranks.has(_selected) else &"invalid")
	elif _selected != &"" and _selected not in Armory.GENESIS:
		var row: Dictionary = _bag_rows[_selected]
		_details.text = "%s ×%s" % [row.label, row.count]
		if _selected in AdventureBag.FINDS: _details.text += "\nمقتنى مغامرة."
	elif _selected != &"":
		var profile: Dictionary = _combat.item_attack_preview(_selected)
		var family: StringName = profile.family
		var definition: Dictionary = Weapons.CATALOG[Armory.GENESIS[_selected].definition]
		var equipped_label := " · مجهّز" if _selected == equipped else ""
		_details.text = "%s%s\nضرر أول ضربة %d · مدى %.1f · %.3fث\nتحمّل %d · مركز %d · حمل %d" % [
			profile.title, equipped_label, profile.damage, profile.range, profile.cooldown,
			int(profile.normal_stamina), int(profile.focus_stamina), profile.effective_load]
		if legacy_trade and not show_bag:
			_details.text += "\nنحاس التاجر %d · %s" % [_trade.villages[_village].merchant_copper,
				"حاضر وقريب" if armory.market_available(_village) else Feedback.message(armory.market_reason(_village))]
		_details.tooltip_text = _details.text
		var load: int = profile.effective_load
		if load > 0:
			_details.tooltip_text += "\nحمل مع تجهيزك الحالي · حركة %d%% · مدى الدحرجة %d%%" % [
				roundi(100 * Weapons.ground_speed_factor(load)), roundi(100 * Weapons.roll_speed_factor(load))]
		if family == &"spear": _details.tooltip_text+="\nQ: الطعنة المركزة أطول وأضيق. إصابة الطرف البعيد تضيف نقطة ضرر."
		if family == &"dagger": _details.tooltip_text+="\nثلاث ضربات متتابعة: يمين، يسار، قطع متقاطع (6 تحمّل للأخيرة).\nQ: اندفاع وطعنتان؛ إصابة الظهر في الثانية تزيد الضرر."
		_equip_button.text="جهّز القطعة المحددة"
		Feedback.button(_equip_button, &"equipped" if _selected == equipped else armory.equip_reason(_selected))
		if legacy_trade:
			_buy_button.text = "اشترِ بـ %d" % definition.buy
			_sell_button.text = "بِع بـ %d" % definition.sell
			Feedback.button(_buy_button, armory.buy_reason(_selected, _village))
			Feedback.button(_sell_button, armory.sell_reason(_selected, _village))
			if _owner == &"player" and get_parent()._smith_ready():
				_upgrade_button.show()
				_sell_button.hide()
				Feedback.button(_upgrade_button,&"" if not get_parent().hero_kit.state.weapon_ranks.has(_selected) else &"limit")
	Feedback.button(_heal, _trade.gel_reason(_combat.player))
	if legacy_trade: Feedback.button(_bread, _economy.bread_reason() if _economy != null else &"invalid")

func _mark_selected() -> void:
	if _owner != &"player" or _selected not in _listed: return
	if get_parent().adventure_bag.mark(_selected):
		get_parent()._save_milestone()
		refresh()

func _upgrade() -> void:
	_feedback.text="حُفظت الترقية على القطعة نفسها." if get_parent().upgrade_gear(_selected) else "الترقية غير متاحة."
	refresh()

func _equip_selected() -> void:
	if HeroKit.GEAR.has(_selected):
		_feedback.text="حُدّث تجهيزك." if get_parent().equip_gear(_selected) else "لا يمكنك تجهيز القطعة الآن."
		refresh()
	else: _equip(_selected)

func _equip(id: StringName) -> void:
	_feedback.text = "جُهزت القطعة المملوكة." if _combat.equip(id) else Feedback.message(_combat.last_error)
	refresh()
	changed.emit()

func _buy() -> void:
	if HeroKit.GEAR.has(_selected):
		_feedback.text="اشتريت قطعة جديدة." if get_parent().buy_gear(_selected) else "الشراء غير متاح."
		refresh()
		return
	_feedback.text = "انتقلت القطعة إليك ودُفع النحاس للتاجر." if _combat.armory.buy(_selected, _village) else Feedback.message(_combat.armory.last_error)
	refresh()

func _sell() -> void:
	_feedback.text = "انتقلت القطعة للتاجر وبقي إتقانك محفوظًا." if _combat.armory.sell(_selected, _village) else Feedback.message(_combat.armory.last_error)
	refresh()

func _consume() -> void:
	if _trade.use_gel(_combat.player):
		_feedback.text = "استخدمت هلامًا واستعدت من صحتك."
		refresh()
		changed.emit()
	else:
		_feedback.text = Feedback.message(_trade.last_error)

func _consume_bread() -> void:
	if _economy != null and _economy.eat_player_bread():
		_feedback.text = "تناولت رغيفًا من حقيبتك وخفّ جوعك."
		refresh()
		changed.emit()
	else:
		_feedback.text = Feedback.message(_economy.last_error) if _economy != null else Feedback.message(&"invalid")
