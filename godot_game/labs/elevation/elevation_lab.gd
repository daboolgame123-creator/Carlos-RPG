extends Node2D

const Course = preload("res://labs/elevation/course.gd")
const ArenaCombat = preload("res://labs/elevation/elevation_combat.gd")
const Checkpoint = preload("res://labs/elevation/checkpoint.gd")
const Quality = preload("res://presentation/p8d_slice_quality.gd")
const Actor = preload("res://actor.gd")
const Armory = preload("res://armory.gd")
const Dodge = preload("res://player_dodge.gd")
const Resources = preload("res://combat_resources.gd")

@onready var course: Course = $Course
@onready var actors: Node2D = $Depth
@onready var spawn: Marker2D = $PlayerStart
@onready var status: Label = $HUD/Status
@onready var notice: Label = $HUD/Notice

var player: Actor
var combat: ArenaCombat
var dodge := Dodge.new()
var store := Checkpoint.store()
var quality := Quality.FULL
var _sprint_exhausted := false
var _attack_requested := false
var _roll_requested := false
var _weapon_requested: StringName
var _checkpoint_requested := 0
var _reset_requested := false
var _notice_time := 0.0


func _ready() -> void:
	_bind(&"p9_left", [KEY_A, KEY_LEFT])
	_bind(&"p9_right", [KEY_D, KEY_RIGHT])
	_bind(&"p9_up", [KEY_W, KEY_UP])
	_bind(&"p9_down", [KEY_S, KEY_DOWN])
	_bind(&"p9_run", [KEY_SHIFT])
	_reset()


func _reset() -> void:
	if is_instance_valid(combat):
		for shot in combat._shots:
			shot.free()
		combat.free()
		player.free()
	for child in actors.get_children():
		if child is CharacterBody2D:
			child.free()
	dodge.reset()
	_sprint_exhausted = false
	player = Actor.new()
	player.role = Actor.ROLE_PLAYER
	player.position = spawn.position
	player.facing = Vector2.UP
	actors.add_child(player)
	course.attach(player)
	combat = ArenaCombat.new()
	combat.course = course
	combat.actors = actors
	combat.player = player
	combat.inventory = {}
	combat.armory.state = Armory.initial_state(true)
	combat.threats.clear()
	combat.extra_threats.clear()
	add_child(combat)
	for marker in $WolfStarts.get_children():
		var threat := combat._threat(StringName(marker.name), &"oak", &"wolf", marker.global_position)
		combat.threats.append(threat)
		combat._spawn(threat)
	_update_status()


func _bind(action: StringName, keys: Array[int]) -> void:
	if InputMap.has_action(action):
		return
	InputMap.add_action(action)
	for key in keys:
		var event := InputEventKey.new()
		event.physical_keycode = key
		InputMap.action_add_event(action, event)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_attack_requested = true
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		_roll_requested = true
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	match event.physical_keycode:
		KEY_SPACE: _attack_requested = true
		KEY_V: _roll_requested = true
		KEY_1: _weapon_requested = &"starter_sword"
		KEY_2: _weapon_requested = &"legacy_bow"
		KEY_F5: _checkpoint_requested = 1
		KEY_F9: _checkpoint_requested = 2
		KEY_7, KEY_8, KEY_9: set_quality(int(event.physical_keycode - KEY_7))
		KEY_R: _reset_requested = true


