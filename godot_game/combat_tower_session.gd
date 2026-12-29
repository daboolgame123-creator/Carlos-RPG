extends Node

const Arena = preload("res://combat_tower.gd")
const Weapons = preload("res://weapons.gd")
const Guardian = preload("res://guardian_tactics.gd")
const Hud = preload("res://hud.gd")
const GATE := Vector2(390, 306)
const REACH := 24.0
const RATES := [[100, 95, 90, 85], [100, 115, 125], [100, 110, 120]]

var game: Node
var arena: Node2D
var _outside: Dictionary
var _gate: Node2D
var _panel: PanelContainer
var _status: Label
var _leaving := false
var _duel := 0
var _applied := [0, 0, 0]
var _options: Array[OptionButton] = []

func configure(host: Node) -> void:
	game = host
	_gate = Arena.new()
	_gate.position = GATE
	_gate.z_index = 2
	game.add_child(_gate)
	var layer := CanvasLayer.new()
	layer.layer = 29
	add_child(layer)
	var canvas := Control.new()
	canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.layout_direction = Control.LAYOUT_DIRECTION_LTR
	layer.add_child(canvas)
	canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var frame: Panel = game.hud._panel(canvas, Rect2(182, 5, 276, 22), Hud.PANEL, Hud.EDGE)
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_status = game.hud._label(frame, Rect2(4, 0, 268, 22), "", 12, Hud.GOLD, HORIZONTAL_ALIGNMENT_CENTER)
	_status.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.hide()

	_panel = PanelContainer.new()
	_panel.position = Vector2(180, 40)
	_panel.custom_minimum_size.x = 280
	canvas.add_child(_panel)
	_panel.add_theme_font_override("font", game.hud._font)
	var items := VBoxContainer.new()
	items.custom_minimum_size.x = 280
	_panel.add_child(items)
	var title := Label.new()
	title.text = "برج اختبار القتال · F10"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	items.add_child(title)
	var weapons := HBoxContainer.new()
	items.add_child(weapons)
	for family in Weapons.IDS:
		_button(weapons, Weapons.DATA[family].title, _equip.bind(family))
	var floors := HBoxContainer.new()
	items.add_child(floors)
	for index in range(3):
		_button(floors, "الطابق %d" % (index + 1), _practice_floor.bind(index))
	for index in range(RATES.size()):
		var row := HBoxContainer.new()
		items.add_child(row)
		var label := Label.new()
		label.text = ["سرعة الضربة", "استعداد العدو", "تعافي العدو"][index]
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(label)
		var option := OptionButton.new()
		for ratio: int in RATES[index]:
			option.add_item("%d%%" % ratio)
		row.add_child(option)
		_options.append(option)
	var controls := HBoxContainer.new()
	items.add_child(controls)
	_button(controls, "تطبيق وإعادة المواجهة", _apply)
	_button(controls, "الخروج", request_leave)
	_panel.hide()
	_status.hide()

func _button(parent: Control, title: String, action: Callable) -> void:
	var button := Button.new()
	button.text = title
	button.add_theme_font_override("font", game.hud._font)
	button.add_theme_font_size_override("font_size", 13)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(button)
	button.pressed.connect(action)

func active() -> bool:
	return is_instance_valid(arena)

func panel_open() -> bool:
	return _panel.visible

func panel_root() -> Control:
	return _panel

func toggle_panel() -> void:
	if not active():
		game.hud.notify("بوابة برج الاختبار شرق شعلة عين السنديان على الطريق.")
		return
	_panel.visible = not _panel.visible
	game._discard_pad_intent()

func close_panel() -> void:
	_panel.hide()

func near_gate() -> bool:
	return not active() and game.player.position.distance_to(GATE) <= REACH

func interact() -> void:
	if not active():
		enter()
	elif _near(Arena.EXIT):
		request_leave()
	elif _near(Arena.FIRE):
		if not game.combat.player_threatened():
			_restore_vitals()
	elif _near(Arena.STAIRS) and remaining() == 0:
		if arena.floor_index == 0 and _duel < Arena.DUELS.size() - 1:
			_duel += 1
			_start_floor(0)
		elif arena.floor_index < 2:
			_start_floor(arena.floor_index + 1)
		else:
			request_leave()

func enter() -> void:
	if not near_gate() or not game.session_started or game._modal_open() or game._player_in_combat() \
			or game.player.hp <= 0 or game.mount.state.mounted or game.dodge.active() \
			or not game.combat.can_switch_weapon() or not game.economy.player_job.is_empty():
		return
	game._finish_save()
	var snapshot: Dictionary = game._snapshot.capture(game)
	var checked: Dictionary = game._snapshot.validate(snapshot)
	if not checked.ok:
		game.hud.notify("تعذّر تثبيت حالة اللاعب عند بوابة البرج.")
		return
	_outside = snapshot
	game.armory.grant_test_weapons()
	_start_floor(0)

