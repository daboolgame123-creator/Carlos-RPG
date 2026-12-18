extends Node2D

const Plan = preload("res://world_blockout/surface_plan.gd")
const Atlas = preload("res://world_blockout/surface_overview.gd")
const Backdrop = preload("res://world_blockout/surface_backdrop.gd")
const Progression = preload("res://progression.gd")
const Pad = preload("res://player_controller.gd")
const Resources = preload("res://combat_resources.gd")
const Store = preload("res://save_store.gd")
const Codec = preload("res://save_codec.gd")
const SAVE_KIND := "surface-blockout-01"
const REGION_NAMES := {
	"north": "الشمال", "west": "الغرب الساحلي", "central": "السهول الوسطى",
	"east": "الشرق الجبلي", "south": "الجنوب"
}

@onready var stream = $Stream
@onready var player = $Carlos
@onready var camera = $Carlos/Camera2D
@export_range(1.0, 20.0, 0.5) var developer_speed_1 := 1.0
@export_range(1.0, 20.0, 0.5) var developer_speed_2 := 5.0
@export_range(1.0, 20.0, 0.5) var developer_speed_3 := 10.0
@export_range(1.0, 20.0, 0.5) var developer_speed_4 := 20.0

var towers: Array = []
var developer_mode := false
var developer_speed_index := 0
var _survey_origin := Vector2.ZERO
var _landing := Vector2.INF
var distance := 0.0
var initial_ms := 0.0
var store: RefCounted
var message := ""
var _pad := Pad.new()
var _stamina := Resources.new()
var _exhausted := false
var _diagnostics := false
var _origin := Vector2.ZERO
var _label: Label
var _map: Control
var _map_button: Button
var _backdrop: Node2D
var _next_overlay_refresh_ms := 0

func _enter_tree() -> void:
	$Carlos.role = &"player"

func _ready() -> void:
	var started := Time.get_ticks_usec()
	store = Store.new(_validate_save, Store.SURFACE_BLOCKOUT_DIRECTORY)
	player.position = stream.plan.site_position("oak")
	_load_checkpoint()
	_backdrop = Backdrop.new()
	_backdrop.plan = stream.plan
	_backdrop.gate_open = stream.plan.opens_gate(towers)
	add_child(_backdrop)
	stream.update_position(player.position)
	player.reset_physics_interpolation()
	_origin = player.position
	_setup_ui()
	_refresh_ui()
	initial_ms = (Time.get_ticks_usec() - started) / 1000.0
	Input.joy_connection_changed.connect(_on_pad_connection)

func _on_pad_connection(id: int, connected: bool) -> void:
	if not connected:
		_pad.disconnected(id)

func _input(event: InputEvent) -> void:
	if event is InputEventJoypadMotion or event is InputEventJoypadButton:
		var action := _pad.observe(event, not _map.visible)
		if action == &"interact":
			interact()
		elif action == &"atlas":
			_show_map(true)
		elif _map.visible and action in [&"back", &"dismiss"]:
			_show_map(false)
		return
	if event is InputEventMouseButton and event.pressed and not _map.visible:
		if event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			var steps := maxf(event.factor, 1.0)
			camera.adjust_zoom(steps if event.button_index == MOUSE_BUTTON_WHEEL_UP else -steps)
			get_viewport().set_input_as_handled()
		return
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	_pad.use_keyboard()
	var key: int = event.physical_keycode if event.physical_keycode != KEY_NONE else event.keycode
	if developer_mode and key in [KEY_1, KEY_2, KEY_3, KEY_4]:
		developer_speed_index = key - KEY_1
		get_viewport().set_input_as_handled()
		return
	match key:
		KEY_E:
			if not _map.visible:
				interact()
		KEY_F3: _diagnostics = not _diagnostics
		KEY_F4:
			_origin = player.position
			distance = 0.0
		KEY_F5:
			if developer_mode:
				message = "الحفظ متاح بعد إنهاء جولة التطوير."
			else:
				message = "حُفظ موضع النموذج." if save_checkpoint().ok else "تعذّر حفظ موضع النموذج."
		KEY_F8: set_developer_mode(not developer_mode)
		KEY_HOME: camera.reset_view()
		KEY_M, KEY_TAB:
			_show_map(not _map.visible)
			get_viewport().set_input_as_handled()
		KEY_ESCAPE:
			if _map.visible:
				_show_map(false)
			else:
				get_tree().quit()

func _physics_process(delta: float) -> void:
	var direction := Vector2.ZERO
	var sprint := false
	if not _map.visible:
		direction = _pad.movement() if _pad.using_pad else _keyboard_direction()
		sprint = _pad.run_held if _pad.using_pad else Input.is_physical_key_pressed(KEY_SHIFT)
	step(direction, sprint, delta)
	_refresh_ui()

