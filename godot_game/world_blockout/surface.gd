extends Node2D

const Plan = preload("res://world_blockout/surface_plan.gd")
const Atlas = preload("res://world_blockout/surface_overview.gd")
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
var towers: Array = []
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

func _enter_tree() -> void:
	$Carlos.role = &"player"

func _ready() -> void:
	var started := Time.get_ticks_usec()
	store = Store.new(_validate_save, Store.SURFACE_BLOCKOUT_DIRECTORY)
	player.position = stream.plan.site_position("oak")
	_load_checkpoint()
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
		if _pad.observe(event, not _map.visible) == &"interact":
			interact()
		return
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	_pad.use_keyboard()
	match event.physical_keycode:
		KEY_E:
			if not _map.visible:
				interact()
		KEY_F3: _diagnostics = not _diagnostics
		KEY_F4:
			_origin = player.position
			distance = 0.0
		KEY_F5: message = "حُفظ موضع النموذج." if save_checkpoint().ok else "تعذّر حفظ موضع النموذج."
		KEY_M, KEY_TAB:
			_map.visible = not _map.visible
			if _map.visible:
				_map.queue_redraw()
		KEY_ESCAPE:
			if _map.visible:
				_map.hide()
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
	stream.update_position(before)
	if not sprint:
		_exhausted = false
	var run_cost := Resources.SPRINT_PER_SECOND * delta
	if sprint and not _stamina.can_spend_stamina(run_cost):
		_exhausted = true
	var running := sprint and not _exhausted and not direction.is_zero_approx()
	var speed := Progression.movement_at(0, running)
	# Never drive the player into an unmounted neighbor, including diagonals.
	# The camera is much smaller than the prefetch window.
	var target := before + direction * speed * delta
	var motion_bounds: Rect2 = stream.plan.bounds.grow(-8.0)
	if not motion_bounds.has_point(target) or not stream.contains_loaded_point(target):
		direction = Vector2.ZERO
	player.drive(direction, speed, delta, running)
	var traveled: float = before.distance_to(player.position)
	distance += traveled
	if running and traveled > 0.04:
		_stamina.spend_stamina(run_cost)
	_stamina.advance(delta)

func interact() -> bool:
	var at: Vector2 = player.position
	for id in stream.plan.sites:
		var site: Dictionary = stream.plan.sites[id]
		if site.get("gate_role", "") not in ["mandatory", "optional"] or at.distance_to(site.position) > 160.0:
			continue
		if id in towers:
			return false
		towers.append(id)
		stream.set_gate(stream.plan.opens_gate(towers))
		message = "سُجلت زيارة البرج للنموذج. %s" % _gate_status()
		return true
	if at.distance_to(stream.plan.gate) < 300.0:
		message = _gate_status()
	return false

func save_checkpoint() -> Dictionary:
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
	layer.add_child(_label)
	_map = Atlas.new()
	_map.plan = stream.plan
	_map.player = player
	_map.hide()
	layer.add_child(_map)

func _refresh_ui() -> void:
	var at: Vector2 = player.position
	var region: String = REGION_NAMES.get(stream.plan.region_at(at), "")
	var site_label := ""
	for site in stream.plan.sites.values():
		if at.distance_squared_to(site.access_position) < 380.0 * 380.0:
			site_label = " · %s" % site.id
			if site.get("gate_role", "") in ["mandatory", "optional"] and site.id not in towers:
				site_label += " · E لتسجيل زيارة البرج"
			break
	var text := "%s%s\nWASD / الأسهم · Shift · M خريطة · F3 قياسات · F5 حفظ\n%s" % [region, site_label, message]
	if _diagnostics:
		text += "\nX %.0f  Y %.0f  ·  مسار %.0f / إزاحة %.0f وحدة" % [at.x, at.y, distance, at.distance_to(_origin)]
		text += "\n%d FPS   %.2f ms  ·  الأجزاء %d/%d  ·  قيد التحميل %d" % [
			Engine.get_frames_per_second(), stream.activation_max_ms,
			stream.loaded.size(), stream.max_loaded, stream.pending_count]
		text += "\n%s · F4 تصفير المسافة" % _gate_status()
	if _label.text != text:
		_label.text = text