func request_leave(quit_after := false) -> void:
	if not active() or _leaving:
		return
	_leaving = true
	close_panel()
	_leave.call_deferred(quit_after)

func _leave(quit_after: bool) -> void:
	var replacement: Node = game._replace_session(&"resume", _outside, "كارلوس", game.character_id)
	if replacement == null:
		_leaving = false
		game.hud.notify("تعذّرت استعادة حالة الدخول. أعد المحاولة.")
	elif quit_after:
		replacement._request_quit()

func reset_encounter() -> void:
	if active() and not _leaving:
		_start_floor(arena.floor_index)

func _equip(family: StringName) -> void:
	if active():
		game._equip(game.armory.preferred_item(family))

func _practice_floor(index: int) -> void:
	if active():
		_duel = 0
		_start_floor(index)

func _apply() -> void:
	if not active():
		return
	for index in range(_options.size()):
		_applied[index] = _options[index].selected
	reset_encounter()

func _start_floor(index: int) -> void:
	close_panel()
	game._close_pad_quick()
	game._discard_pad_intent()
	game._spell_pending = &""
	game._enhancement_pending = 0
	game._aim.clear()
	game.combat.clear_boundary_attacks()
	game.combat._attack_cooldown = 0.0
	game.combat.special.state.cooldown = 0.0
	game.combat.balance.states.erase(&"player")
	game.combat.guard.reset()
	game.combat.bow_cycle.reset()
	game.combat.momentum.points = 0
	game.combat.enhancements.timers.clear()
	game.dodge.reset()
	game.player.show_dodge(false)
	game.player.show_sword_guard(false, Vector2.ZERO)
	if active():
		game.combat.clear_tower_enemies()
		game.remove_child(arena)
		arena.queue_free()
	arena = Arena.new()
	game.add_child(arena)
	arena.build(index)
	_gate.hide()
	_status.get_parent().show()
	_status.show()
	var combat: Node = game.combat
	combat.configure_tower_arena(Rect2(Arena.ORIGIN + Arena.AREA.position, Arena.AREA.size), arena.blockers)
	combat.tower_attack_speed = float(RATES[0][_applied[0]]) / 100.0
	game.player.tower_attack_speed = combat.tower_attack_speed
	combat._tower_encounter.tell_scale = float(RATES[1][_applied[1]]) / 100.0
	combat._tower_encounter.recovery_scale = float(RATES[2][_applied[2]]) / 100.0
	game.player.position = Arena.ORIGIN + Arena.ARRIVAL
	game.player.velocity = Vector2.ZERO
	game.player.face_aim(Vector2.UP)
	game.player.reset_physics_interpolation()
	_restore_vitals()
	for entry: Array in Arena.ROSTERS[index]:
		var role: StringName = Arena.DUELS[_duel] if index == 0 else entry[0]
		combat.spawn_tower_enemy(role, Arena.ORIGIN + entry[1])
	refresh()
	game._update_environment()
	game._activate_player_camera()

func _restore_vitals() -> void:
	game.player.hp = game.player.max_hp
	game.player.clear_hit_feedback()
	game.combat.resources.reset()
	game._sprint_exhausted = false
	game._update_inventory()

func remaining() -> int:
	var count := 0
	for threat: Dictionary in game.combat.tower_enemies:
		if threat.hp > 0:
			count += 1
	return count

func refresh() -> void:
	var count := remaining()
	arena.set_cleared(count == 0)
	var title: String = Arena.TITLES[arena.floor_index]
	if arena.floor_index == 0:
		title += " %d/3" % (_duel + 1)
	elif arena.floor_index == 2 and count > 0 and game.combat.tower_enemies[0].hp <= Guardian.ESCALATION_HP:
		title += " · المرحلة الثانية"
	var detail := "المتبقي %d" % count if count > 0 else "اكتملت المواجهة"
	_status.text = "%d/3 · %s · %s · F10" % [arena.floor_index + 1, title, detail]
	game._update_action_hints(_hint())

func _near(point: Vector2) -> bool:
	return game.player.position.distance_to(Arena.ORIGIN + point) <= REACH

func _hint() -> String:
	if _near(Arena.EXIT):
		return "E · مغادرة البرج واستعادة الحالة"
	if _near(Arena.FIRE):
		return "E · شعلة الراحة" if not game.combat.player_threatened() else "ابتعد عن الخطر قبل الراحة"
	if _near(Arena.STAIRS):
		return "الدرج مغلق حتى حسم المواجهة" if remaining() > 0 else "E · متابعة المسار"
	return ""