func _keyboard_direction() -> Vector2:
	var east := Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT)
	var west := Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT)
	var north := Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP)
	var south := Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN)
	return Vector2(int(east) - int(west), int(south) - int(north)).limit_length()

func step(direction: Vector2, sprint: bool, delta: float) -> void:
	var before: Vector2 = player.position
	var run_cost := Resources.SPRINT_PER_SECOND * delta
	if not developer_mode:
		if not sprint:
			_exhausted = false
		if sprint and not _stamina.can_spend_stamina(run_cost):
			_exhausted = true
	var running := sprint and (developer_mode or not _exhausted) and not direction.is_zero_approx()
	var speed := Progression.movement_at(0, running)
	if developer_mode:
		speed *= developer_multiplier()
	var velocity := direction * speed
	stream.update_approach(before, velocity, _landing)
	if _landing.is_finite():
		_resolve_landing()
		return
	# Actor.drive uses Godot's swept collision. The full feet sweep must also
	# stay in tiles whose collider transforms have reached the physics server.
	if not stream.motion_ready(before, before + velocity * delta):
		direction = Vector2.ZERO
	player.drive(direction, speed, delta, running)
	var traveled: float = before.distance_to(player.position)
	distance += traveled
	if not developer_mode:
		if running and traveled > 0.04:
			_stamina.spend_stamina(run_cost)
		_stamina.advance(delta)

func developer_multiplier() -> float:
	var speeds := [developer_speed_1, developer_speed_2, developer_speed_3, developer_speed_4]
	return clampf(speeds[clampi(developer_speed_index, 0, speeds.size() - 1)], 1.0, 20.0)

func set_developer_mode(enabled: bool) -> void:
	if enabled == developer_mode:
		return
	developer_mode = enabled
	_landing = Vector2.INF
	if enabled:
		_survey_origin = player.position
		message = "وضع التطوير · يعود كارلوس إلى نقطة البدء عند الإنهاء."
	else:
		_set_position(_survey_origin)
		message = "انتهى وضع التطوير."
	_map.developer_mode = enabled
	_map.set_status("")

func request_landing(point: Vector2) -> bool:
	if not developer_mode:
		return false
	_landing = Vector2.INF
	if not point.is_finite() or not stream.plan.bounds.grow(-8.0).has_point(point) or not stream.plan.is_clear(point, towers):
		_map.set_status("اختر أرضًا سالكة داخل حدود العالم.")
		return false
	_landing = point
	_map.set_status("جارٍ تجهيز نقطة الوصول…")
	return true

func _resolve_landing() -> void:
	if not stream.motion_ready(_landing, _landing):
		return
	var destination := _landing
	_landing = Vector2.INF
	var feet := CircleShape2D.new()
	feet.radius = 7.05
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = feet
	query.collision_mask = 1
	query.transform = Transform2D(0.0, destination)
	if not get_world_2d().direct_space_state.intersect_shape(query, 1).is_empty():
		_map.set_status("نقطة الوصول ملاصقة لعائق. اختر موضعًا آخر.")
		return
	_set_position(destination)
	_show_map(false)
	message = "تم الانتقال داخل وضع التطوير."

func _set_position(point: Vector2) -> void:
	player.position = point
	player.velocity = Vector2.ZERO
	player.reset_physics_interpolation()
	camera.reset_smoothing()

func interact() -> bool:
	if developer_mode or _map.visible:
		return false
	var at: Vector2 = player.position
	for id in stream.plan.sites:
		var site: Dictionary = stream.plan.sites[id]
		if site.get("gate_role", "") not in ["mandatory", "optional"] or at.distance_to(site.position) > 160.0:
			continue
		if id in towers:
			return false
		towers.append(id)
		var opened: bool = stream.plan.opens_gate(towers)
		stream.set_gate(opened)
		_backdrop.gate_open = opened
		_backdrop.queue_redraw()
		message = "سُجلت زيارة البرج للنموذج. %s" % _gate_status()
		return true
	if at.distance_to(stream.plan.gate) < 300.0:
		message = _gate_status()
	return false

func save_checkpoint() -> Dictionary:
	if developer_mode:
		return {"ok": false, "error": "BLOCKOUT_DEVELOPER_SESSION"}
	var at: Vector2 = player.position
	return store.write({"rules": Codec.SOUL_RULES, "kind": SAVE_KIND,
		"position": [at.x, at.y], "towers": towers.duplicate()})

func _load_checkpoint() -> void:
	if not store.has_save():
		return
	var saved: Dictionary = store.read()
	if not saved.ok:
		message = "تعذّرت استعادة نقطة النموذج. بدأت من قرية السنديان."
		return
	player.position = Plan.point(saved.state.position)
	towers = saved.state.towers
	stream.set_gate(stream.plan.opens_gate(towers))
	message = "استُعيد موضع النموذج من النسخة الاحتياطية." if saved.recovered else "استُعيد موضع النموذج."

