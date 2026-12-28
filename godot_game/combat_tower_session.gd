extends Node
## The trial uses the current actor and combat loop with a temporary loadout.

const Arena = preload("res://combat_tower.gd")
const Hud = preload("res://hud.gd")
const MAX_EXTRA := 8
const REACH := 25.0
const OAK := &"oak_spring"

var game: Node
var gate := Vector2.INF
var arena: Node2D
var _marker: Node2D
var _outside: Dictionary
var _remaining := -1
var _status_bar: CanvasLayer
var _status_text: Label


func configure(host: Node) -> void:
	game = host
	var entry: Vector2 = game.world_definition.entry_position
	gate = game._world_arrival(OAK, entry + Vector2(64, 26))
	if not gate.is_finite():
		gate = game._world_arrival(OAK, entry + Vector2(-64, 26))
	if not gate.is_finite():
		return
	_marker = Arena.new()
	_marker.position = game.art_terrain.project(gate)
	_marker.z_index = 4
	game.add_child(_marker)
	_status_bar = CanvasLayer.new()
	_status_bar.layer = 29
	add_child(_status_bar)
	var root := Control.new()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_status_bar.add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var frame: Panel = game.hud._panel(root, Rect2(0, 0, 346, 22), Hud.PANEL, Hud.EDGE)
	frame.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	frame.offset_left = -173
	frame.offset_right = 173
	frame.offset_top = 8
	frame.offset_bottom = 30
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_status_text = game.hud._label(frame, Rect2(4, 0, 338, 22), "", 12, Hud.GOLD)
	_status_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_status_bar.hide()


func active() -> bool:
	return is_instance_valid(arena)


func available() -> bool:
	return gate.is_finite()


func near_gate() -> bool:
	return available() and not active() and game.player.position.distance_to(gate) <= REACH


func _ready_for_transition() -> bool:
	return game.session_started and not game._modal_open() and game.player.hp > 0 \
		and not game.mount.state.mounted and not game.dodge.active() \
		and game.combat.can_switch_weapon() and game.economy.player_job.is_empty()


func quick_access() -> void:
	if not available() or active() or not _ready_for_transition():
		return
	if not game.stream.ensure_region(OAK):
		return
	_clear_intent()
	_move_player(gate)
	game._combat_test_panel.close()
	game._update_context()
	game._activate_player_camera()


func interact() -> void:
	if not _ready_for_transition():
		return
	if near_gate():
		enter()
	elif active():
		if _near(Arena.EXIT):
			leave()
		elif _near(Arena.FIRE):
			if not game.combat.player_threatened():
				_restore_vitals()
				game.hud.notify("استعدت الصحة والتحمّل عند شعلة البرج.")
		elif _near(Arena.STAIRS) and _remaining == 0:
			if arena.floor_index == Arena.ROSTERS.size() - 1:
				leave()
			else:
				_start_floor(arena.floor_index + 1)


func enter() -> void:
	if not near_gate() or not _ready_for_transition():
		return
	game._finish_save()
	_outside = {
		"armory": game.armory.state.duplicate(true),
		"resources": game.combat.resources.state.duplicate(true),
		"poise": game.combat.balance.states.get(&"player", {}).duplicate(true),
		"hp": game.player.hp,
	}
	var figure: Node2D = game.player.get_node_or_null("AuthoredFigure")
	if figure != null:
		figure.hide()
	game.player.authored_figure = false
	game.player.ground_motion = Callable()
	game.combat._effect.position = Vector2.ZERO
	game.combat._effect.scale = Vector2.ONE
	game.armory.grant_test_weapons()
	_restore_vitals()
	_start_floor(0)


func leave() -> void:
	if not active():
		return
	_clear_intent()
	_remove_floor()
	game.armory.state = _outside.armory
	game.combat.resources.state = _outside.resources
	if not _outside.poise.is_empty():
		game.combat.balance.states[&"player"] = _outside.poise
	game.player.hp = _outside.hp
	game.player.ground_motion = game.art_terrain.drive
	var figure: Node2D = game.player.get_node_or_null("AuthoredFigure")
	if figure != null:
		game.player.authored_figure = true
		figure.show()
	_move_player(gate)
	_marker.show()
	_status_bar.hide()
	game._combat_test_panel.close()
	_outside.clear()
	game._minute = ""
	game._armory_changed()
	game._update_environment()
	game._update_context(false)
	game._activate_player_camera()


