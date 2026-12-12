extends Panel
## UI only: purchase/upgrade still call Game's authoritative proximity,
## ownership, copper transfer and milestone-save paths.

const Hud = preload("res://hud.gd")
const Feedback = preload("res://operation_feedback.gd")
const HeroKit = preload("res://hero_kit.gd")
const Armory = preload("res://armory.gd")
var _game: Node
var _items: ItemList
var _confirm: Button
var _work: Button
var _summary: Label
var _feedback: Label
var _rows: Array[Dictionary] = []

func build(skin: Hud, game: Node, work: Callable, dismiss: Callable) -> void:
	_game = game
	position = Vector2(116, 59)
	size = Vector2(408, 242)
	add_theme_stylebox_override("panel", skin._style(Hud.PANEL, Hud.BRASS, false))
	skin._label(self, Rect2(100, 8, 296, 25), "راشد الحداد · شراء وترقية", 15, Hud.GOLD)
	var close := skin._button(self, Rect2(10, 8, 78, 24), "إغلاق · Esc", dismiss)
	close.focus_mode = Control.FOCUS_ALL
	_summary = skin._label(self, Rect2(12, 34, 384, 21), "", 11, Hud.MUTED)
	_items = ItemList.new()
	_items.layout_direction = Control.LAYOUT_DIRECTION_LTR
	_items.add_theme_font_override("font", skin._font)
	_items.add_theme_font_size_override("font_size", 11)
	_items.add_theme_color_override("font_color", Hud.TEXT)
	_items.add_theme_stylebox_override("panel", skin._style(Hud.INSET, Hud.EDGE, false))
	_items.add_theme_stylebox_override("selected", skin._style(Color("#465235"), Hud.BRASS, false))
	_items.focus_mode = Control.FOCUS_ALL
	add_child(_items)
	_items.position = Vector2(12, 60)
	_items.size = Vector2(384, 112)
	_items.item_selected.connect(func(_index: int) -> void: _refresh_action())
	_feedback = skin._label(self, Rect2(12, 176, 384, 22), "", 10, Hud.TEXT)
	_confirm = skin._button(self, Rect2(208, 202, 188, 28), "تنفيذ", _confirm_choice)
	_work = skin._button(self, Rect2(12, 202, 182, 28), "عمل بأجر أو إنتاج", work)
	_confirm.focus_mode = Control.FOCUS_ALL
	_work.focus_mode = Control.FOCUS_ALL
	_items.focus_neighbor_bottom = _confirm.get_path()
	_confirm.focus_neighbor_top = _items.get_path()
	_work.focus_neighbor_top = _items.get_path()
	hide()

func open() -> void:
	_feedback.text = "اختر قطعة للشراء أو قطعة تملكها لترقيتها."
	show()
	refresh()
	if not _game._pad.using_pad:
		if _items.item_count > 0 and _items.get_selected_items().is_empty():
			_items.select(0)
			_refresh_action()
		_items.grab_focus()

func refresh() -> void:
	if not visible: return
	var copper: int = _game.trade.player[&"copper"]
	var summary := "نحاسك: %d · تُحفظ الترقية على القطعة نفسها" % copper
	if _summary.text != summary: _summary.text = summary
	var next: Array[Dictionary] = []
	var state: Dictionary = _game.hero_kit.state
	for id: StringName in HeroKit.GEAR:
		if id == &"pendant": continue
		var gear: Dictionary = HeroKit.GEAR[id]
		if not state.owned.has(id):
			next.append({"id": id, "label": gear.name, "price": gear.price, "buy": true})
		elif gear.has("resist") and not state.gear_ranks.has(id):
			next.append({"id": id, "label": gear.name, "price": 3, "buy": false})
	for id: StringName in _game.armory.items_for(&"player"):
		if not state.weapon_ranks.has(id):
			next.append({"id": id, "label": Armory.base_profile(id).title, "price": 3, "buy": false})
	if next != _rows:
		var current := _selected()
		_rows = next
		_items.clear()
		var selection := -1
		for row: Dictionary in _rows:
			var index := _items.add_item("%s: %s · %d نحاس" % ["شراء" if row.buy else "ترقية", row.label, row.price])
			_items.set_item_text_direction(index, Control.TEXT_DIRECTION_RTL)
			if current.get("id") == row.id and current.get("buy") == row.buy: selection = index
		if selection >= 0: _items.select(selection)
	_refresh_action()

func _selected() -> Dictionary:
	var selected := _items.get_selected_items()
	return {} if selected.is_empty() else _rows[selected[0]]

func _refresh_action() -> void:
	var row := _selected()
	var reason: StringName = _game._smith_service_reason()
	if reason == &"":
		if row.is_empty(): reason = &"select"
		elif _game.trade.player[&"copper"] < row.price: reason = &"funds"
	_confirm.text = "اختر من القائمة" if row.is_empty() else "اشترِ القطعة" if row.buy else "رقِّ القطعة"
	Feedback.button(_confirm, reason)

func _confirm_choice() -> void:
	var row := _selected()
	if row.is_empty() or _confirm.disabled: return
	var success: bool = _game.buy_gear(row.id) if row.buy else _game.upgrade_gear(row.id)
	_feedback.text = ("انتقلت القطعة إلى حقيبتك." if row.buy else "حُفظت الترقية على قطعتك.") if success else "الخدمة غير متاحة الآن."
	refresh()