func _physics_process(delta: float) -> void:
	if _reset_requested:
		_reset_requested = false
		_reset()
	if _checkpoint_requested != 0:
		var saved := save_checkpoint() if _checkpoint_requested == 1 else load_checkpoint()
		if _checkpoint_requested == 1:
			_show_notice("حُفظ الموضع والارتفاع" if saved else "تعذر الحفظ في المختبر")
		else:
			_show_notice("استُعيد الموضع والارتفاع" if saved else "لا توجد نقطة صالحة للاستعادة")
		_checkpoint_requested = 0
	if _weapon_requested != &"":
		combat.equip(_weapon_requested)
		_weapon_requested = &""
	var movement := Input.get_vector(&"p9_left", &"p9_right", &"p9_up", &"p9_down")
	var aim_origin: Vector2 = player.global_position
	if combat.weapon_id == &"bow":
		aim_origin += ArenaCombat.AIM_OFFSET
	var aim := aim_origin.direction_to(get_global_mouse_position())
	step_player(movement, Input.is_action_pressed(&"p9_run"), _roll_requested, _attack_requested, aim, delta)
	_roll_requested = false
	_attack_requested = false
	if player.hp == 0 and _notice_time <= 0.0:
		_show_notice("سقط كارلوس  ·  R لإعادة المحاولة")
	_notice_time = maxf(0.0, _notice_time - delta)
	notice.visible = _notice_time > 0.0
	_update_status()


func step_player(heading: Vector2, wants_run: bool, roll: bool, attack: bool, aim: Vector2, delta: float) -> void:
	if player.hp <= 0:
		return
	var load: int = combat.armory.equipped_load()
	var action_allowed := not combat.player_staggered()
	if not action_allowed and not dodge.active():
		heading = Vector2.ZERO
	if roll and action_allowed and combat.can_roll_during_attack():
		var cost := Resources.Weapons.action_cost(Resources.DODGE_COST, load)
		var direction: Vector2 = player.facing if heading.is_zero_approx() else heading
		if combat.resources.can_spend_stamina(cost) and dodge.begin(direction, load):
			combat.resources.spend_stamina(cost)
			combat.commit_roll_cancel()
	if attack and action_allowed and not dodge.active():
		combat.attack(aim if not aim.is_zero_approx() else player.facing)
	var speed := Actor.WALK
	var running := false
	var sprint_cost := Resources.SPRINT_PER_SECOND * delta
	if not wants_run:
		_sprint_exhausted = false
	if dodge.active():
		heading = dodge.state.direction
		speed = dodge.motion_speed() * Resources.Weapons.roll_speed_factor(load) \
			* minf(1.0, float(dodge.state.remaining) / maxf(delta, Dodge.EPS))
	elif combat.sword_combo.active():
		speed *= combat.sword_movement_factor()
	elif combat._pending_weapon == &"bow":
		speed *= 0.65
	elif wants_run and not heading.is_zero_approx() and not _sprint_exhausted:
		if combat.resources.can_spend_stamina(sprint_cost):
			speed = Actor.RUN
			running = true
		else:
			_sprint_exhausted = true
	var start: Vector2 = player.global_position
	player.show_dodge(dodge.active())
	combat.sync_combat_presentation(dodge.progress())
	player.drive(heading, speed, delta, running)
	if running and player.global_position.distance_to(start) > 0.04:
		combat.resources.spend_stamina(sprint_cost)
	dodge.advance(delta)
	combat.tick(delta)


func save_checkpoint() -> bool:
	var floor_id := course.level(player)
	var point: Vector2 = player.global_position
	if player.hp <= 0 or not course.clear(player, point, point, course.body_mask(floor_id)):
		return false
	return bool(store.write(Checkpoint.data(point, floor_id)).ok)


func load_checkpoint() -> bool:
	var result: Dictionary = store.read()
	if not result.ok:
		return false
	var point: Vector2 = result.state.player_position
	var floor_id: int = result.state.get("elevation", Course.LOW)
	if not course.place(player, point, floor_id):
		return false
	dodge.reset()
	player.show_dodge(false)
	return true


func set_quality(value: int) -> void:
	quality = Quality.normalize(value)
	$Depth/TerrainDetail.detail = quality


func _show_notice(message: String) -> void:
	notice.text = message
	_notice_time = 2.4


func _update_status() -> void:
	var location := "المصطبة" if course.level(player) == Course.HIGH else "الأرض المنخفضة"
	var weapon := "قوس" if combat.weapon_id == &"bow" else "سيف"
	status.text = "%s    ·    %s    ·    صحة %d    ·    تحمّل %d    ·    %s" % [
		location, weapon, player.hp, roundi(combat.resources.state.stamina), Quality.NAMES[quality]]