func reset_encounter() -> void:
	if not active() or game._modal_open():
		return
	_restore_vitals()
	_start_floor(arena.floor_index)


func equip_weapon(family: StringName) -> void:
	if not active() or game._modal_open():
		return
	game._equip(game.armory.preferred_item(family))


func spawn_enemy(role: StringName) -> void:
	if not active() or game._modal_open():
		return
	if _remaining >= MAX_EXTRA:
		game.hud.notify("بلغت المواجهة الحد الأقصى للوحوش.")
		return
	for point in [Vector2(457, 171), Vector2(111, 193), Vector2(284, 91),
			Vector2(384, 301), Vector2(151, 301)]:
		var world_point: Vector2 = Arena.ORIGIN + point
		if world_point.distance_to(game.player.position) < 42.0:
			continue
		if not game.combat.spawn_tower_enemy(role, world_point).is_empty():
			refresh()
			return
	game.hud.notify("لا توجد نقطة استدعاء خالية.")


func refresh() -> void:
	if not active():
		return
	var count := 0
	for threat: Dictionary in game.combat.tower_enemies:
		if is_instance_valid(threat.actor) and threat.actor.hp > 0:
			count += 1
	if count != _remaining:
		_remaining = count
		arena.set_cleared(count == 0)
		var status := "المتبقي %d" % count
		if count == 0:
			status = "هُزم الحارس · بوابة العودة مفتوحة" if arena.floor_index == 2 else "اكتملت المواجهة · الدرج مفتوح"
		_status_text.text = "%d/3 · %s · %s" % [arena.floor_index + 1, Arena.TITLES[arena.floor_index], status]
	game._update_action_hints(_hint())


func _start_floor(index: int) -> void:
	_clear_intent()
	if active():
		_remove_floor()
	arena = Arena.new()
	game.add_child(arena)
	arena.build(index)
	_marker.hide()
	_status_bar.show()
	game.combat.configure_tower_arena(Rect2(Arena.ORIGIN + Arena.AREA.position, Arena.AREA.size), arena.blockers)
	_move_player(Arena.ORIGIN + Arena.ARRIVAL)
	for entry: Array in Arena.ROSTERS[index]:
		game.combat.spawn_tower_enemy(entry[0], Arena.ORIGIN + entry[1])
	_remaining = -1
	refresh()
	game._update_environment()
	game._activate_player_camera()


func _remove_floor() -> void:
	game.combat.clear_tower_enemies()
	game.remove_child(arena)
	arena.queue_free()
	arena = null


func _clear_intent() -> void:
	game._close_pad_quick()
	game._discard_pad_intent()
	game.combat.clear_boundary_attacks()
	game.combat.balance.states.erase(&"player")
	game.combat.guard.reset()
	game.dodge.cancel()
	game.player.show_dodge(false)
	game.player.show_sword_guard(false, Vector2.ZERO)
	game.player.clear_hit_feedback()
	game._aim.clear()


func _move_player(point: Vector2) -> void:
	game.player.position = point
	game.player.velocity = Vector2.ZERO
	game.player.reset_physics_interpolation()


func _restore_vitals() -> void:
	game.player.hp = game.player.max_hp
	game.combat.resources.reset()
	game._sprint_exhausted = false
	game._update_inventory()


func _near(point: Vector2) -> bool:
	return game.player.position.distance_to(Arena.ORIGIN + point) <= REACH


func _hint() -> String:
	if _near(Arena.EXIT):
		return "E · العودة إلى عين السنديان"
	if _near(Arena.FIRE):
		return "E · شعلة الراحة" if not game.combat.player_threatened() else "ابتعد عن الخطر قبل الراحة"
	if _near(Arena.STAIRS):
		if _remaining > 0:
			return "الدرج مغلق حتى حسم المواجهة"
		return "E · العودة بعد الفوز" if arena.floor_index == 2 else "E · الطابق التالي"
	return ""