func _validate_save(state: Dictionary) -> Dictionary:
	var at: Variant = state.get("position")
	var done: Variant = state.get("towers")
	if state.get("rules") != Codec.SOUL_RULES or state.get("kind") != SAVE_KIND or state.size() != 4:
		return {"ok": false, "error": "BLOCKOUT_SAVE_KIND"}
	if not at is Array or at.size() != 2 or not done is Array or done.size() > 7:
		return {"ok": false, "error": "BLOCKOUT_SAVE_FIELDS"}
	for value in at:
		if not (value is float or value is int) or not is_finite(float(value)):
			return {"ok": false, "error": "BLOCKOUT_SAVE_POSITION"}
	var seen := {}
	for id in done:
		if not id is String or seen.has(id) or not stream.plan.sites.has(id):
			return {"ok": false, "error": "BLOCKOUT_SAVE_TOWERS"}
		if stream.plan.sites[id].get("gate_role", "") not in ["mandatory", "optional"]:
			return {"ok": false, "error": "BLOCKOUT_SAVE_TOWERS"}
		seen[id] = true
	if not stream.plan.bounds.grow(-8.0).has_point(Plan.point(at)) or not stream.plan.is_clear(Plan.point(at), done):
		return {"ok": false, "error": "BLOCKOUT_SAVE_POSITION"}
	return {"ok": true}

func _gate_status() -> String:
	if stream.plan.opens_gate(towers):
		return "البوابة الشمالية مفتوحة."
	var optional := towers.size() - int(stream.plan.gate_required in towers)
	return "البوابة مغلقة · الإلزامي %d/1 · الاختياري %d/%d" % [
		int(stream.plan.gate_required in towers), mini(optional, stream.plan.gate_optional_count), stream.plan.gate_optional_count]

func _setup_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	_label = Label.new()
	_label.position = Vector2(12, 8)
	_label.add_theme_font_size_override("font_size", 14)
	_label.add_theme_color_override("font_shadow_color", Color("#172622"))
	_label.add_theme_constant_override("shadow_offset_x", 1)
	_label.add_theme_constant_override("shadow_offset_y", 2)
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_label)
	_map_button = Button.new()
	_map_button.text = "الخريطة  M"
	_map_button.focus_mode = Control.FOCUS_NONE
	_map_button.pressed.connect(func() -> void: _show_map(true))
	layer.add_child(_map_button)
	_map_button.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_map_button.offset_left = -98
	_map_button.offset_right = -8
	_map_button.offset_top = 8
	_map = Atlas.new()
	_map.plan = stream.plan
	_map.player = player
	_map.close_requested.connect(func() -> void: _show_map(false))
	_map.destination_requested.connect(request_landing)
	_map.hide()
	layer.add_child(_map)

func _show_map(open: bool) -> void:
	_pad.suspend()
	_map.visible = open
	_map_button.visible = not open
	if open:
		_map.developer_mode = developer_mode
		_map.gate_open = stream.plan.opens_gate(towers)
		_map.refresh()
	else:
		_landing = Vector2.INF

func _refresh_ui() -> void:
	var now := Time.get_ticks_msec()
	if now < _next_overlay_refresh_ms:
		return
	_next_overlay_refresh_ms = now + 80
	var at: Vector2 = player.position
	var region: String = REGION_NAMES.get(stream.plan.region_at(at), "")
	var site_label := ""
	for site in stream.plan.sites.values():
		if at.distance_squared_to(site.access_position) < 380.0 * 380.0:
			site_label = " · %s" % site.id
			if site.get("gate_role", "") in ["mandatory", "optional"] and site.id not in towers:
				site_label += " · E لتسجيل زيارة البرج"
			break
	var text := "%s%s\nWASD / الأسهم · Shift · F8 تطوير · Home كاميرا · F5 حفظ\n%s" % [region, site_label, message]
	if developer_mode:
		text += "\nوضع التطوير · ×%.1f · اختر السرعة بالمفاتيح 1–4" % developer_multiplier()
	if _diagnostics:
		text += "\nX %.0f  Y %.0f  ·  مسار %.0f / إزاحة %.0f وحدة" % [at.x, at.y, distance, at.distance_to(_origin)]
		text += "\n%d FPS   %.2f ms  ·  الأجزاء %d/%d  ·  قيد التحميل %d" % [
			Engine.get_frames_per_second(), stream.activation_max_ms,
			stream.loaded.size(), stream.max_loaded, stream.pending_count]
		text += "\n%s · F4 تصفير المسافة · كاميرا %.0f%%" % [_gate_status(), camera.zoom.x * 100.0]
	if _label.text != text:
		_label.text = text
