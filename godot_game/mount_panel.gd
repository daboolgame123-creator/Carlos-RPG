extends CanvasLayer
const Feedback = preload("res://operation_feedback.gd")
var _overlay: ColorRect
var _details: Label
var _buy: Button
var _ride: Button
var _follow: Button
var _game: Node

func _ready() -> void:
	layer = 20
	_game = get_parent()
	var skin = _game.hud
	_overlay = ColorRect.new()
	_overlay.color = Color("#07100c99")
	_overlay.layout_direction = Control.LAYOUT_DIRECTION_LTR
	add_child(_overlay)
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel: Panel = skin._panel(_overlay, Rect2(100, 84, 440, 192), skin.PANEL, skin.BRASS)
	skin._label(panel, Rect2(150, 9, 275, 25), "الحصان والتنقل · H", 16, skin.GOLD)
	skin._button(panel, Rect2(12, 11, 90, 23), "إغلاق · Esc", close)
	_details = skin._label(panel, Rect2(15, 43, 410, 89), "", 12, skin.TEXT)
	_details.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_buy = skin._button(panel, Rect2(295, 147, 130, 29), "شراء · %d نحاس" % _game.mount.PRICE, func() -> void:
		if _game.mount.buy(): skin.notify("اشتريت الحصان؛ دُفع النحاس للتاجر.")
		refresh())
	_ride = skin._button(panel, Rect2(15, 147, 128, 29), "ركوب", func() -> void:
		if _game.mount.toggle(): close()
		else: refresh())
	_follow = skin._button(panel, Rect2(155, 147, 128, 29), "اتبعني", func() -> void:
		_game.mount.set_following(_game.mount.state.mode != &"follow")
		refresh())
	_overlay.hide()

func open() -> void:
	_overlay.show()
	refresh()

func close() -> void:
	_overlay.hide()

func is_open() -> bool:
	return is_instance_valid(_overlay) and _overlay.visible

func refresh() -> void:
	if not is_instance_valid(_details): return
	var state: Dictionary = _game.mount.state
	var region: Resource = _game.stream.region_at(state.position)
	_details.text = "%s\nالموقع: %s · المسافة %.0f\nسرعة الركوب %d · لا قتال أثناء الركوب.\nH لفتح النافذة · E قرب حصانك للركوب أو النزول." % [
		("حصانك المملوك · " + ("راكب" if state.mounted else ("يتبعك" if state.mode == &"follow" else "ينتظر"))) if state.owner == &"player" else "حصان التاجرة سلمى · مخزون واحد محدود قرب السوق",
		region.title, _game.player.position.distance_to(state.position), _game.mount.SPEED]
	if _game.hero_kit.enabled and state.owner==&"player":
		_details.text+="\nتحمّل الحصان %d%% · Shift / الجري لتسريعه." % floori(_game.exploration.horse_energy)
	_ride.text = "نزول" if state.mounted else "ركوب"
	Feedback.button(_buy, _game.mount.buy_reason())
	Feedback.button(_ride, _game.mount.ride_reason())
	_follow.text = "انتظر" if state.mode == &"follow" else "اتبعني"
	Feedback.button(_follow, _game.mount.follow_reason())
